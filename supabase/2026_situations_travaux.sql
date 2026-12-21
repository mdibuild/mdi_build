-- v2.14 : Situations de travaux (facturation à l'avancement).
-- Une situation est rattachée à un devis (le marché). Chaque ligne du devis
-- reçoit un avancement cumulé en % ; la situation facture la différence
-- avec la situation précédente, puis déduit la retenue de garantie et le
-- remboursement de l'avance.
--
-- Les lignes sont recopiées dans la situation (le devis peut ensuite être
-- modifié sans changer les situations déjà établies).
--
-- Droits : mêmes droits que « Devis & Factures » (module devis).
-- À appliquer après 2026_role_permissions.sql. Aucune donnée existante
-- n'est modifiée. Retour arrière : en bas.

create table if not exists public.work_situations (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  project_id uuid not null references public.projects(id) on delete cascade,
  quote_id uuid not null references public.project_quotes(id) on delete cascade,
  number integer not null check (number > 0),
  situation_date date not null default current_date,
  status text not null default 'brouillon'
    check (status in ('brouillon', 'validee', 'partielle', 'payee')),
  tax_rate numeric(5,2) not null default 19 check (tax_rate >= 0),
  discount_percent numeric(5,2) not null default 0
    check (discount_percent >= 0 and discount_percent <= 100),
  retention_percent numeric(5,2) not null default 5
    check (retention_percent >= 0 and retention_percent <= 100),
  advance_deduction numeric(14,2) not null default 0 check (advance_deduction >= 0),
  amount_paid numeric(14,2) not null default 0 check (amount_paid >= 0),
  notes text not null default '',
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (quote_id, number)
);

create index if not exists work_situations_project_idx
  on public.work_situations (project_id);

create table if not exists public.work_situation_lines (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  situation_id uuid not null references public.work_situations(id) on delete cascade,
  label text not null default '',
  unit text not null default 'u',
  quantity numeric(14,3) not null default 0,
  unit_price numeric(14,2) not null default 0,
  discount_percent numeric(5,2) not null default 0,
  -- Avancement cumulé de la situation précédente (figé) et de celle-ci.
  previous_percent numeric(6,2) not null default 0
    check (previous_percent >= 0 and previous_percent <= 100),
  progress_percent numeric(6,2) not null default 0
    check (progress_percent >= 0 and progress_percent <= 100),
  sort_order integer not null default 0
);

create index if not exists work_situation_lines_situation_idx
  on public.work_situation_lines (situation_id);

do $$
declare
  t text;
begin
  foreach t in array array['work_situations', 'work_situation_lines'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I on public.%I', t || '_access', t);
    execute format(
      'create policy %I on public.%I for all to authenticated
         using (company_id = public.current_user_company_id()
                and public.current_user_module_level(''devis'') <> ''none'')
         with check (company_id = public.current_user_company_id()
                and public.current_user_module_level(''devis'') <> ''none'')',
      t || '_access', t);
    execute format('drop trigger if exists trg_enforce_module_write on public.%I', t);
    execute format(
      'create trigger trg_enforce_module_write
         before insert or update or delete on public.%I
         for each row execute function public.enforce_module_write(''devis'')', t);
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

-- Date de dernière modification tenue à jour par la base.
create or replace function public.touch_work_situation()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_touch_work_situation on public.work_situations;
create trigger trg_touch_work_situation
  before update on public.work_situations
  for each row execute function public.touch_work_situation();

-- Retour arrière (supprime aussi les situations saisies) :
--   drop table public.work_situation_lines, public.work_situations;
--   drop function public.touch_work_situation();
