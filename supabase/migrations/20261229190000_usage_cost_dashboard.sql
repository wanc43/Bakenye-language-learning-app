-- Monthly infrastructure usage and cost reporting.
-- All records are private to active super administrators.

create table if not exists public.admin_usage_cost_snapshots (
  month_start date primary key,
  supabase_plan text not null default 'free'
    check (supabase_plan in ('free', 'pro', 'team', 'enterprise')),
  supabase_plan_monthly_usd numeric(12,2) not null default 0 check (supabase_plan_monthly_usd >= 0),
  supabase_estimated_bill_usd numeric(12,2) not null default 0 check (supabase_estimated_bill_usd >= 0),
  actual_bill_usd numeric(12,2) check (actual_bill_usd is null or actual_bill_usd >= 0),
  database_size_bytes bigint not null default 0 check (database_size_bytes >= 0),
  storage_size_bytes bigint not null default 0 check (storage_size_bytes >= 0),
  cached_egress_gb numeric(12,3) not null default 0 check (cached_egress_gb >= 0),
  uncached_egress_gb numeric(12,3) not null default 0 check (uncached_egress_gb >= 0),
  monthly_active_users integer not null default 0 check (monthly_active_users >= 0),
  play_console_status text not null default 'not_registered'
    check (play_console_status in ('not_registered', 'pending', 'registered')),
  play_console_fee_usd numeric(12,2) not null default 25 check (play_console_fee_usd >= 0),
  microsoft_store_status text not null default 'not_registered'
    check (microsoft_store_status in ('not_registered', 'pending', 'registered')),
  microsoft_store_fee_usd numeric(12,2) not null default 0 check (microsoft_store_fee_usd >= 0),
  other_monthly_costs_usd numeric(12,2) not null default 0 check (other_monthly_costs_usd >= 0),
  exchange_rate_ugx_per_usd numeric(14,4) not null default 0 check (exchange_rate_ugx_per_usd >= 0),
  notes text not null default '',
  created_by uuid references public.profiles(id),
  updated_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint admin_usage_month_start_first_day check (extract(day from month_start) = 1)
);

create table if not exists public.admin_usage_budget_settings (
  id boolean primary key default true check (id),
  monthly_budget_usd numeric(12,2) not null default 0 check (monthly_budget_usd >= 0),
  warning_threshold_percent integer not null default 80 check (warning_threshold_percent between 1 and 100),
  annual_budget_usd numeric(12,2) not null default 0 check (annual_budget_usd >= 0),
  exchange_rate_ugx_per_usd numeric(14,4) not null default 0 check (exchange_rate_ugx_per_usd >= 0),
  updated_by uuid references public.profiles(id),
  updated_at timestamptz not null default now()
);

alter table public.admin_usage_cost_snapshots enable row level security;
alter table public.admin_usage_budget_settings enable row level security;
revoke all on public.admin_usage_cost_snapshots from anon, authenticated;
revoke all on public.admin_usage_budget_settings from anon, authenticated;
grant select, insert, update, delete on public.admin_usage_cost_snapshots to authenticated;
grant select, insert, update, delete on public.admin_usage_budget_settings to authenticated;

drop policy if exists admin_usage_snapshots_super_admin_all on public.admin_usage_cost_snapshots;
create policy admin_usage_snapshots_super_admin_all on public.admin_usage_cost_snapshots
for all to authenticated
using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'super_admin' and p.status = 'active'))
with check (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'super_admin' and p.status = 'active'));

drop policy if exists admin_usage_budget_super_admin_all on public.admin_usage_budget_settings;
create policy admin_usage_budget_super_admin_all on public.admin_usage_budget_settings
for all to authenticated
using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'super_admin' and p.status = 'active'))
with check (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'super_admin' and p.status = 'active'));

create or replace function public.set_admin_usage_cost_updated_at()
returns trigger language plpgsql set search_path = ''
as $$ begin new.updated_at := now(); return new; end; $$;

drop trigger if exists admin_usage_cost_snapshots_updated_at on public.admin_usage_cost_snapshots;
create trigger admin_usage_cost_snapshots_updated_at before update on public.admin_usage_cost_snapshots
for each row execute function public.set_admin_usage_cost_updated_at();

drop trigger if exists admin_usage_budget_settings_updated_at on public.admin_usage_budget_settings;
create trigger admin_usage_budget_settings_updated_at before update on public.admin_usage_budget_settings
for each row execute function public.set_admin_usage_cost_updated_at();

revoke all on function public.set_admin_usage_cost_updated_at() from public, anon, authenticated;
