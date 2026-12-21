-- v2.10 : module Paye — personnel, pointage journalier, jours fériés,
-- acomptes et avances. La paye du mois est calculée par l'application :
--   (jours pointés + fériés payés) × prix par jour + partie fixe
--   − acomptes − avances.
--
-- Données sensibles : par défaut, SEUL LE DIRECTEUR voit ce module. Il peut
-- l'ouvrir aux autres rôles dans Paramètres > Droits par rôle. Un rôle sans
-- accès ne peut pas lire ces tables, même hors de l'application.
--
-- À appliquer après 2026_role_permissions.sql. Aucune donnée existante
-- n'est modifiée. Retour arrière : en bas.

create table if not exists public.payroll_workers (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  full_name text not null,
  job_title text not null default '',
  daily_rate numeric(14,2) not null default 0 check (daily_rate >= 0),
  fixed_salary numeric(14,2) not null default 0 check (fixed_salary >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- Un pointage par personne et par jour : 1 = journée, 0,5 = demi-journée.
create table if not exists public.payroll_attendance (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  worker_id uuid not null references public.payroll_workers(id) on delete cascade,
  day date not null,
  value numeric(3,2) not null default 1 check (value > 0 and value <= 1),
  created_at timestamptz not null default now(),
  unique (worker_id, day)
);

create index if not exists payroll_attendance_company_day_idx
  on public.payroll_attendance (company_id, day);

create table if not exists public.payroll_holidays (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  day date not null,
  label text not null default '',
  is_paid boolean not null default true,
  unique (company_id, day)
);

create table if not exists public.payroll_advances (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  worker_id uuid not null references public.payroll_workers(id) on delete cascade,
  day date not null,
  amount numeric(14,2) not null check (amount > 0),
  kind text not null default 'acompte' check (kind in ('acompte', 'avance')),
  note text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists payroll_advances_company_day_idx
  on public.payroll_advances (company_id, day);

-- Accès : membres de l'entreprise dont le rôle a accès au module Paye.
-- L'écriture demande en plus le droit « Modifier » (déclencheur).
do $$
declare
  t text;
begin
  foreach t in array array['payroll_workers', 'payroll_attendance',
                           'payroll_holidays', 'payroll_advances'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I on public.%I', t || '_access', t);
    execute format(
      'create policy %I on public.%I for all to authenticated
         using (company_id = public.current_user_company_id()
                and public.current_user_module_level(''paye'') <> ''none'')
         with check (company_id = public.current_user_company_id()
                and public.current_user_module_level(''paye'') <> ''none'')',
      t || '_access', t);
    execute format('drop trigger if exists trg_enforce_module_write on public.%I', t);
    execute format(
      'create trigger trg_enforce_module_write
         before insert or update or delete on public.%I
         for each row execute function public.enforce_module_write(''paye'')', t);
    if not exists (
      select 1 from pg_publication_tables
       where pubname = 'supabase_realtime' and schemaname = 'public'
         and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end;
$$;

-- Par défaut, la paye est fermée aux autres rôles que le directeur (un
-- réglage déjà fait par le directeur n'est pas écrasé).
insert into public.role_permissions (company_id, role, module, level)
select c.id, r.role, 'paye', 'none'
  from public.companies c
 cross join (values ('chef_projet'), ('acheteur')) as r(role)
on conflict (company_id, role, module) do nothing;

-- Retour arrière (supprime aussi les données de paye saisies) :
--   drop table public.payroll_advances, public.payroll_attendance,
--              public.payroll_holidays, public.payroll_workers;
--   delete from public.role_permissions where module = 'paye';
