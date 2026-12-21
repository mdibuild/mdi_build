-- v2.9 : chat comme WhatsApp — répondre à un message (glisser vers la
-- droite) et réagir avec un emoji (❤️ 👍 😂…).
--
-- Aucune donnée existante n'est modifiée. Retour arrière : en bas.

-- Message auquel on répond (le lien disparaît si l'original est supprimé).
alter table public.project_chat_messages
  add column if not exists reply_to_id uuid
    references public.project_chat_messages(id) on delete set null;

-- Réactions : { identifiant de la personne : emoji }, une par personne.
alter table public.project_chat_messages
  add column if not exists reactions jsonb not null default '{}'::jsonb;

-- Ajoute, change ou retire (p_emoji vide) MA réaction, sans toucher à celle
-- des autres même si deux personnes réagissent au même instant. Seuls les
-- messages que je peux voir sont concernés.
create or replace function public.chat_react(p_message_id uuid, p_emoji text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'Non authentifié.' using errcode = '42501';
  end if;

  update public.project_chat_messages m
     set reactions = case
           when coalesce(trim(p_emoji), '') = '' then m.reactions - v_me::text
           else m.reactions || jsonb_build_object(v_me::text, left(trim(p_emoji), 16))
         end
   where m.id = p_message_id
     and m.company_id = (select company_id from public.profiles where id = v_me)
     and (m.recipient_id is null or m.recipient_id = v_me or m.sender_id = v_me);
end;
$$;

revoke all on function public.chat_react(uuid, text) from public;
grant execute on function public.chat_react(uuid, text) to authenticated;

-- Retour arrière :
--   drop function public.chat_react(uuid, text);
--   alter table public.project_chat_messages drop column reactions;
--   alter table public.project_chat_messages drop column reply_to_id;
