-- M8 server-only access. RLS bypass does not imply table/column privileges.
-- Keep authenticated/anon policies and grants unchanged, including token privacy.
begin;

grant usage on schema public to service_role;
grant select (id, reporter_id, assigned_to, status, updated_at)
  on public.reports to service_role;
grant select (id, report_id, status)
  on public.status_logs to service_role;
grant select (id, peran, fcm_token), update (fcm_token)
  on public.profiles to service_role;

commit;
