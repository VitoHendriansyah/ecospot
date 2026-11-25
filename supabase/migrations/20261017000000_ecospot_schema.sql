begin;

create schema if not exists extensions;
create extension if not exists postgis with schema extensions;
set local search_path = public, extensions;

create type public.user_role as enum ('warga', 'petugas', 'admin');
create type public.report_status as enum ('baru', 'diverifikasi', 'diproses', 'selesai', 'ditolak');
create type public.waste_type as enum ('rumah_tangga', 'plastik', 'konstruksi', 'organik', 'elektronik', 'lainnya');
create type public.waste_volume as enum ('kecil', 'sedang', 'besar');
create type public.photo_type as enum ('sebelum', 'sesudah');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  nama text not null,
  peran public.user_role not null default 'warga',
  fcm_token text,
  created_at timestamptz not null default now()
);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id),
  lokasi geography(point, 4326) not null,
  alamat text,
  jenis_sampah public.waste_type not null,
  volume public.waste_volume not null,
  deskripsi text,
  status public.report_status not null default 'baru',
  alasan_penolakan text,
  verified_by uuid references public.profiles(id),
  assigned_to uuid references public.profiles(id),
  support_count int not null default 0,
  created_at timestamptz not null default now(),
  verified_at timestamptz,
  resolved_at timestamptz,
  updated_at timestamptz not null default now()
);
create index reports_lokasi_idx on public.reports using gist (lokasi);
create index reports_status_idx on public.reports (status);

create table public.report_photos (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports(id) on delete cascade,
  url text not null,
  tipe public.photo_type not null default 'sebelum',
  created_at timestamptz not null default now()
);
create table public.report_supports (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports(id) on delete cascade,
  user_id uuid not null references public.profiles(id),
  unique (report_id, user_id)
);
create table public.comments (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports(id) on delete cascade,
  user_id uuid not null references public.profiles(id),
  isi text not null check (char_length(isi) between 1 and 500),
  created_at timestamptz not null default now()
);
create table public.status_logs (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports(id) on delete cascade,
  status public.report_status not null,
  diubah_oleh uuid references public.profiles(id),
  catatan text,
  created_at timestamptz not null default now()
);

-- Explicit schema references and an empty search_path prevent object shadowing.
create function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, nama, peran)
  values (new.id, coalesce(nullif(btrim(new.raw_user_meta_data ->> 'nama'), ''), 'Pengguna'), 'warga');
  return new;
end;
$$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create function public.current_role()
returns public.user_role language sql stable security definer set search_path = '' as $$
  select peran from public.profiles where id = (select auth.uid());
$$;

-- RLS cannot hide a single column. Clients select public profile columns;
-- this owner-only RPC is the only client read path for fcm_token.
create function public.get_my_fcm_token()
returns text language sql stable security definer set search_path = '' as $$
  select fcm_token from public.profiles where id = (select auth.uid());
$$;

create function public.protect_profile_fields()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- SQL Editor/service role can bootstrap the first admin. Client users cannot.
  if auth.uid() is null then return new; end if;
  if new.id is distinct from old.id or new.created_at is distinct from old.created_at then
    raise exception 'Identitas profil tidak dapat diubah.';
  end if;
  if new.peran is distinct from old.peran then
    if public.current_role() is distinct from 'admin'::public.user_role then
      raise exception 'Hanya admin yang dapat mengubah peran.';
    end if;
    if old.id = auth.uid() then
      raise exception 'Admin tidak dapat menurunkan perannya sendiri.';
    end if;
  end if;
  if old.id <> auth.uid() and
     (new.nama is distinct from old.nama or new.fcm_token is distinct from old.fcm_token) then
    raise exception 'Anda hanya dapat mengubah nama dan token milik sendiri.';
  end if;
  return new;
end;
$$;
create trigger protect_profile_fields before update on public.profiles
  for each row execute function public.protect_profile_fields();

