-- v2.15 : Encaissements — chaque somme reçue d'un client (date, montant,
-- mode de paiement, référence…) avec un reçu numéroté REC-AAAA-NNN.
--
-- Un encaissement peut régler une facture ou une situation de travaux : la
-- base met alors à jour le « déjà réglé » et l'état de la pièce (payée en
-- partie, payée). Il peut aussi être une avance sur un devis, ou n'être lié
-- à aucune pièce.
--
-- À partir de ce script, le « déjà réglé » des factures et des situations
-- n'est plus modifiable à la main : il bouge seulement avec les
-- encaissements (les montants déjà saisis sont conservés).
--
-- Droits : module « encaissements ». Le directeur a tous les droits ; les
-- autres rôles n'y ont pas accès tant qu'il ne l'a pas ouvert (Paramètres →
-- Droits par rôle), comme le Budget.
--
-- À appliquer après 2026_role_permissions.sql et
-- 2026_situations_travaux.sql. Aucune donnée existante n'est modifiée ni
-- supprimée. Retour arrière : en bas de ce fichier.

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  project_id uuid not null references public.projects(id) on delete cascade,
  client_id uuid references public.clients(id) on delete set null,
  -- Pièce réglée (une au plus) ou devis dont c'est une avance.
  invoice_id uuid references public.project_invoices(id) on delete set null,
  situation_id uuid references public.work_situations(id) on delete set null,
  quote_id uuid references public.project_quotes(id) on delete set null,
  number text not null,
  payment_date date not null default current_date,
  amount numeric(14,2) not null check (amount > 0),
  method text not null default 'especes'
    check (method in ('especes', 'cheque', 'virement', 'versement',
                      'effet', 'carte', 'autre')),
  reference text not null default '',
  bank text not null default '',
  payer_name text not null default '',
  notes text not null default '',
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (company_id, number),
  check (invoice_id is null or situation_id is null)
);

create index if not exists payments_project_idx
  on public.payments (project_id, payment_date desc);
create index if not exists payments_invoice_idx
  on public.payments (invoice_id) where invoice_id is not null;
create index if not exists payments_situation_idx
  on public.payments (situation_id) where situation_id is not null;

-- Niveau de l'utilisateur sur un module, avec un niveau par défaut choisi
-- (les données sensibles sont fermées tant que le directeur n'a rien ouvert).
create or replace function public.current_user_module_level_or(
  p_module text,
  p_default text
)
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
      p_default)
  end
  from public.profiles p
  where p.id = auth.uid();
$$;

alter table public.payments enable row level security;

drop policy if exists payments_access on public.payments;
create policy payments_access on public.payments
  for all to authenticated
  using (company_id = public.current_user_company_id()
         and public.current_user_module_level_or('encaissements', 'none')
             <> 'none')
  with check (company_id = public.current_user_company_id()
              and public.current_user_module_level_or('encaissements', 'none')
                  = 'edit');

drop trigger if exists trg_enforce_module_write on public.payments;
create trigger trg_enforce_module_write
  before insert or update or delete on public.payments
  for each row execute function public.enforce_module_write('encaissements');

-- Total TTC d'une facture (même calcul que l'application : remises de
-- ligne, remise globale, TVA).
create or replace function public.invoice_total_ttc(p_invoice uuid)
returns numeric
language sql
stable
set search_path = public
as $$
  select coalesce(sum(it.quantity * it.unit_price
                      * (1 - coalesce(it.discount_percent, 0) / 100)), 0)
         * (1 - coalesce(i.discount_percent, 0) / 100)
         * (1 + i.tax_rate / 100)
  from public.project_invoices i
  left join public.project_invoice_items it on it.invoice_id = i.id
  where i.id = p_invoice
  group by i.id, i.discount_percent, i.tax_rate;
$$;

-- Net à payer d'une situation (travaux de la période TTC − retenue de
-- garantie − remboursement de l'avance), comme dans l'application.
create or replace function public.situation_net_amount(p_situation uuid)
returns numeric
language sql
stable
set search_path = public
as $$
  select coalesce(sum(l.quantity * l.unit_price
                      * (1 - l.discount_percent / 100)
                      * (l.progress_percent - l.previous_percent) / 100), 0)
         * (1 - s.discount_percent / 100)
         * (1 + s.tax_rate / 100)
         * (1 - s.retention_percent / 100)
         - s.advance_deduction
  from public.work_situations s
  left join public.work_situation_lines l on l.situation_id = s.id
  where s.id = p_situation
  group by s.id, s.discount_percent, s.tax_rate, s.retention_percent,
           s.advance_deduction;
