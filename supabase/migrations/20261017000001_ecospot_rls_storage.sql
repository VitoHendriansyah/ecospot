begin;

alter table public.profiles enable row level security;
alter table public.reports enable row level security;
alter table public.report_photos enable row level security;
alter table public.report_supports enable row level security;
alter table public.comments enable row level security;
alter table public.status_logs enable row level security;

revoke all on public.profiles, public.reports, public.report_photos,
  public.report_supports, public.comments, public.status_logs from public, anon, authenticated;
grant usage on schema public, extensions to authenticated;
grant select (id, nama, peran, created_at), update (nama, peran, fcm_token)
  on public.profiles to authenticated;
grant select, insert, update on public.reports to authenticated;
grant select, insert on public.report_photos to authenticated;
grant select, insert, delete on public.report_supports, public.comments to authenticated;
grant select on public.status_logs to authenticated;

create policy profiles_read on public.profiles for select to authenticated using (true);
create policy profiles_update on public.profiles for update to authenticated
  using (id = (select auth.uid()) or (select public.current_role()) = 'admin')
  with check (id = (select auth.uid()) or (select public.current_role()) = 'admin');

-- Approved clarification: officers can READ public reports, but only UPDATE assigned tasks.
create policy reports_read on public.reports for select to authenticated
  using (status <> 'ditolak' or reporter_id = (select auth.uid()) or (select public.current_role()) = 'admin');
create policy reports_insert on public.reports for insert to authenticated
  with check (reporter_id = (select auth.uid()) and (select public.current_role()) = 'warga');
create policy reports_update on public.reports for update to authenticated
  using ((select public.current_role()) = 'admin'
    or ((select public.current_role()) = 'petugas' and assigned_to = (select auth.uid())))
  with check ((select public.current_role()) = 'admin'
    or ((select public.current_role()) = 'petugas' and assigned_to = (select auth.uid())));

create policy report_photos_read on public.report_photos for select to authenticated
  using (exists (select 1 from public.reports r where r.id = report_id));
create policy report_photos_insert on public.report_photos for insert to authenticated
  with check (exists (
    select 1 from public.reports r where r.id = report_id and
      ((tipe = 'sebelum' and r.reporter_id = (select auth.uid())) or
       (tipe = 'sesudah' and r.assigned_to = (select auth.uid()) and (select public.current_role()) = 'petugas'))
  ));

create policy report_supports_read on public.report_supports for select to authenticated using (true);
create policy report_supports_insert on public.report_supports for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy report_supports_delete on public.report_supports for delete to authenticated
  using (user_id = (select auth.uid()));

create policy comments_read on public.comments for select to authenticated using (true);
create policy comments_insert on public.comments for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy comments_delete on public.comments for delete to authenticated
  using (user_id = (select auth.uid()) or (select public.current_role()) = 'admin');

create policy status_logs_read on public.status_logs for select to authenticated
  using (exists (select 1 from public.reports r where r.id = report_id and
    (r.reporter_id = (select auth.uid()) or r.assigned_to = (select auth.uid())
      or (select public.current_role()) = 'admin')));
-- No client write grant/policy: only log_status_change writes status_logs.

-- Keep bucket creation versioned. Dashboard instructions only verify this result.
insert into storage.buckets (id, name, public)
  values ('report-photos', 'report-photos', true)
  on conflict (id) do update set public = true;

-- Supabase already enables RLS on storage.objects; do not change managed schemas.
create policy ecospot_photos_read on storage.objects for select to anon, authenticated
  using (bucket_id = 'report-photos');
create policy ecospot_photos_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'report-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
-- No UPDATE or DELETE: upload uses a new UUID filename, upsert=false.

commit;