create function public.enforce_status_transition()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  actor_role public.user_role := public.current_role();
begin
  if tg_op = 'INSERT' then
    if new.status <> 'baru' or new.support_count <> 0
       or new.verified_by is not null or new.assigned_to is not null
       or new.verified_at is not null or new.resolved_at is not null
       or new.alasan_penolakan is not null then
      raise exception 'Laporan baru harus dimulai dengan status Baru.';
    end if;
    new.created_at := now();
    new.updated_at := now();
    return new;
  end if;

  -- The support trigger updates this counter atomically, including for warga.
  if pg_trigger_depth() > 1 and
     (to_jsonb(new) - 'support_count' - 'updated_at') =
     (to_jsonb(old) - 'support_count' - 'updated_at') then
    new.updated_at := now();
    return new;
  end if;

  if new.id is distinct from old.id or new.reporter_id is distinct from old.reporter_id
     or new.created_at is distinct from old.created_at
     or new.support_count is distinct from old.support_count
     or new.verified_at is distinct from old.verified_at
     or new.resolved_at is distinct from old.resolved_at
     or new.verified_by is distinct from old.verified_by then
    raise exception 'Kolom otomatis laporan tidak dapat diubah langsung.';
  end if;

  if auth.uid() is not null then
    if actor_role = 'petugas' then
      if old.assigned_to is distinct from auth.uid() or
         (to_jsonb(new) - 'status' - 'updated_at') is distinct from
         (to_jsonb(old) - 'status' - 'updated_at') then
        raise exception 'Petugas hanya dapat memperbarui status tugasnya sendiri.';
      end if;
    elsif actor_role is distinct from 'admin'::public.user_role then
      raise exception 'Anda tidak memiliki akses untuk mengubah laporan ini.';
    end if;
  end if;

  if new.assigned_to is distinct from old.assigned_to then
    if old.status <> 'diverifikasi' or new.status <> old.status then
      raise exception 'Penugasan hanya tersedia untuk laporan Diverifikasi dan tidak mengubah status.';
    end if;
    if new.assigned_to is not null and not exists (
      select 1 from public.profiles where id = new.assigned_to and peran = 'petugas'
    ) then
      raise exception 'Pilih pengguna dengan peran Petugas.';
    end if;
  end if;

  if new.status is distinct from old.status then
    if not ((old.status = 'baru' and new.status in ('diverifikasi', 'ditolak'))
         or (old.status = 'diverifikasi' and new.status = 'diproses')
         or (old.status = 'diproses' and new.status = 'selesai')) then
      raise exception 'Perubahan status laporan tidak diizinkan.';
    end if;
    if old.status = 'baru' then
      if auth.uid() is not null and actor_role is distinct from 'admin'::public.user_role then
        raise exception 'Hanya admin yang dapat memverifikasi atau menolak laporan.';
      end if;
      if new.status = 'ditolak' and nullif(btrim(new.alasan_penolakan), '') is null then
        raise exception 'Alasan penolakan wajib diisi.';
      end if;
      new.verified_by := auth.uid();
      if new.status = 'diverifikasi' then new.verified_at := now(); end if;
    elsif new.status in ('diproses', 'selesai') then
      if new.assigned_to is null then
        raise exception 'Laporan belum ditugaskan kepada petugas.';
      end if;
      if auth.uid() is not null and
         (actor_role is distinct from 'petugas'::public.user_role or new.assigned_to <> auth.uid()) then
        raise exception 'Hanya petugas yang ditugaskan dapat menangani laporan.';
      end if;
      if new.status = 'selesai' then
        if not exists (select 1 from public.report_photos where report_id = new.id and tipe = 'sesudah') then
          raise exception 'Unggah foto bukti sebelum menyelesaikan laporan.';
        end if;
        new.resolved_at := now();
      end if;
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;
create trigger enforce_status_transition before insert or update on public.reports
  for each row execute function public.enforce_status_transition();

create function public.log_status_change()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    insert into public.status_logs (report_id, status, diubah_oleh)
      values (new.id, new.status, coalesce(auth.uid(), new.reporter_id));
  elsif new.status is distinct from old.status then
    insert into public.status_logs (report_id, status, diubah_oleh, catatan)
      values (new.id, new.status, auth.uid(),
              case when new.status = 'ditolak' then new.alasan_penolakan end);
  end if;
  return new;
end;
$$;
create trigger log_status_change after insert or update of status on public.reports
  for each row execute function public.log_status_change();

create function public.update_support_count()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    update public.reports set support_count = support_count + 1 where id = new.report_id;
    return new;
  else
    update public.reports set support_count = support_count - 1 where id = old.report_id;
    return old;
  end if;
end;
$$;
create trigger update_support_count after insert or delete on public.report_supports
  for each row execute function public.update_support_count();

create function public.nearby_reports(lat double precision, lng double precision, radius_m double precision)
returns setof public.reports language plpgsql stable security invoker
set search_path = public, extensions as $$
begin
  if lat is null or lng is null or radius_m is null
     or not (lat between -90 and 90) or not (lng between -180 and 180)
     or not (radius_m > 0 and radius_m < 'Infinity'::double precision) then
    raise exception 'Lokasi atau radius pencarian tidak valid.';
  end if;
  return query
    select r.* from public.reports r
    where r.status not in ('ditolak', 'selesai')
      and st_dwithin(r.lokasi, st_setsrid(st_makepoint(lng, lat), 4326)::geography, radius_m)
    order by st_distance(r.lokasi, st_setsrid(st_makepoint(lng, lat), 4326)::geography);
end;
$$;

revoke all on function public.handle_new_user(), public.protect_profile_fields(),
  public.enforce_status_transition(), public.log_status_change(), public.update_support_count()
  from public, anon, authenticated;
revoke all on function public.current_role(), public.get_my_fcm_token(),
  public.nearby_reports(double precision, double precision, double precision) from public, anon;
grant execute on function public.current_role(), public.get_my_fcm_token(),
  public.nearby_reports(double precision, double precision, double precision) to authenticated;

commit;
