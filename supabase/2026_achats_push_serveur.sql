-- v2.8 : notifications des achats envoyées par le serveur, en temps réel.
--
-- Avant : seul le changement d'étape fait depuis l'écran Achats était
-- notifié, par le téléphone de la personne qui agissait (rien si son réseau
-- coupait, rien à la création d'un achat). Désormais la base prépare la
-- notification dès qu'un achat est créé ou change d'étape, quel que soit
-- l'écran (Achats, Devis, Quantitatif, Technique), puis appelle elle-même la
-- fonction notify-event. L'application garde un appel de secours ; chaque
-- notification n'est envoyée qu'une fois.
--
-- La table push_outbox garde aussi le résultat de chaque envoi (nombre de
-- téléphones atteints, échecs) : en cas de souci, on sait où chercher.
--
-- À appliquer APRÈS la mise en ligne de notify-event avec --no-verify-jwt.
-- Aucune donnée existante n'est modifiée. Retour arrière : en bas.

create table if not exists public.push_outbox (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  module text not null,
  title text not null,
  body text not null,
  data jsonb not null default '{}'::jsonb,
  recipient_id uuid,
  -- Auteur de l'action : il n'est pas notifié de ce qu'il vient de faire.
  exclude_id uuid,
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  result jsonb
);

create index if not exists push_outbox_created_idx
  on public.push_outbox (created_at desc);

-- Réservée au serveur : aucune règle d'accès pour les utilisateurs.
alter table public.push_outbox enable row level security;

-- Résultat des envois du chat, pour le diagnostic.
do $$
begin
  if to_regclass('public.chat_push_log') is not null then
    alter table public.chat_push_log add column if not exists result jsonb;
  end if;
end;
$$;

-- Prépare une notification et demande son envoi immédiat. Jamais
-- bloquant : l'opération de l'utilisateur est enregistrée quoi qu'il arrive.
create or replace function public.queue_push(
  p_company_id uuid,
  p_module text,
  p_title text,
  p_body text,
  p_data jsonb,
  p_recipient_id uuid default null,
  p_exclude_id uuid default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id uuid;
begin
  insert into public.push_outbox
    (company_id, module, title, body, data, recipient_id, exclude_id)
  values
    (p_company_id, p_module, p_title, p_body, coalesce(p_data, '{}'::jsonb),
     p_recipient_id, p_exclude_id)
  returning id into v_id;

  begin
    perform net.http_post(
      url := 'https://zvtemeajapxqcddpeege.supabase.co/functions/v1/notify-event',
      headers := jsonb_build_object('Content-Type', 'application/json'),
      body := jsonb_build_object('outboxId', v_id),
      timeout_milliseconds := 10000
    );
  exception when others then
    -- L'appel de secours de l'application enverra la notification.
    null;
  end;
exception when others then
  null;
end;
$$;

revoke all on function public.queue_push(uuid, text, text, text, jsonb, uuid, uuid)
  from public, anon, authenticated;

-- Libellé d'une étape (identique à l'application).
create or replace function public.purchase_status_label(p_status text)
returns text
language sql
immutable
as $$
  select case p_status
    when 'brouillon' then 'Besoin émis'
    when 'dg_valide' then 'Validé DG'
    when 'en_traitement' then 'En traitement'
    when 'commande' then 'Commandé'
    when 'livre' then 'Livré'
    when 'annule' then 'Annulé'
    when 'archive' then 'Archivé'
    else p_status
  end;
$$;

-- Remplace l'ancien déclencheur (désactivé : il prévenait toute
-- l'entreprise, sans préférences, et contenait une clé du serveur).
create or replace function public.notify_purchase_status_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_name text;
  v_project text;
  v_body text;
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then
    return new;
  end if;

  select nullif(trim(full_name), '') into v_actor_name
    from public.profiles where id = v_actor;
  select name into v_project from public.projects where id = new.project_id;

  v_body := coalesce(nullif(trim(new.title), ''), 'Achat')
    || coalesce(' · ' || v_project, '')
    || coalesce(' — par ' || v_actor_name, '');

  perform public.queue_push(
    new.company_id,
    'achats',
    case when tg_op = 'INSERT'
      then 'Nouvel achat : ' || public.purchase_status_label(new.status::text)
      else 'Achat : ' || public.purchase_status_label(new.status::text)
    end,
    v_body,
    jsonb_build_object(
      'type', 'achats',
      'purchaseId', new.id,
      'status', new.status::text,
      'projectId', new.project_id
    ),
    null,
    v_actor
  );
  return new;
exception when others then
  -- Jamais bloquant pour l'achat lui-même.
  return new;
end;
$$;

drop trigger if exists trg_notify_purchase_status_change on public.purchases;
create trigger trg_notify_purchase_status_change
  after insert or update of status on public.purchases
  for each row execute function public.notify_purchase_status_change();

-- Diagnostic (à lancer si une notification n'arrive pas) :
--   select created_at, title, body, sent_at, result
--     from public.push_outbox order by created_at desc limit 20;
--
-- Retour arrière (l'application reprend seule l'envoi, changements
-- d'étape uniquement) :
--   alter table public.purchases disable trigger trg_notify_purchase_status_change;
