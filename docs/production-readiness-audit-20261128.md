# OneMaptech Production Readiness — Engineering Stress Test

**Date:** 2026-11-28  
**Repository:** `AmirilM/onemaptech.id`  
**Supabase project:** `onemaptech.id` (`coakkijbuuobopqvhudd`)  
**Scope:** Read-only application/repository review and live Supabase advisor/privilege inspection.  
**Status:** Critical access-control remediation prepared; production database change applied separately only after review.

## Executive summary

The live database was returning anonymous `SELECT` privilege on all six dashboard materialized views and the four dashboard base tables. Anonymous access to base tables was constrained by RLS policies that target `authenticated`, but the direct materialized-view grants bypassed that row-level protection because materialized views do not support RLS.

The dashboard's intended read path is through role-scoped `v_*` views. Direct materialized-view access is not required for normal client reads and should be denied.

## Evidence collected

### Supabase advisors

- Security: 7 `SECURITY DEFINER` view findings; 6 materialized-view API exposure findings; refresh RPC executable by anonymous and authenticated roles; leaked-password protection disabled.
- Performance: profiles RLS init-plan warning; `store_transactions` has no primary key; four unused-index notices.
- Health: no findings at inspection time.

### Direct privilege inspection

Before remediation:

- `anon` had `SELECT` on `mv_dashboard_store`, `mv_dashboard_area_manager`, `mv_dashboard_daily`, `mv_dashboard_store_daily`, `mv_leaderboard_store`, and `mv_top_product`.
- `anon` had `SELECT` on the seven scoped dashboard views.
- `anon` had SQL-level `SELECT` grants on `store_transactions`, `master_target`, `master_stores`, and `profiles`. The base-table RLS policies are scoped to `authenticated`, but removing anonymous grants provides defense in depth.
- `refresh_dashboard_views()` was executable by `anon`, `authenticated`, and `service_role`.
- Scope helper functions were not executable by `anon`; they were executable by `authenticated`.

## Remediation

See `sql/production-hardening-20261128.sql`.

1. Revoke `PUBLIC` and `anon` access to base tables; retain `SELECT` for authenticated users, subject to existing RLS.
2. Revoke all direct access to materialized views from API roles.
3. Restrict scoped dashboard views to authenticated users.
4. Restrict `refresh_dashboard_views()` to `service_role`.

The scoped views remain ordinary owner-context views with explicit role-aware predicates. Do not blindly switch them to `security_invoker=true`: the underlying materialized views are intentionally not granted to clients, and materialized views do not enforce RLS. A future architectural redesign can move internal aggregates into a private schema and expose carefully audited invoker-safe interfaces.

## Operational follow-up

- The daily refresh script must use a server-side service/secret key for the refresh RPC. Anonymous-key fallback is removed in this branch; without a privileged key, refresh is skipped with an explicit warning.
- Enable Supabase Auth leaked-password protection in project Auth settings.
- Add a stable primary key to `store_transactions` only after defining a deterministic transaction identity and checking duplicates. Do not invent a synthetic key without confirming ingestion semantics.
- Review the four unused indexes over a representative workload window before dropping any.
- Optimize the `profiles` RLS predicate with `(select auth.uid())` after validating the exact policy and query plans.
- Run the Supabase security and performance advisors again after the access-control change.
- Execute role-matrix integration tests for Store Supervisor, Area Manager, Regional Head, Admin, and anonymous sessions.

## Verification matrix

| Check | Before | Required after |
|---|---|---|
| Anonymous direct MV SELECT | Allowed | Denied |
| Anonymous base-table SELECT | SQL grant existed; RLS constrained rows | Denied at grant layer |
| Anonymous scoped-view SELECT | Allowed | Denied |
| Authenticated scoped-view SELECT | Allowed | Allowed, role-filtered |
| Authenticated direct MV SELECT | Denied | Denied |
| Anonymous refresh RPC | Allowed | Denied |
| Service-role refresh RPC | Allowed | Allowed |

## Limitations

This audit does not claim a full browser/E2E test or deployment certification. The repository's dashboard source paths could not all be resolved through the available GitHub file API, and no local browser runtime was attached. UI responsiveness, full login flows, role-specific rendered data, and end-to-end refresh execution remain to be tested in the application runtime.