$$;

-- Ajoute (ou retire) un montant au « déjà réglé » de la pièce et met son
-- état à jour. Seules les pièces de la même entreprise sont touchées.
create or replace function public.apply_payment_amount(
  p_company uuid,
  p_invoice uuid,
  p_situation uuid,
  p_delta numeric
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_invoice is not null then
    update public.project_invoices i
       set amount_paid = greatest(0, round(i.amount_paid + p_delta, 2))
     where i.id = p_invoice and i.company_id = p_company;
    update public.project_invoices i
       set status = case
             when i.status in ('brouillon', 'annulee') then i.status
             when i.amount_paid <= 0.005 then 'emise'
             when i.amount_paid
                  >= coalesce(public.invoice_total_ttc(i.id), 0) - 0.005
               then 'payee'
             else 'partielle'
           end
     where i.id = p_invoice and i.company_id = p_company;
  end if;
  if p_situation is not null then
    update public.work_situations s
       set amount_paid = greatest(0, round(s.amount_paid + p_delta, 2))
     where s.id = p_situation and s.company_id = p_company;
    update public.work_situations s
       set status = case
             when s.status = 'brouillon' then s.status
             when s.amount_paid <= 0.005 then 'validee'
             when s.amount_paid
                  >= coalesce(public.situation_net_amount(s.id), 0) - 0.005
               then 'payee'
             else 'partielle'
           end
     where s.id = p_situation and s.company_id = p_company;
  end if;
end;
$$;

revoke all on function public.apply_payment_amount(uuid, uuid, uuid, numeric)
  from public, anon, authenticated;

create or replace function public.payments_apply()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    perform public.apply_payment_amount(
      old.company_id, old.invoice_id, old.situation_id, -old.amount);
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    perform public.apply_payment_amount(
      new.company_id, new.invoice_id, new.situation_id, new.amount);
  end if;
  return null;
end;
$$;

drop trigger if exists trg_payments_apply on public.payments;
create trigger trg_payments_apply
  after insert or update or delete on public.payments
  for each row execute function public.payments_apply();

-- Date de dernière modification tenue à jour par la base.
create or replace function public.touch_payment()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_touch_payment on public.payments;
create trigger trg_touch_payment
  before update on public.payments
  for each row execute function public.touch_payment();

-- Le « déjà réglé » d'une facture ou d'une situation ne se modifie plus à
-- la main : seuls les encaissements le font bouger (une nouvelle pièce
-- part de 0).
create or replace function public.protect_amount_paid()
returns trigger
language plpgsql
as $$
begin
  if pg_trigger_depth() = 1 then
    if tg_op = 'INSERT' then
      new.amount_paid := 0;
    else
      new.amount_paid := old.amount_paid;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_protect_amount_paid on public.project_invoices;
create trigger trg_protect_amount_paid
  before insert or update on public.project_invoices
  for each row execute function public.protect_amount_paid();

drop trigger if exists trg_protect_amount_paid on public.work_situations;
create trigger trg_protect_amount_paid
  before insert or update on public.work_situations
  for each row execute function public.protect_amount_paid();

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime' and schemaname = 'public'
       and tablename = 'payments'
  ) then
    alter publication supabase_realtime add table public.payments;
  end if;
end;
$$;

-- Retour arrière (supprime aussi les encaissements saisis ; le « déjà
-- réglé » des pièces garde sa dernière valeur) :
--   drop trigger trg_protect_amount_paid on public.project_invoices;
--   drop trigger trg_protect_amount_paid on public.work_situations;
--   drop function public.protect_amount_paid();
--   drop table public.payments;
--   drop function public.payments_apply();
--   drop function public.touch_payment();
--   drop function public.apply_payment_amount(uuid, uuid, uuid, numeric);
--   drop function public.invoice_total_ttc(uuid);
--   drop function public.situation_net_amount(uuid);
--   drop function public.current_user_module_level_or(text, text);
