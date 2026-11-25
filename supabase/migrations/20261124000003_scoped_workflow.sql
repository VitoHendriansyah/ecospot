begin;

alter table public.reports add column routing_version integer not null default 0 check(routing_version>=0);
alter table public.reports add column original_wilayah_id uuid references public.wilayah(id);
alter table public.reports add column wilayah_sumber text;
create table public.report_routing_logs (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports(id) on delete cascade,
  aksi text not null check(aksi in ('teruskan','pindah')),
  from_wilayah_id uuid not null references public.wilayah(id),
  to_wilayah_id uuid not null references public.wilayah(id),
  verifier_wilayah_id uuid references public.wilayah(id),
  actor_id uuid not null references public.profiles(id),
  alasan text not null check(length(btrim(alasan)) between 1 and 1000),
  request_id uuid not null,
  routing_version integer not null,
  from_nama text not null,
  to_nama text not null,
  created_at timestamptz not null default clock_timestamp(),
  unique(actor_id,request_id), unique(report_id,routing_version)
);
create unique index routing_once_per_kelurahan on public.report_routing_logs(report_id,verifier_wilayah_id) where aksi='teruskan';
create index routing_report_idx on public.report_routing_logs(report_id,created_at,id);
alter table public.report_routing_logs enable row level security;
revoke all on public.report_routing_logs from public,anon,authenticated;
grant select on public.report_routing_logs to authenticated;

create function public.my_scope() returns uuid language sql stable security definer set search_path='' as $$
 select wilayah_id from public.profiles where id=auth.uid();
$$;
create function public.in_my_scope(target uuid) returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from public.wilayah_closure c
   join public.profiles p on p.wilayah_id=c.ancestor_id where p.id=auth.uid() and c.descendant_id=target);
