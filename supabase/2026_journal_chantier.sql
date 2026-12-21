-- v2.13 : module Journal de chantier — une page par chantier et par jour :
-- météo, effectif présent, arrêt de chantier, travaux réalisés, livraisons,
-- problèmes, visites et photos.
--
-- Les photos sont rangées dans le stockage existant « project-documents »,
-- dossier projects/<projet>/journal/<page>/… (comme les autres pièces du
-- projet) ; la table garde seulement leurs chemins.
--
-- Droits : module « journal » dans Paramètres > Droits par rôle. Sans
-- réglage, tous les rôles peuvent lire et écrire (comme les autres modules).
--
-- À appliquer après 2026_role_permissions.sql. Aucune donnée existante
-- n'est modifiée. Retour arrière : en bas.

create table if not exists public.site_journal_entries (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  project_id uuid not null references public.projects(id) on delete cascade,
  day date not null,
  weather text not null default ''
    check (weather in ('', 'soleil', 'nuageux', 'pluie', 'vent', 'chaleur', 'froid')),
  workers_count integer not null default 0 check (workers_count >= 0),
  is_stopped boolean not null default false,
  work_done text not null default '',
  deliveries text not null default '',
  issues text not null default '',
  visits text not null default '',
  photo_paths text[] not null default '{}',
  author_id uuid references auth.users(id) on delete set null,
  author_name text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (project_id, day)
);

create index if not exists site_journal_entries_company_day_idx
  on public.site_journal_entries (company_id, day);

alter table public.site_journal_entries enable row level security;

drop policy if exists site_journal_entries_access on public.site_journal_entries;
create policy site_journal_entries_access on public.site_journal_entries
  for all to authenticated
  using (company_id = public.current_user_company_id()
         and public.current_user_module_level('journal') <> 'none')
  with check (company_id = public.current_user_company_id()
              and public.current_user_module_level('journal') <> 'none');

-- Écriture réservée aux rôles qui ont le droit « Modifier ».
drop trigger if exists trg_enforce_module_write on public.site_journal_entries;
create trigger trg_enforce_module_write
  before insert or update or delete on public.site_journal_entries
  for each row execute function public.enforce_module_write('journal');

-- Date de dernière modification tenue à jour par la base.
create or replace function public.touch_site_journal_entry()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_touch_site_journal_entry on public.site_journal_entries;
create trigger trg_touch_site_journal_entry
  before update on public.site_journal_entries
  for each row execute function public.touch_site_journal_entry();

-- Actualisation automatique des écrans ouverts.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime' and schemaname = 'public'
       and tablename = 'site_journal_entries'
  ) then
    alter publication supabase_realtime add table public.site_journal_entries;
  end if;
end;
$$;

-- Retour arrière (supprime aussi les pages du journal ; les photos restent
-- dans le stockage, dossier projects/<projet>/journal/) :
--   drop table public.site_journal_entries;
--   drop function public.touch_site_journal_entry();
--   delete from public.role_permissions where module = 'journal';
