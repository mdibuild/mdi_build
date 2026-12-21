-- v2.6 : notifications du chat envoyées par le serveur, en temps réel.
--
-- Dès qu'un message est enregistré, la base appelle elle-même la fonction
-- notify-event : la notification part sans attendre le téléphone de
-- l'expéditeur (réseau lent, appli mise en arrière-plan juste après
-- l'envoi…). L'application continue d'appeler la fonction en secours ; la
-- table chat_push_log garantit qu'un message n'est notifié qu'une fois.
--
-- À appliquer APRÈS la mise en ligne de notify-event avec --no-verify-jwt.
-- Aucune donnée existante n'est modifiée. Retour arrière : en bas.

-- Messages déjà notifiés (réservée au serveur : aucune règle d'accès pour
-- les utilisateurs).
create table if not exists public.chat_push_log (
  message_id uuid primary key
    references public.project_chat_messages(id) on delete cascade,
  sent_at timestamptz not null default now()
);

alter table public.chat_push_log enable row level security;

-- Remplace l'ancien déclencheur (désactivé : il prévenait toute
-- l'entreprise, même pour un message privé). Il ne contient plus aucune clé.
create or replace function public.notify_new_chat_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  begin
    perform net.http_post(
      url := 'https://zvtemeajapxqcddpeege.supabase.co/functions/v1/notify-event',
      headers := jsonb_build_object('Content-Type', 'application/json'),
      body := jsonb_build_object('chatMessageId', new.id),
      timeout_milliseconds := 10000
    );
  exception when others then
    -- Jamais bloquant : le message est enregistré quoi qu'il arrive
    -- (l'application enverra la notification en secours).
    null;
  end;
  return new;
end;
$$;

drop trigger if exists trg_notify_new_chat_message on public.project_chat_messages;
create trigger trg_notify_new_chat_message
  after insert on public.project_chat_messages
  for each row execute function public.notify_new_chat_message();

-- Retour arrière (l'application reprend seule l'envoi des notifications) :
--   alter table public.project_chat_messages disable trigger trg_notify_new_chat_message;