$$;
create function public.scoped_report_read(s public.report_status,owner_id uuid,w uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and case public.current_role()
  when 'verifikator' then public.in_my_scope(w) and (s<>'ditolak' or owner_id=auth.uid())
  when 'admin' then public.in_my_scope(w)
  else s<>'ditolak' or owner_id=auth.uid() end;
$$;
create function public.scoped_operator(w uuid) returns boolean language sql stable security definer set search_path='' as $$
 select public.current_role() in ('admin','verifikator') and public.in_my_scope(w);
$$;
revoke all on function public.my_scope(),public.in_my_scope(uuid),public.scoped_report_read(public.report_status,uuid,uuid),public.scoped_operator(uuid) from public,anon;
grant execute on function public.my_scope(),public.in_my_scope(uuid),public.scoped_report_read(public.report_status,uuid,uuid),public.scoped_operator(uuid) to authenticated;

drop policy reports_read on public.reports;
create policy reports_read on public.reports for select to authenticated using(public.scoped_report_read(status,reporter_id,wilayah_id));
-- Legacy NULL reports have no administrative scope yet: city admins may inspect
-- only those whose coordinates are inside their city polygon, to fill the NULL.
create policy reports_legacy_city_read on public.reports for select to authenticated using(wilayah_id is null
 and public.current_role()='admin' and exists(select 1 from public.wilayah w where w.id=public.my_scope()
   and w.level='kota' and extensions.st_covers(w.geometri,lokasi::extensions.geometry)));
drop policy reports_update on public.reports;
create policy reports_update on public.reports for update to authenticated
using((public.current_role()='admin' and public.in_my_scope(wilayah_id))
 or (public.current_role()='verifikator' and status='baru' and public.in_my_scope(wilayah_id))
 or (public.current_role()='petugas' and assigned_to=auth.uid() and public.in_my_scope(wilayah_id)))
with check((public.current_role() in ('admin','verifikator') and public.in_my_scope(wilayah_id))
 or (public.current_role()='petugas' and assigned_to=auth.uid() and public.in_my_scope(wilayah_id)));
revoke update on public.reports from authenticated;
grant update(status,assigned_to,alasan_penolakan) on public.reports to authenticated;
drop policy status_logs_read on public.status_logs;
create policy status_logs_read on public.status_logs for select to authenticated using(exists(
 select 1 from public.reports r where r.id=report_id and (r.reporter_id=auth.uid() or r.assigned_to=auth.uid() or public.scoped_operator(r.wilayah_id)
   or (public.current_role()='admin' and r.wilayah_id is null))));
create policy routing_logs_read on public.report_routing_logs for select to authenticated using(exists(
 select 1 from public.reports r where r.id=report_id and (r.reporter_id=auth.uid() or r.assigned_to=auth.uid() or public.scoped_operator(r.wilayah_id))));
drop policy comments_read on public.comments;
create policy comments_read on public.comments for select to authenticated using(exists(select 1 from public.reports r where r.id=report_id));
drop policy comments_insert on public.comments;
create policy comments_insert on public.comments for insert to authenticated with check(user_id=auth.uid() and exists(select 1 from public.reports r where r.id=report_id));
drop policy comments_delete on public.comments;
create policy comments_delete on public.comments for delete to authenticated using(exists(select 1 from public.reports r where r.id=report_id and (user_id=auth.uid() or (public.current_role()='admin' and public.in_my_scope(r.wilayah_id)))));
drop policy report_supports_read on public.report_supports;
create policy report_supports_read on public.report_supports for select to authenticated using(exists(select 1 from public.reports r where r.id=report_id));
drop policy report_supports_insert on public.report_supports;
create policy report_supports_insert on public.report_supports for insert to authenticated with check(user_id=auth.uid() and exists(select 1 from public.reports r where r.id=report_id));
drop policy report_supports_delete on public.report_supports;
create policy report_supports_delete on public.report_supports for delete to authenticated using(user_id=auth.uid() and exists(select 1 from public.reports r where r.id=report_id));
drop policy report_photos_insert on public.report_photos;
create policy report_photos_insert on public.report_photos for insert to authenticated with check(exists(
 select 1 from public.reports r where r.id=report_id and ((tipe='sebelum' and r.reporter_id=auth.uid())
  or (tipe='sesudah' and r.assigned_to=auth.uid() and public.current_role()='petugas' and public.in_my_scope(r.wilayah_id) and r.status='diproses'))));

create or replace function public.protect_profile_fields() returns trigger
language plpgsql security definer set search_path='' as $$
declare scope uuid; new_level text;
begin
 if auth.uid() is null then return new; end if; -- trusted SQL bootstrap only; no anonymous UPDATE grant
 if new.id is distinct from old.id or new.created_at is distinct from old.created_at then raise exception 'Identitas profil tidak dapat diubah.'; end if;
 if new.peran is distinct from old.peran or new.wilayah_id is distinct from old.wilayah_id then
  if public.current_role()<>'admin' then raise exception 'Hanya admin yang dapat mengubah peran dan cakupan.'; end if;
  if old.id=auth.uid() then raise exception 'Admin tidak dapat mengubah peran atau cakupannya sendiri.'; end if;
  if old.peran='admin' and old.wilayah_id is null then raise exception 'Cakupan admin lama harus ditetapkan operator terlebih dahulu.';end if;
  if old.peran='petugas' and old.wilayah_id is null and not exists(select 1 from public.wilayah where id=public.my_scope() and level='kota') then
   raise exception 'Cakupan petugas lama harus ditetapkan admin kota.';end if;
  if (old.wilayah_id is not null and not public.in_my_scope(old.wilayah_id)) or not public.in_my_scope(new.wilayah_id) then
   raise exception 'Cakupan akun berada di luar kewenangan Anda.';
  end if;
  select level into new_level from public.wilayah where id=new.wilayah_id;
  if (new.peran='verifikator' and new_level<>'kelurahan') or (new.peran='admin' and new_level not in ('kota','kecamatan')) then
   raise exception 'Level cakupan tidak sesuai peran.';
  end if;
  if new.wilayah_id is null then raise exception 'Cakupan akun wajib diisi.'; end if;
  if exists(select 1 from public.reports r where r.assigned_to=old.id and r.status in ('diverifikasi','diproses')
    and (new.peran<>'petugas' or not public.is_within_scope(r.wilayah_id,new.wilayah_id))) then
   raise exception 'Akun masih memiliki tugas aktif yang tidak sesuai cakupan baru.';
  end if;
 end if;
 if old.id<>auth.uid() and (new.nama is distinct from old.nama or new.fcm_token is distinct from old.fcm_token) then
  raise exception 'Anda hanya dapat mengubah nama dan token milik sendiri.';
 end if;
 return new;
end; $$;
-- Role/scope is an atomic RPC operation; self name/token update remains available.
revoke update(peran) on public.profiles from authenticated;
create function public.manage_scoped_user(p_user_id uuid,p_role public.user_role,p_wilayah_id uuid,
 p_expected_role public.user_role,p_expected_wilayah_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare target public.profiles%rowtype; result jsonb;
begin
 perform pg_catalog.pg_advisory_xact_lock(2172,20261125);
 if auth.uid() is null or public.current_role()<>'admin' or public.my_scope() is null then raise exception 'Akses pengelolaan pengguna ditolak.'; end if;
 if p_user_id=auth.uid() then raise exception 'Admin tidak dapat mengubah peran atau cakupannya sendiri.';end if;
 select * into target from public.profiles where id=p_user_id for update;
 if not found then raise exception 'Pengguna tidak tersedia.'; end if;
 if target.peran is distinct from p_expected_role or target.wilayah_id is distinct from p_expected_wilayah_id then
  raise exception 'Profil sudah berubah. Muat ulang pengguna.';
 end if;
 -- All source/destination/active-task rules are also enforced by the trigger.
 update public.profiles set peran=p_role,wilayah_id=p_wilayah_id where id=p_user_id;
 select jsonb_build_object('id',p.id,'nama',p.nama,'peran',p.peran,'wilayah_id',p.wilayah_id,
   'wilayah',jsonb_build_object('nama',w.nama,'level',w.level)) into result
   from public.profiles p left join public.wilayah w on w.id=p.wilayah_id where p.id=p_user_id;
 return result;
end; $$;

create or replace function public.enforce_status_transition() returns trigger
language plpgsql security definer set search_path='' as $$
declare actor_role public.user_role := public.current_role();
begin
 if tg_op='INSERT' then
  if new.status<>'baru' or new.support_count<>0 or new.verified_by is not null or new.assigned_to is not null
    or new.verified_at is not null or new.resolved_at is not null or new.alasan_penolakan is not null then
   raise exception 'Laporan baru harus dimulai dengan status Baru.';
  end if;
  new.created_at:=now();new.updated_at:=now();return new;
 end if;
 if pg_trigger_depth()>1 and (to_jsonb(new)-'support_count'-'updated_at')=(to_jsonb(old)-'support_count'-'updated_at') then
  new.updated_at:=now();return new;
 end if;
 if new.id is distinct from old.id or new.reporter_id is distinct from old.reporter_id or new.created_at is distinct from old.created_at
  or new.support_count is distinct from old.support_count or new.verified_at is distinct from old.verified_at
  or new.resolved_at is distinct from old.resolved_at or new.verified_by is distinct from old.verified_by then raise exception 'Kolom otomatis laporan tidak dapat diubah langsung.'; end if;
 if auth.uid() is not null then
  if actor_role='petugas' then
   if old.assigned_to is distinct from auth.uid() or not public.in_my_scope(old.wilayah_id)
    or (to_jsonb(new)-'status'-'updated_at') is distinct from (to_jsonb(old)-'status'-'updated_at') then
    raise exception 'Petugas hanya dapat memperbarui status tugas dalam cakupannya.';
   end if;
  elsif actor_role in ('admin','verifikator') then
   if not public.in_my_scope(old.wilayah_id) and not(old.wilayah_id is null and actor_role='admin' and new.status=old.status) then
    raise exception 'Laporan berada di luar cakupan akun.';
   end if;
   if (to_jsonb(new)-array['status','assigned_to','alasan_penolakan','wilayah_id','routing_version','original_wilayah_id','wilayah_sumber','updated_at'])
     is distinct from (to_jsonb(old)-array['status','assigned_to','alasan_penolakan','wilayah_id','routing_version','original_wilayah_id','wilayah_sumber','updated_at']) then
    raise exception 'Isi laporan tidak dapat diubah melalui tindakan ini.';
   end if;
   if actor_role='verifikator' and (old.status<>'baru' or new.assigned_to is distinct from old.assigned_to) then
    raise exception 'Verifikator hanya dapat memeriksa laporan Baru dalam kelurahannya.';
   end if;
  else raise exception 'Anda tidak memiliki akses untuk mengubah laporan ini.';
  end if;
 end if;
 if new.assigned_to is distinct from old.assigned_to then
  if auth.uid() is not null and actor_role<>'admin' then raise exception 'Penugasan hanya dapat dilakukan admin.'; end if;
  if old.status<>'diverifikasi' or new.status<>old.status then raise exception 'Penugasan hanya tersedia untuk laporan Diverifikasi dan tidak mengubah status.'; end if;
  if new.assigned_to is not null and not exists(select 1 from public.profiles p where p.id=new.assigned_to and p.peran='petugas'
    and public.is_within_scope(new.wilayah_id,p.wilayah_id) and (auth.uid() is null or public.in_my_scope(p.wilayah_id))) then
   raise exception 'Pilih petugas dalam cakupan yang dapat menangani wilayah laporan.';
  end if;
 end if;
 if new.alasan_penolakan is distinct from old.alasan_penolakan and not(old.status='baru' and new.status='ditolak') then raise exception 'Alasan hanya dapat diisi saat penolakan.'; end if;
 if new.status is distinct from old.status then
  if not((old.status='baru' and new.status in ('diverifikasi','ditolak')) or (old.status='diverifikasi' and new.status='diproses')
   or (old.status='diproses' and new.status='selesai')) then raise exception 'Perubahan status laporan tidak diizinkan.'; end if;
  if old.status='baru' then
   if auth.uid() is not null and actor_role not in ('admin','verifikator') then raise exception 'Hanya pemeriksa yang berwenang dapat memverifikasi atau menolak laporan.'; end if;
   if new.status='ditolak' and nullif(btrim(new.alasan_penolakan),'') is null then raise exception 'Alasan penolakan wajib diisi.'; end if;
   new.verified_by:=auth.uid();if new.status='diverifikasi' then new.verified_at:=now();end if;
  else
   if new.assigned_to is null then raise exception 'Laporan belum ditugaskan kepada petugas.'; end if;
   if auth.uid() is not null and (actor_role<>'petugas' or new.assigned_to<>auth.uid()) then raise exception 'Hanya petugas yang ditugaskan dapat menangani laporan.'; end if;
   if new.status='selesai' then
    if not exists(select 1 from public.report_photos where report_id=new.id and tipe='sesudah') then raise exception 'Unggah foto bukti sebelum menyelesaikan laporan.'; end if;
    new.resolved_at:=now();
   end if;
  end if;
 end if;
 new.updated_at:=now();return new;
end; $$;

create or replace function public.protect_report_wilayah() returns trigger
language plpgsql security definer set search_path='' as $$
declare candidates uuid[]; proof public.report_routing_logs%rowtype; scope uuid;
begin
 if tg_op='INSERT' then
  if new.routing_version<>0 or new.original_wilayah_id is not null or new.wilayah_sumber is not null then raise exception 'Kolom routing diatur server.'; end if;
  select array_agg(f.id) into candidates from public.find_wilayah(extensions.st_y(new.lokasi::extensions.geometry),extensions.st_x(new.lokasi::extensions.geometry)) f;
  if new.wilayah_id is null then
   if cardinality(candidates)=1 then new.wilayah_id:=candidates[1];else raise exception 'Pilih kelurahan laporan secara manual.';end if;
  end if;
  if not exists(select 1 from public.wilayah w join public.wilayah_levels l on l.level=w.level where w.id=new.wilayah_id and l.report_target) then raise exception 'Pilih kelurahan yang valid.';end if;
  new.original_wilayah_id:=new.wilayah_id;
  new.wilayah_sumber:=case when new.wilayah_id=any(candidates) then 'otomatis' else 'manual' end;
  return new;
 end if;
 if new.wilayah_id is not distinct from old.wilayah_id and new.routing_version=old.routing_version
   and new.original_wilayah_id is not distinct from old.original_wilayah_id and new.wilayah_sumber is not distinct from old.wilayah_sumber then return new;end if;
 if new.wilayah_id is not distinct from old.wilayah_id then raise exception 'Kolom routing diatur server.';end if;
 if (to_jsonb(new)-array['wilayah_id','routing_version','original_wilayah_id','wilayah_sumber','updated_at'])
   is distinct from (to_jsonb(old)-array['wilayah_id','routing_version','original_wilayah_id','wilayah_sumber','updated_at']) then raise exception 'Perpindahan wilayah tidak boleh sekaligus mengubah laporan/status.';end if;
 if old.wilayah_id is null then
  if auth.uid() is not null and not exists(select 1 from public.profiles p join public.wilayah w on w.id=p.wilayah_id
    where p.id=auth.uid() and p.peran='admin' and w.level='kota' and public.is_within_scope(new.wilayah_id,p.wilayah_id)) then raise exception 'Hanya admin tingkat kota dalam cakupannya dapat mengisi wilayah.';end if;
  if not exists(select 1 from public.wilayah w where w.id=new.wilayah_id and w.level='kelurahan') or new.routing_version<>old.routing_version then raise exception 'Wilayah laporan lama tidak valid.';end if;
  new.original_wilayah_id:=new.wilayah_id;new.wilayah_sumber:='migrasi';return new;
 end if;
 if old.status<>'baru' or old.assigned_to is not null or new.routing_version<>old.routing_version+1 then raise exception 'Perpindahan hanya tersedia untuk laporan Baru.';end if;
 select * into proof from public.report_routing_logs where report_id=old.id and routing_version=new.routing_version
   and actor_id=auth.uid() and from_wilayah_id=old.wilayah_id and to_wilayah_id=new.wilayah_id;
 if not found then raise exception 'Perpindahan wajib melalui fungsi routing yang tercatat.';end if;
 if proof.aksi='teruskan' then
  if public.current_role()<>'verifikator' or not public.in_my_scope(old.wilayah_id) or new.wilayah_id is distinct from
    (select parent_id from public.wilayah where id=public.my_scope() and level='kelurahan') then raise exception 'Tujuan penerusan tidak sah.';end if;
 else
  if public.current_role()<>'admin' or not public.in_my_scope(old.wilayah_id) or not public.in_my_scope(new.wilayah_id) then raise exception 'Tujuan pemindahan di luar cakupan admin.';end if;
 end if;
 new.original_wilayah_id:=coalesce(old.original_wilayah_id,old.wilayah_id);
 new.wilayah_sumber:=case when proof.aksi='teruskan' then 'diteruskan' else 'koreksi_admin' end;
 return new;
end; $$;
-- Previous NULL-fill RPC now uses owner rights but explicitly checks caller/destination.
create or replace function public.set_report_wilayah(p_report_id uuid,p_wilayah_id uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or public.current_role()<>'admin' then raise exception 'Akses wilayah ditolak.';end if;
 if not exists(select 1 from public.profiles p join public.wilayah w on w.id=p.wilayah_id where p.id=auth.uid() and w.level='kota' and public.in_my_scope(p_wilayah_id)) then raise exception 'Hanya admin tingkat kota dalam cakupannya dapat mengisi wilayah.';end if;
 perform 1 from public.reports where id=p_report_id for update;
 if not found then raise exception 'Laporan tidak tersedia.';end if;
 if not exists(select 1 from public.reports r join public.wilayah w on w.id=public.my_scope()
   where r.id=p_report_id and r.wilayah_id is null and extensions.st_covers(w.geometri,r.lokasi::extensions.geometry)) then
  raise exception 'Wilayah laporan lama belum dapat dipastikan berada dalam kota Anda. Hubungi operator.';end if;
 update public.reports set wilayah_id=p_wilayah_id where id=p_report_id and wilayah_id is null;
 if not found then raise exception 'Wilayah sudah diisi. Muat ulang laporan.';end if;
end; $$;
create or replace function public.log_report_wilayah() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if old.wilayah_id is null and new.wilayah_id is not null then
  insert into public.report_wilayah_logs(report_id,wilayah_id,actor_id) values(new.id,new.wilayah_id,auth.uid());
 end if;return null;
end; $$;

create function public.route_report(p_report_id uuid,p_action text,p_target uuid,p_reason text,p_request_id uuid,p_expected_version integer)
returns void language plpgsql security definer set search_path='' as $$
declare r public.reports%rowtype; dest uuid; srcname text; dstname text; previous public.report_routing_logs%rowtype; source_scope uuid;
begin
 if auth.uid() is null or public.current_role() not in ('admin','verifikator') or p_request_id is null then raise exception 'Akses routing ditolak.';end if;
 if nullif(btrim(p_reason),'') is null or length(p_reason)>1000 then raise exception 'Alasan wajib diisi (maksimal 1000 karakter).';end if;
 select * into r from public.reports where id=p_report_id for update;
 if not found then raise exception 'Laporan tidak tersedia.';end if;
 -- A retry can succeed after the actor has lost visibility of the forwarded row.
 select * into previous from public.report_routing_logs where actor_id=auth.uid() and request_id=p_request_id;
 if found then
  if previous.report_id<>p_report_id or previous.aksi<>p_action or previous.alasan<>btrim(p_reason)
    or previous.routing_version<>p_expected_version+1
    or (p_action='pindah' and previous.to_wilayah_id is distinct from p_target)
    or (p_action='teruskan' and p_target is not null and p_target<>previous.to_wilayah_id) then raise exception 'ID tindakan sudah dipakai untuk permintaan berbeda.';end if;
  return;
 end if;
 if r.status<>'baru' or r.routing_version<>p_expected_version or not public.in_my_scope(r.wilayah_id) then raise exception 'Laporan berubah atau berada di luar cakupan. Muat ulang.';end if;
 if p_action='teruskan' then
  if public.current_role()<>'verifikator' then raise exception 'Penerusan hanya untuk verifikator kelurahan.';end if;
  source_scope:=public.my_scope();
  select parent_id into dest from public.wilayah where id=source_scope and level='kelurahan';
  if dest is null or (p_target is not null and p_target<>dest) then raise exception 'Tujuan penerusan tidak sah.';end if;
  if (select count(*) from public.report_routing_logs where report_id=r.id and aksi='teruskan')>=3
    or exists(select 1 from public.report_routing_logs where report_id=r.id and verifier_wilayah_id=source_scope and aksi='teruskan') then raise exception 'Batas penerusan tercapai. Perlu keputusan admin.';end if;
 elsif p_action='pindah' then
  if public.current_role()<>'admin' or not public.in_my_scope(p_target) then raise exception 'Tujuan pemindahan di luar cakupan admin.';end if;
  if not exists(select 1 from public.wilayah where id=r.wilayah_id and level='kecamatan')
    or not exists(select 1 from public.wilayah where id=p_target and level='kelurahan') then raise exception 'Pilih kelurahan untuk laporan yang diteruskan ke kecamatan.';end if;
  if (select count(*) from public.report_routing_logs where report_id=r.id and aksi='pindah')>=3
    or exists(select 1 from public.report_routing_logs l where l.report_id=r.id and l.aksi='teruskan' and public.is_within_scope(p_target,l.verifier_wilayah_id)) then raise exception 'Tujuan sudah pernah meneruskan laporan atau batas pemindahan tercapai. Verifikasi sendiri setelah pemeriksaan.';end if;
  dest:=p_target;
 else raise exception 'Aksi routing tidak valid.';end if;
 select nama into srcname from public.wilayah where id=r.wilayah_id;
 select nama into dstname from public.wilayah where id=dest;
 insert into public.report_routing_logs(report_id,aksi,from_wilayah_id,to_wilayah_id,verifier_wilayah_id,actor_id,alasan,request_id,routing_version,from_nama,to_nama)
 values(r.id,p_action,r.wilayah_id,dest,source_scope,auth.uid(),btrim(p_reason),p_request_id,r.routing_version+1,srcname,dstname);
 update public.reports set wilayah_id=dest,routing_version=r.routing_version+1 where id=r.id;
end; $$;
create function public.review_report(p_report_id uuid,p_reject boolean,p_reason text default null) returns void
language plpgsql security definer set search_path='' as $$
declare r public.reports%rowtype;
begin
 if auth.uid() is null then raise exception 'Sesi berakhir.';end if;
 select * into r from public.reports where id=p_report_id for update;
 if not found or not public.scoped_operator(r.wilayah_id) or r.status<>'baru' then raise exception 'Laporan berubah atau berada di luar cakupan.';end if;
 if p_reject and nullif(btrim(p_reason),'') is null then raise exception 'Alasan penolakan wajib diisi.';end if;
 update public.reports set status=case when p_reject then 'ditolak'::public.report_status else 'diverifikasi'::public.report_status end,
   alasan_penolakan=case when p_reject then btrim(p_reason) else null end where id=r.id;
end; $$;

create function public.eligible_officers(p_report_id uuid) returns table(id uuid,nama text,peran public.user_role,wilayah_id uuid)
language sql stable security definer set search_path='' as $$
 select p.id,p.nama,p.peran,p.wilayah_id from public.profiles p join public.reports r on r.id=p_report_id
 where auth.uid() is not null and public.current_role()='admin' and public.in_my_scope(r.wilayah_id)
   and p.peran='petugas' and public.in_my_scope(p.wilayah_id) and public.is_within_scope(r.wilayah_id,p.wilayah_id)
 order by p.nama,p.id;
$$;
create function public.scoped_users() returns table(id uuid,nama text,peran public.user_role,wilayah_id uuid,wilayah jsonb)
language sql stable security definer set search_path='' as $$
 select p.id,p.nama,p.peran,p.wilayah_id,jsonb_build_object('nama',w.nama,'level',w.level)
 from public.profiles p left join public.wilayah w on w.id=p.wilayah_id
 where auth.uid() is not null and public.current_role()='admin' and public.my_scope() is not null
 and (p.id=auth.uid() or public.in_my_scope(p.wilayah_id) or (p.wilayah_id is null and
   (p.peran='warga' or (p.peran='petugas' and exists(select 1 from public.wilayah where id=public.my_scope() and level='kota')))));
$$;
create function public.my_scoped_tasks() returns setof public.reports language sql stable security invoker set search_path='' as $$
 select r.* from public.reports r where public.current_role()='petugas' and r.assigned_to=auth.uid() and public.in_my_scope(r.wilayah_id)
   and r.status in ('diverifikasi','diproses','selesai') order by r.created_at,r.id;
$$;

-- Routing recipients are resolved server-side, including profiles without FCM tokens.
create function public.report_push_recipients(p_report_id uuid,p_assignment boolean default false)
returns table(id uuid,peran public.user_role,fcm_token text) language plpgsql stable security definer set search_path='' as $$
declare r public.reports%rowtype; district uuid;
begin
 select * into r from public.reports where reports.id=p_report_id;
 if not found then return;end if;
 if p_assignment then
  return query select p.id,p.peran,p.fcm_token from public.profiles p where p.id=r.assigned_to and p.peran='petugas'
    and r.status='diverifikasi' and public.is_within_scope(r.wilayah_id,p.wilayah_id);return;
 end if;
 if r.status<>'baru' then return;end if;
 if exists(select 1 from public.profiles p where p.peran='verifikator' and public.is_within_scope(r.wilayah_id,p.wilayah_id)) then
  return query select p.id,p.peran,p.fcm_token from public.profiles p where p.peran='verifikator' and public.is_within_scope(r.wilayah_id,p.wilayah_id);return;
 end if;
 select c.ancestor_id into district from public.wilayah_closure c join public.wilayah w on w.id=c.ancestor_id
  where c.descendant_id=r.wilayah_id and w.level='kecamatan' limit 1;
 return query select p.id,p.peran,p.fcm_token from public.profiles p where p.peran='admin' and p.wilayah_id=district;
end; $$;
revoke all on function public.report_push_recipients(uuid,boolean) from public,anon,authenticated;
grant execute on function public.report_push_recipients(uuid,boolean) to service_role;
grant select on public.report_routing_logs to service_role;

revoke all on function public.manage_scoped_user(uuid,public.user_role,uuid,public.user_role,uuid),
 public.route_report(uuid,text,uuid,text,uuid,integer),public.review_report(uuid,boolean,text),public.eligible_officers(uuid),public.my_scoped_tasks(),public.scoped_users() from public,anon;
grant execute on function public.manage_scoped_user(uuid,public.user_role,uuid,public.user_role,uuid),
 public.route_report(uuid,text,uuid,text,uuid,integer),public.review_report(uuid,boolean,text),public.eligible_officers(uuid),public.my_scoped_tasks(),public.scoped_users() to authenticated;

-- No row data in the invalidation signal; re-read all operational lists through RLS.
create or replace function public.bump_realtime_revision() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_table_name='reports' then
  if tg_op='UPDATE' then
   if new.status is not distinct from old.status and new.assigned_to is not distinct from old.assigned_to
      and new.wilayah_id is not distinct from old.wilayah_id then return null;end if;
  end if;
 end if;
 update public.realtime_revision set revision=revision+1 where id=true;return null;
end; $$;
drop trigger bump_realtime_revision on public.reports;
create trigger bump_realtime_revision after insert or update of status,assigned_to,wilayah_id on public.reports for each row execute function public.bump_realtime_revision();
create trigger profile_scope_revision after update of peran,wilayah_id on public.profiles for each row execute function public.bump_realtime_revision();
alter publication supabase_realtime add table public.report_routing_logs;

create function public.dispatch_routing_push() returns trigger language plpgsql security definer set search_path='' as $$
declare endpoint text; secret text; entry public.report_routing_logs%rowtype;
begin
 select * into entry from public.report_routing_logs where report_id=new.id and routing_version=new.routing_version;
 if not found then return null;end if;
 select decrypted_secret into endpoint from vault.decrypted_secrets where name='ecospot_push_url';
 select decrypted_secret into secret from vault.decrypted_secrets where name='ecospot_push_webhook_secret';
 if endpoint is null or secret is null or secret='' then return null;end if;
 if endpoint !~ '^https://[a-z0-9-]+[.]supabase[.]co/functions/v1/send-push$' then return null;end if;
 perform net.http_post(url:=endpoint,headers:=jsonb_build_object('Content-Type','application/json','x-ecospot-webhook-secret',secret),
  body:=jsonb_build_object('type','INSERT','table','report_routing_logs','schema','public','record',jsonb_build_object(
    'id',entry.id,'report_id',new.id,'routing_version',new.routing_version)),timeout_milliseconds:=30000);
 return null;
exception when others then raise warning 'Notifikasi routing belum dijadwalkan.';return null;
end; $$;
revoke all on function public.dispatch_routing_push() from public,anon,authenticated;
-- Dispatch routing after reports UPDATE, so the committed destination/version is current.
create trigger push_report_routed after update of wilayah_id on public.reports for each row
when(old.wilayah_id is not null and new.wilayah_id is distinct from old.wilayah_id)
execute function public.dispatch_routing_push();

-- An uncertain original submit remains idempotent after an administrator reroutes it.
do $$ declare definition text;
begin
 select pg_get_functiondef('public.create_report_with_photos(uuid,double precision,double precision,public.waste_type,public.waste_volume,text,jsonb,uuid)'::regprocedure) into definition;
 if position('saved.wilayah_id is distinct from p_wilayah_id' in definition)=0 then raise exception 'Definisi transaksi laporan tidak sesuai; periksa migrasi wilayah sebelumnya.';end if;
 execute replace(definition,'saved.wilayah_id is distinct from p_wilayah_id','coalesce(saved.original_wilayah_id,saved.wilayah_id) is distinct from p_wilayah_id');
end; $$;

notify pgrst,'reload schema';
commit;
