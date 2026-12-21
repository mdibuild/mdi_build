// Point d'entrée des notifications push (chat, achats, check-list...).
//
// Trois façons de l'appeler :
//  1) par la base, dès qu'un message de chat est enregistré (déclencheur
//     SQL, corps { chatMessageId }) ;
//  2) par la base, dès qu'un achat est créé ou change d'étape (déclencheur
//     SQL : la notification est préparée dans push_outbox, corps
//     { outboxId }) ;
//  3) par l'application (session de l'utilisateur obligatoire), pour les
//     autres événements, et en secours pour le chat et les achats.
// Les appels 1 et 2 ne dépendent pas du téléphone de l'expéditeur. Chaque
// événement n'est notifié qu'une fois, quel que soit le premier appel arrivé.
//
// Déploiement : supabase functions deploy notify-event --no-verify-jwt
// (les appels 1 et 2 n'ont pas de session ; l'appel 3 est vérifié ici).
import { createClient, SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2.45.4';
import { loadServiceAccount, sendToToken } from '../_shared/fcm.ts';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
};

const VALID_MODULES = ['planning', 'chat', 'achats'];

// Au-delà, un message n'est plus notifié (pas de rappel d'anciens messages).
// Large : l'appli enregistre l'heure locale du téléphone.
const CHAT_MAX_AGE_MS = 6 * 60 * 60 * 1000;

// Notification préparée par la base : envoyée dans l'heure, sinon oubliée.
const OUTBOX_MAX_AGE_MS = 60 * 60 * 1000;

// Secours de l'application pour un achat : ignoré si la base l'a déjà
// préparé dans ce délai.
const PURCHASE_DEDUP_MS = 10 * 60 * 1000;

type Result = Record<string, unknown>;

