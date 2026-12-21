-- v2.6 : droits de chaque rôle, module par module, réglés par le directeur.
--   none = aucun accès (module masqué)
--   read = consultation seule
--   edit = consultation et modification
-- Sans réglage, un rôle garde tous les droits : rien ne change pour l'équipe
-- tant que le directeur n'a rien restreint. Le directeur a toujours tous les
-- droits (personne ne peut se retrouver bloqué).
--
-- Aucune donnée existante n'est modifiée ni supprimée.
-- Retour arrière : voir en bas de ce fichier.

create table if not exists public.role_permissions (
  company_id uuid not null references public.companies(id) on delete cascade,
  role text not null check (role in ('chef_projet', 'acheteur')),
  module text not null,
  level text not null check (level in ('none', 'read', 'edit')),
  updated_at timestamptz not null default now(),
  primary key (company_id, role, module)
);

alter table public.role_permissions enable row level security;

-- Rôle de l'utilisateur connecté (lecture sans passer par les règles RLS).
create or replace function public.current_user_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role::text from public.profiles where id = auth.uid();
$$;

drop policy if exists role_permissions_select on public.role_permissions;
create policy role_permissions_select on public.role_permissions
  for select to authenticated
  using (company_id = public.current_user_company_id());

drop policy if exists role_permissions_write on public.role_permissions;
create policy role_permissions_write on public.role_permissions
  for all to authenticated
  using (company_id = public.current_user_company_id()
         and public.current_user_role() = 'directeur')
  with check (company_id = public.current_user_company_id()
              and public.current_user_role() = 'directeur');

-- Niveau de l'utilisateur connecté sur un module. Sans utilisateur (éditeur
-- SQL, fonctions serveur) : pas de restriction.
create or replace function public.current_user_module_level(p_module text)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select case
    when auth.uid() is null then 'edit'
    when p.role::text = 'directeur' then 'edit'
    else coalesce(
      (select rp.level from public.role_permissions rp
        where rp.company_id = p.company_id
          and rp.role = p.role::text
          and rp.module = p_module),
      'edit')
  end
  from public.profiles p
  where p.id = auth.uid();
$$;

