-- Production access hardening for OneMaptech dashboard.
-- Run in Supabase SQL Editor after reviewing the current role model.
-- This migration is intentionally additive/restrictive: it does not change data,
-- table definitions, row-level policies, or the existing scoped view predicates.

begin;

-- Base tables are never intended for anonymous dashboard access.
revoke all privileges on table
  public.store_transactions,
  public.master_target,
  public.master_stores,
  public.profiles
from public, anon;
grant select on table
  public.store_transactions,
  public.master_target,
  public.master_stores,
  public.profiles
to authenticated;

-- Materialized views do not support RLS. Do not expose them through the Data API.
revoke all privileges on table
  public.mv_dashboard_store,
  public.mv_dashboard_area_manager,
  public.mv_dashboard_daily,
  public.mv_dashboard_store_daily,
  public.mv_leaderboard_store,
  public.mv_top_product
from public, anon, authenticated;

-- Keep the existing scoped views as the only dashboard read interface.
revoke all privileges on table
  public.v_dashboard_store,
  public.v_dashboard_store_daily,
  public.v_leaderboard_store,
  public.v_dashboard_area_manager,
  public.v_dashboard_daily,
  public.v_top_product,
  public.v_dashboard_latest_date
from public, anon;

grant select on table
  public.v_dashboard_store,
  public.v_dashboard_store_daily,
  public.v_leaderboard_store,
  public.v_dashboard_area_manager,
  public.v_dashboard_daily,
  public.v_top_product,
  public.v_dashboard_latest_date
to authenticated;

-- Refresh is a privileged maintenance operation, never a client RPC.
revoke execute on function public.refresh_dashboard_views()
from public, anon, authenticated;
grant execute on function public.refresh_dashboard_views()
to service_role;

commit;

-- Post-apply verification (run separately):
-- select c.relname,
--   has_table_privilege('anon', c.oid, 'select') as anon_select,
--   has_table_privilege('authenticated', c.oid, 'select') as authenticated_select
-- from pg_class c join pg_namespace n on n.oid = c.relnamespace
-- where n.nspname = 'public'
--   and c.relname in ('store_transactions','master_target','master_stores','profiles',
--     'mv_dashboard_store','mv_dashboard_area_manager','mv_dashboard_daily',
--     'mv_dashboard_store_daily','mv_leaderboard_store','mv_top_product',
--     'v_dashboard_store','v_dashboard_store_daily','v_leaderboard_store',
--     'v_dashboard_area_manager','v_dashboard_daily','v_top_product',
--     'v_dashboard_latest_date')
-- order by c.relname;
