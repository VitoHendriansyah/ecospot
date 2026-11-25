begin;

-- Foundation only: existing roles/status/assignment workflows are unchanged.
create table public.wilayah_levels (
  level text primary key,
  parent_level text references public.wilayah_levels(level),
  report_target boolean not null default false
);
insert into public.wilayah_levels values
  ('kota',null,false),('kecamatan','kota',false),('kelurahan','kecamatan',true);
create table public.wilayah (
  id uuid primary key default gen_random_uuid(),
  nama text not null check (btrim(nama) <> ''),
  level text not null references public.wilayah_levels(level),
  parent_id uuid references public.wilayah(id),
  kode_kemendagri text not null unique,
  geometri extensions.geometry(MultiPolygon,4326) not null,
  check (parent_id is distinct from id),
  check (extensions.st_isvalid(geometri) and not extensions.st_isempty(geometri))
);
create index wilayah_geometri_idx on public.wilayah using gist(geometri);
create index wilayah_parent_idx on public.wilayah(parent_id);
create table public.wilayah_closure (
  ancestor_id uuid not null references public.wilayah(id) on delete cascade,
  descendant_id uuid not null references public.wilayah(id) on delete cascade,
  depth integer not null check (depth >= 0),
  primary key(ancestor_id,descendant_id),
  check ((ancestor_id = descendant_id) = (depth = 0))
);
create index wilayah_closure_desc_idx on public.wilayah_closure(descendant_id,ancestor_id);

-- Maintenance is serialized, including inserts, to prevent concurrent cycles.
create function public.check_wilayah_tree() returns trigger
language plpgsql set search_path = '' as $$
declare expected text; actual text;
begin
  perform pg_catalog.pg_advisory_xact_lock(2172,20261124);
  select parent_level into expected from public.wilayah_levels where level=new.level;
  if new.parent_id is null then
    if expected is not null then raise exception 'Induk wilayah wajib diisi.'; end if;
  else
    select level into actual from public.wilayah where id=new.parent_id;
    if actual is distinct from expected or expected is null then
      raise exception 'Level induk wilayah tidak sesuai.';
    end if;
    if new.parent_id=new.id or exists (
      with recursive ancestors as (
        select id,parent_id from public.wilayah where id=new.parent_id
        union select w.id,w.parent_id from public.wilayah w join ancestors a on w.id=a.parent_id
      ) select 1 from ancestors where id=new.id
    ) then raise exception 'Hierarki wilayah tidak boleh bersiklus.'; end if;
  end if;
  if tg_op='UPDATE' and new.level is distinct from old.level
      and exists(select 1 from public.wilayah where parent_id=old.id) then
    raise exception 'Level wilayah yang memiliki anak tidak dapat diubah.';
  end if;
  return new;
end; $$;
create trigger check_wilayah_tree before insert or update of parent_id,level on public.wilayah
for each row execute function public.check_wilayah_tree();
create function public.rebuild_wilayah_closure() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform pg_catalog.pg_advisory_xact_lock(2172,20261124);
  delete from public.wilayah_closure;
  insert into public.wilayah_closure
    with recursive tree as (
      select id as ancestor_id,id as descendant_id,0 as depth from public.wilayah
      union all
      select t.ancestor_id,w.id,t.depth+1 from tree t
      join public.wilayah w on w.parent_id=t.descendant_id
    ) select * from tree;
  return null;
end; $$;
create trigger rebuild_wilayah_closure after insert or update or delete on public.wilayah
for each statement execute function public.rebuild_wilayah_closure();

alter table public.profiles add column wilayah_id uuid references public.wilayah(id);
alter table public.reports add column wilayah_id uuid references public.wilayah(id);
create index profiles_wilayah_idx on public.profiles(wilayah_id,peran);
create index reports_wilayah_idx on public.reports(wilayah_id,status,created_at desc);
grant select(wilayah_id) on public.profiles to authenticated;

alter table public.wilayah_levels enable row level security;
alter table public.wilayah enable row level security;
alter table public.wilayah_closure enable row level security;
revoke all on public.wilayah_levels,public.wilayah,public.wilayah_closure from public,anon,authenticated;
grant select on public.wilayah_levels,public.wilayah,public.wilayah_closure to authenticated;
create policy wilayah_levels_read on public.wilayah_levels for select to authenticated using(true);
create policy wilayah_read on public.wilayah for select to authenticated using(true);
create policy wilayah_closure_read on public.wilayah_closure for select to authenticated using(true);

create function public.is_within_scope(target_id uuid,scope_id uuid) returns boolean
language sql stable security invoker set search_path = '' as $$
  select exists(select 1 from public.wilayah_closure
    where ancestor_id=scope_id and descendant_id=target_id);