-- Bloque toute écriture si le rôle n'a pas le droit de modifier le module.
-- Seules les écritures directes de l'utilisateur sont contrôlées : pas celles
-- déclenchées en cascade par la base (suppression d'un projet…).
create or replace function public.enforce_module_write()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row jsonb;
begin
  if pg_trigger_depth() > 1 then
    return coalesce(new, old);
  end if;

  if auth.uid() is not null
     and coalesce(public.current_user_module_level(tg_argv[0]), 'edit') <> 'edit' then
    -- Pièce jointe d'un achat, d'une tâche ou d'un rapport : le droit sur ce
    -- module suffit (un acheteur joint sa proforma sans gérer les Documents).
    if tg_table_name = 'project_documents' then
      v_row := to_jsonb(coalesce(new, old));
      if (v_row->>'purchase_id' is not null
            and public.current_user_module_level('achats') = 'edit')
         or (v_row->>'task_id' is not null
            and public.current_user_module_level('planning') = 'edit')
         or (v_row->>'report_id' is not null
            and public.current_user_module_level('reports') = 'edit') then
        return coalesce(new, old);
      end if;
    end if;

    raise exception 'Droits insuffisants : votre rôle ne permet pas de modifier ce module.'
      using errcode = '42501';
  end if;

  return coalesce(new, old);
end;
$$;

-- Module de chaque table (les tables absentes sont ignorées).
do $$
declare
  item record;
begin
  for item in
    select * from (values
      ('projects', 'projects'),
      ('checklist_items', 'checklist'),
      ('spaces', 'metrage'),
      ('space_openings', 'metrage'),
      ('project_quantity_items', 'metrage'),
      ('project_quotes', 'devis'),
      ('project_quote_items', 'devis'),
      ('project_invoices', 'devis'),
      ('project_invoice_items', 'devis'),
      ('project_tasks', 'planning'),
      ('project_task_dependencies', 'planning'),
      ('purchases', 'achats'),
      ('purchase_items', 'achats'),
      ('purchase_events', 'achats'),
      ('project_documents', 'documents'),
      ('project_reports', 'reports'),
      ('project_report_sections', 'reports'),
      ('project_report_sources', 'reports'),
      ('clients', 'contacts'),
      ('suppliers', 'contacts'),
      ('companies', 'company'),
      ('tax_rates', 'company')
    ) as t(table_name, module)
  loop
    if to_regclass('public.' || item.table_name) is not null then
      execute format('drop trigger if exists trg_enforce_module_write on public.%I',
                     item.table_name);
      execute format(
        'create trigger trg_enforce_module_write
           before insert or update or delete on public.%I
           for each row execute function public.enforce_module_write(%L)',
        item.table_name, item.module);
    end if;
  end loop;
end;
$$;

-- Chat : écrire, modifier ou supprimer un message. Les accusés ✓✓ restent
-- permis à tout le monde, même en consultation seule.
drop trigger if exists trg_enforce_module_write on public.project_chat_messages;
create trigger trg_enforce_module_write
  before insert or delete or update of text_content on public.project_chat_messages
  for each row execute function public.enforce_module_write('chat');

-- Rôles : un utilisateur peut modifier son propre profil (nom…), mais ni son
-- rôle ni son entreprise. Sinon, il pourrait se donner tous les droits.
create or replace function public.protect_profile_role()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null
     and (new.role is distinct from old.role
          or new.company_id is distinct from old.company_id) then
    if new.company_id is distinct from old.company_id
       or public.current_user_role() is distinct from 'directeur' then
      raise exception 'Seul le directeur peut changer un rôle.'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_protect_profile_role on public.profiles;
create trigger trg_protect_profile_role
  before update on public.profiles
  for each row execute function public.protect_profile_role();

-- Le directeur change le rôle d'un membre de son équipe (il reste toujours
-- au moins un directeur dans l'entreprise).
create or replace function public.set_user_role(p_user_id uuid, p_role text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_company uuid;
  v_target_role text;
begin
  if public.current_user_role() is distinct from 'directeur' then
    raise exception 'Seul le directeur peut changer un rôle.'
      using errcode = '42501';
  end if;
  if p_role not in ('directeur', 'chef_projet', 'acheteur') then
    raise exception 'Rôle inconnu : %', p_role;
  end if;

  v_company := public.current_user_company_id();
  select role::text into v_target_role from public.profiles
    where id = p_user_id and company_id = v_company;
  if not found then
    raise exception 'Utilisateur introuvable dans votre entreprise.';
  end if;

  if v_target_role = 'directeur' and p_role <> 'directeur'
     and (select count(*) from public.profiles
           where company_id = v_company and role::text = 'directeur') <= 1 then
    raise exception 'L''entreprise doit garder au moins un directeur.';
  end if;

  update public.profiles set role = p_role::public.user_role where id = p_user_id;
end;
$$;

revoke all on function public.set_user_role(uuid, text) from public;
grant execute on function public.set_user_role(uuid, text) to authenticated;

-- Notifications : rattache ce téléphone au compte connecté, même s'il était
-- enregistré au nom d'un autre compte (changement d'utilisateur).
create or replace function public.register_device_token(p_token text, p_platform text)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.device_tokens (company_id, profile_id, fcm_token, platform)
  select p.company_id, p.id, p_token, p_platform
    from public.profiles p
   where p.id = auth.uid()
  on conflict (fcm_token) do update
    set company_id = excluded.company_id,
        profile_id = excluded.profile_id,
        platform = excluded.platform;
$$;

revoke all on function public.register_device_token(text, text) from public;
grant execute on function public.register_device_token(text, text) to authenticated;

-- Temps réel : un changement de droits s'applique sans relancer l'appli.
do $$
declare
  t text;
begin
  foreach t in array array['role_permissions', 'profiles'] loop
    if not exists (
      select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end;
$$;

-- Retour arrière (retire tous les contrôles, ne touche à aucune donnée) :
--   drop function public.enforce_module_write() cascade;
--   drop function public.protect_profile_role() cascade;
--   alter publication supabase_realtime drop table public.role_permissions;
--   alter publication supabase_realtime drop table public.profiles;
--   drop table public.role_permissions;