function json(body: Result, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

/// Table absente : script SQL pas encore appliqué.
function missingTable(error: { code?: string } | null) {
  return error?.code === '42P01' || error?.code === 'PGRST205';
}

interface Delivery {
  companyId: string;
  module: string;
  title: string;
  message: string;
  data: Record<string, unknown>;
  recipientProfileId: string | null;
  // Auteur de l'événement : il n'est pas notifié de sa propre action.
  senderId: string | null;
}

/// Calcule les destinataires (droits du rôle, préférences) et envoie.
async function deliver(admin: SupabaseClient, d: Delivery): Promise<Result> {
  let targets: { id: string; role: string }[];

  if (d.recipientProfileId) {
    const { data: recipient } = await admin
      .from('profiles')
      .select('id, role')
      .eq('id', d.recipientProfileId)
      .eq('company_id', d.companyId)
      .maybeSingle();

    targets = recipient ? [recipient as { id: string; role: string }] : [];
  } else {
    let query = admin
      .from('profiles')
      .select('id, role')
      .eq('company_id', d.companyId);
    if (d.senderId) {
      query = query.neq('id', d.senderId);
    }
    const { data: profiles, error: profilesError } = await query;

    if (profilesError) {
      return { error: profilesError.message };
    }

    targets = (profiles ?? []) as { id: string; role: string }[];
  }

  // Pas de notification pour un module auquel le rôle n'a pas accès.
  const permissionModule = d.data.type === 'checklist' ? 'checklist' : d.module;
  const { data: blockedRoles } = await admin
    .from('role_permissions')
    .select('role')
    .eq('company_id', d.companyId)
    .eq('module', permissionModule)
    .eq('level', 'none');
  const blocked = new Set((blockedRoles ?? []).map((row) => row.role));
  const targetIds = targets
    .filter((row) => row.role === 'directeur' || !blocked.has(row.role))
    .map((row) => row.id);

  if (targetIds.length === 0) {
    return { sent: 0, skipped: 0, reason: 'aucun destinataire' };
  }

  const { data: prefs } = await admin
    .from('notification_preferences')
    .select('profile_id, enabled')
    .eq('module', d.module)
    .in('profile_id', targetIds);

  const disabled = new Set(
    (prefs ?? [])
      .filter((row) => row.enabled === false)
      .map((row) => row.profile_id as string),
  );

  const finalTargetIds = targetIds.filter((id) => !disabled.has(id));
  const skipped = targetIds.length - finalTargetIds.length;

  if (finalTargetIds.length === 0) {
    return { sent: 0, skipped, reason: 'notifications désactivées' };
  }

  const { data: tokens, error: tokensError } = await admin
    .from('device_tokens')
    .select('id, fcm_token')
    .in('profile_id', finalTargetIds);

  if (tokensError) {
    return { error: tokensError.message };
  }

  const serviceAccount = loadServiceAccount();

  // En parallèle : un appareil lent ne retarde pas les autres.
  const results = await Promise.all(
    (tokens ?? []).map(async (row) => {
      const result = await sendToToken(serviceAccount, row.fcm_token, {
        title: d.title,
        body: d.message,
        data: { type: d.module, ...d.data },
      });
      if (result === 'invalid') {
        await admin.from('device_tokens').delete().eq('id', row.id);
      }
      return result;
    }),
  );

  return {
    sent: results.filter((result) => result === 'sent').length,
    failed: results.filter((result) => result === 'failed').length,
    invalid: results.filter((result) => result === 'invalid').length,
    skipped,
    people: finalTargetIds.length,
    devices: (tokens ?? []).length,
  };
}

function reply(result: Result) {
  return json(result, result.error ? 500 : 200);
}

function attachmentLabel(messageType: string): string {
  switch (messageType) {
    case 'image':
      return 'Photo envoyée';
    case 'audio':
      return 'Message audio envoyé';
    default:
      return 'Fichier envoyé';
  }
}

/// Message de chat : tout est relu dans la base (rien n'est pris de
/// l'appelant), puis notifié une seule fois.
async function notifyChatMessage(admin: SupabaseClient, messageId: string) {
  const { data: m, error } = await admin
    .from('project_chat_messages')
    .select(
      'id, company_id, project_id, sender_id, sender_name, recipient_id, message_type, text_content, created_at',
    )
    .eq('id', messageId)
    .maybeSingle();

  if (error) {
    return json({ error: error.message }, 500);
  }
  if (!m) {
    return json({ error: 'Message introuvable.' }, 404);
  }
  const age = Math.abs(Date.now() - Date.parse(m.created_at));
  if (!(age < CHAT_MAX_AGE_MS)) {
    return json({ sent: 0, skipped: 'trop ancien' });
  }

  // Premier arrivé, seul servi. Table absente (script SQL pas encore
  // appliqué) : pas de déclencheur non plus, donc pas de doublon possible.
  const { error: claimError } = await admin
    .from('chat_push_log')
    .insert({ message_id: m.id });
  if (claimError) {
    if (claimError.code === '23505') {
      return json({ sent: 0, skipped: 'déjà notifié' });
    }
    if (!missingTable(claimError)) {
      console.error(`chat_push_log: ${claimError.message}`);
    }
  }

  const text = (m.text_content ?? '').trim();
  const result = await deliver(admin, {
    companyId: m.company_id,
    module: 'chat',
    title: m.sender_name || 'Nouveau message',
    message: m.message_type === 'text' && text
      ? text
      : attachmentLabel(m.message_type),
    // Permet d'ouvrir directement la bonne conversation au toucher.
    data: {
      conversation: m.project_id ? 'project' : 'general',
      ...(m.project_id ? { projectId: m.project_id } : {}),
    },
    recipientProfileId: m.recipient_id,
    senderId: m.sender_id,
  });
  // Résultat conservé pour le diagnostic (colonne absente : ignoré).
  await admin.from('chat_push_log').update({ result }).eq('message_id', m.id);
  return reply(result);
}

/// Notification préparée par la base (achats…) : envoyée une seule fois,
/// résultat conservé dans push_outbox pour le diagnostic.
async function notifyOutbox(admin: SupabaseClient, outboxId: string) {
  const { data: rows, error } = await admin
    .from('push_outbox')
    .update({ sent_at: new Date().toISOString() })
    .eq('id', outboxId)
    .is('sent_at', null)
    .select();

  if (error) {
    return json({ error: error.message }, 500);
  }
  const row = rows?.[0];
  if (!row) {
    return json({ sent: 0, skipped: 'déjà envoyé ou introuvable' });
  }
  if (!(Date.now() - Date.parse(row.created_at) < OUTBOX_MAX_AGE_MS)) {
    await admin.from('push_outbox')
      .update({ result: { skipped: 'trop ancien' } })
      .eq('id', row.id);
    return json({ sent: 0, skipped: 'trop ancien' });
  }

  const result = await deliver(admin, {
    companyId: row.company_id,
    module: row.module,
    title: row.title,
    message: row.body,
    data: row.data ?? {},
    recipientProfileId: row.recipient_id,
    senderId: row.exclude_id,
  });
  await admin.from('push_outbox').update({ result }).eq('id', row.id);
  return reply(result);
}

/// Secours de l'application pour un achat. La base prépare la notification
/// avec la modification, donc avant cet appel : si elle l'a fait, on envoie
/// ce qu'elle n'a pas encore pu envoyer (une seule fois) et on s'arrête là.
/// Renvoie null si la base n'a rien préparé (script SQL pas appliqué).
async function sendQueuedPurchase(
  admin: SupabaseClient,
  purchaseId: string,
): Promise<Response | null> {
  const since = new Date(Date.now() - PURCHASE_DEDUP_MS).toISOString();
  const { data, error } = await admin
    .from('push_outbox')
    .select('id, sent_at')
    .eq('module', 'achats')
    .eq('data->>purchaseId', purchaseId)
    .gte('created_at', since);
  if (error) {
    if (!missingTable(error)) {
      console.error(`push_outbox: ${error.message}`);
    }
    return null;
  }
  const rows = data ?? [];
  if (rows.length === 0) {
    return null;
  }
  const pending = rows.filter((row) => row.sent_at === null);
  for (const row of pending) {
    await notifyOutbox(admin, row.id);
  }
  return json({ sent: pending.length, skipped: rows.length - pending.length });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const admin = createClient(supabaseUrl, serviceRoleKey);

    const body = await req.json();
    const chatMessageId = (body.chatMessageId ?? '').toString().trim();
    if (chatMessageId) {
      return await notifyChatMessage(admin, chatMessageId);
    }
    const outboxId = (body.outboxId ?? '').toString().trim();
    if (outboxId) {
      return await notifyOutbox(admin, outboxId);
    }

    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return json({ error: 'Non authentifié.' }, 401);
    }

    const { data: callerAuth, error: callerAuthError } =
      await admin.auth.getUser(authHeader.replace('Bearer ', ''));

    if (callerAuthError || !callerAuth.user) {
      return json({ error: 'Session invalide.' }, 401);
    }

    const companyId = (body.companyId ?? '').trim();
    const module = (body.module ?? '').trim();
    const title = (body.title ?? '').trim();
    const message = (body.body ?? '').trim();
    const data = body.data ?? {};
    const recipientProfileId = (body.recipientProfileId ?? '').trim() || null;

    if (!companyId || !VALID_MODULES.includes(module) || !title || !message) {
      return json({ error: 'Champs manquants ou invalides.' }, 400);
    }

    // L'appelant n'envoie qu'aux membres de sa propre entreprise.
    const { data: caller } = await admin
      .from('profiles')
      .select('company_id')
      .eq('id', callerAuth.user.id)
      .maybeSingle();
    if (!caller || caller.company_id !== companyId) {
      return json({ error: 'Entreprise invalide.' }, 403);
    }

    const purchaseId = (data.purchaseId ?? '').toString();
    if (module === 'achats' && purchaseId) {
      // Vérifie que l'achat est bien de l'entreprise de l'appelant.
      const { data: purchase } = await admin
        .from('purchases')
        .select('company_id')
        .eq('id', purchaseId)
        .maybeSingle();
      if (purchase?.company_id === companyId) {
        const queued = await sendQueuedPurchase(admin, purchaseId);
        if (queued) {
          return queued;
        }
      }
    }

    return reply(
      await deliver(admin, {
        companyId,
        module,
        title,
        message,
        data,
        recipientProfileId,
        senderId: callerAuth.user.id,
      }),
    );
  } catch (error) {
    return json({ error: String(error) }, 500);
  }
});