$$;
create function public.find_wilayah(lat double precision,lng double precision)
returns table(id uuid,nama text,kode_kemendagri text,kecamatan_id uuid,kecamatan text)
language plpgsql stable security invoker set search_path = '' as $$
declare point extensions.geometry;
begin
  if lat is null or lng is null or not(lat between -90 and 90) or not(lng between -180 and 180) then
    raise exception 'Koordinat wilayah tidak valid.';
  end if;
  point := extensions.st_setsrid(extensions.st_makepoint(lng,lat),4326);
  return query select w.id,w.nama,w.kode_kemendagri,p.id,p.nama
    from public.wilayah w join public.wilayah p on p.id=w.parent_id
    join public.wilayah_levels l on l.level=w.level
    where l.report_target and w.geometri operator(extensions.&&) point
      and extensions.st_covers(w.geometri,point)
    order by w.kode_kemendagri;
end; $$;

-- Public report visibility is unchanged. Only filling a legacy NULL is added.
create table public.report_wilayah_logs (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports(id) on delete cascade,
  wilayah_id uuid not null references public.wilayah(id),
  actor_id uuid references public.profiles(id),
  created_at timestamptz not null default now()
);
alter table public.report_wilayah_logs enable row level security;
revoke all on public.report_wilayah_logs from public,anon,authenticated;
grant select on public.report_wilayah_logs to authenticated;
create policy report_wilayah_logs_read on public.report_wilayah_logs for select to authenticated
using(exists(select 1 from public.reports r where r.id=report_id and
  (r.reporter_id=auth.uid() or (public.current_role()='admin' and exists(
    select 1 from public.profiles p where p.id=auth.uid()
      and public.is_within_scope(r.wilayah_id,p.wilayah_id))))));

create function public.protect_report_wilayah() returns trigger
language plpgsql security definer set search_path = '' as $$
declare candidates uuid[]; scope uuid;
begin
  if tg_op='INSERT' and new.wilayah_id is null then
    select array_agg(f.id) into candidates from public.find_wilayah(
      extensions.st_y(new.lokasi::extensions.geometry),extensions.st_x(new.lokasi::extensions.geometry)) f;
    if cardinality(candidates)=1 then new.wilayah_id:=candidates[1];
    else raise exception 'Pilih kelurahan laporan secara manual.'; end if;
  end if;
  if tg_op='UPDATE' and new.wilayah_id is not distinct from old.wilayah_id then return new; end if;
  if not exists(select 1 from public.wilayah w join public.wilayah_levels l on l.level=w.level
    where w.id=new.wilayah_id and l.report_target) then
    raise exception 'Pilih kelurahan yang valid.';
  end if;
  if tg_op='UPDATE' then
    if old.wilayah_id is not null or (to_jsonb(new)-'wilayah_id'-'updated_at')
        is distinct from (to_jsonb(old)-'wilayah_id'-'updated_at') then
      raise exception 'Hanya wilayah laporan lama yang belum ditentukan dapat diisi.';
    end if;
    if auth.uid() is not null then
      select p.wilayah_id into scope from public.profiles p join public.wilayah w on w.id=p.wilayah_id
        where p.id=auth.uid() and p.peran='admin' and w.level='kota';
      if not public.is_within_scope(new.wilayah_id,scope) then
        raise exception 'Hanya admin tingkat kota dalam cakupannya dapat mengisi wilayah.';
      end if;
    end if;
  end if;
  return new;
end; $$;
create trigger protect_report_wilayah before insert or update on public.reports
for each row execute function public.protect_report_wilayah();
create function public.log_report_wilayah() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.wilayah_id is distinct from old.wilayah_id then
    insert into public.report_wilayah_logs(report_id,wilayah_id,actor_id)
      values(new.id,new.wilayah_id,auth.uid());
  end if;
  return null;
end; $$;
create trigger log_report_wilayah after update of wilayah_id on public.reports
for each row execute function public.log_report_wilayah();
create function public.set_report_wilayah(p_report_id uuid,p_wilayah_id uuid) returns void
language plpgsql security invoker set search_path = '' as $$
begin
  if auth.uid() is null or public.current_role()<>'admin' then raise exception 'Akses wilayah ditolak.'; end if;
  perform 1 from public.reports where id=p_report_id for update;
  if not found then raise exception 'Laporan tidak tersedia.'; end if;
  update public.reports set wilayah_id=p_wilayah_id where id=p_report_id and wilayah_id is null;
  if not found then raise exception 'Wilayah sudah diisi. Muat ulang laporan.'; end if;
end; $$;

revoke all on function public.check_wilayah_tree(),public.rebuild_wilayah_closure(),
  public.protect_report_wilayah(),public.log_report_wilayah() from public,anon,authenticated;
revoke all on function public.is_within_scope(uuid,uuid),public.find_wilayah(double precision,double precision),
  public.set_report_wilayah(uuid,uuid) from public,anon;
grant execute on function public.is_within_scope(uuid,uuid),public.find_wilayah(double precision,double precision),
  public.set_report_wilayah(uuid,uuid) to authenticated;

commit;
