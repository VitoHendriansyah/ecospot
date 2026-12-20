begin;

-- Public projections never serialize account identities or storage paths.
create function public.guest_map_reports(
  p_offset integer default 0, p_lat double precision default null,
  p_lng double precision default null, p_radius integer default null
) returns jsonb language sql stable security definer set search_path='' as $$
  select coalesce(jsonb_agg(to_jsonb(q) order by q.id),'[]'::jsonb)
  from (
    select r.id, r.lokasi, r.alamat, r.jenis_sampah, r.volume,
      r.deskripsi, r.status, r.support_count
    from public.reports r
    where r.status <> 'ditolak'
      and (p_radius is null or (
        p_radius in (1000,3000,5000) and p_lat between -90 and 90
        and p_lng between -180 and 180 and extensions.st_dwithin(r.lokasi,
          extensions.st_setsrid(extensions.st_makepoint(p_lng,p_lat),4326)::extensions.geography,p_radius)
      ))
    order by r.id offset greatest(p_offset,0) limit 200
  ) q;
$$;

create function public.guest_report_detail(p_report_id uuid)
returns jsonb language sql stable security definer set search_path='' as $$
  select jsonb_build_object(
    'report',jsonb_build_object(
      'id',r.id,'lokasi',r.lokasi,'alamat',r.alamat,'jenis_sampah',r.jenis_sampah,
      'volume',r.volume,'deskripsi',r.deskripsi,'status',r.status,
      'support_count',r.support_count,'created_at',r.created_at,'wilayah_id',r.wilayah_id,
      'wilayah',case when w.id is null then null else jsonb_build_object(
        'nama',w.nama,'level',w.level,'parent',jsonb_build_object('nama',parent.nama)) end),
    'photos',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'tipe',p.tipe) order by p.created_at,p.id)
      from public.report_photos p where p.report_id=r.id),'[]'::jsonb),
    'logs',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'report_id',s.report_id,'status',s.status,'created_at',s.created_at)
      order by s.created_at,s.id) from public.status_logs s where s.report_id=r.id),'[]'::jsonb),
    'routing',coalesce((select jsonb_agg(jsonb_build_object('id',l.id,'aksi',l.aksi,'from_nama',l.from_nama,
      'to_nama',l.to_nama,'alasan','','created_at',l.created_at) order by l.created_at,l.id)
      from public.report_routing_logs l where l.report_id=r.id),'[]'::jsonb),
    'comments',coalesce((select jsonb_agg(jsonb_build_object('isi',c.isi,'created_at',c.created_at) order by c.created_at,c.id)
      from public.comments c where c.report_id=r.id),'[]'::jsonb)
  )
  from public.reports r left join public.wilayah w on w.id=r.wilayah_id
  left join public.wilayah parent on parent.id=w.parent_id
  where r.id=p_report_id and r.status <> 'ditolak';
$$;

-- Only the photo proxy can resolve a photo ID to its existing storage URL.
create function public.guest_photo_source(p_photo_id uuid)
returns text language sql stable security definer set search_path='' as $$
  select p.url from public.report_photos p join public.reports r on r.id=p.report_id
  where p.id=p_photo_id and r.status <> 'ditolak';
$$;
revoke all on function public.guest_photo_source(uuid) from public,anon,authenticated;
grant execute on function public.guest_photo_source(uuid) to service_role;

revoke all on function public.guest_map_reports(integer,double precision,double precision,integer),
  public.guest_report_detail(uuid) from public;
grant execute on function public.guest_map_reports(integer,double precision,double precision,integer),
  public.guest_report_detail(uuid) to anon,authenticated;

-- Existing account-prefixed storage URLs must not be enumerable by Guest.
drop policy ecospot_photos_read on storage.objects;
create policy ecospot_photos_read on storage.objects for select to authenticated
  using (bucket_id='report-photos');

create function public.guest_region_recap(
  p_wilayah_id uuid default null,
  p_level text default null,
  p_period text default 'all',
  p_year integer default null
) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare
  account_scope public.wilayah%rowtype;
  selected_region public.wilayah%rowtype;
  group_level text;
  available_years integer[];
  selected_year integer;
  period_start timestamptz;
  period_end timestamptz;
  snapshot_at timestamptz:=now();
  result jsonb;
begin
  select * into account_scope from public.wilayah where kode_kemendagri='21.72' and level='kota';
  if not found then raise exception 'Wilayah publik belum tersedia.'; end if;
  select * into selected_region from public.wilayah where id=coalesce(p_wilayah_id,account_scope.id);
  if not found or not exists(select 1 from public.wilayah_closure c
    where c.ancestor_id=account_scope.id and c.descendant_id=selected_region.id) then
    raise exception 'Wilayah rekap tidak tersedia.';
  end if;
  group_level:=coalesce(p_level,selected_region.level);
  if selected_region.level not in ('kota','kecamatan','kelurahan')
    or group_level not in ('kota','kecamatan','kelurahan')
    or array_position(array['kota','kecamatan','kelurahan'],group_level)
      <array_position(array['kota','kecamatan','kelurahan'],selected_region.level) then
    raise exception 'Tingkat rekap tidak tersedia dalam wilayah terpilih.';
  end if;
  if p_period is null or p_period not in ('today','7d','30d','year','all') then
    raise exception 'Periode rekap tidak valid.';
  end if;
  if p_year is not null and p_year not between 1 and 9998 then
    raise exception 'Tahun rekap tidak valid.';
  end if;

  -- Public aggregates are restricted to the configured city and its descendants.
  select coalesce(array_agg(y order by y desc),array[]::integer[]) into available_years
  from (
    select distinct extract(year from r.created_at at time zone 'Asia/Jakarta')::integer as y
    from public.reports r where exists(
      select 1 from public.wilayah_closure c where c.ancestor_id=selected_region.id and c.descendant_id=r.wilayah_id
    )
  ) years;
  -- A previously selected year can disappear after a move/deletion or scope
  -- refresh. Canonicalize to an existing year rather than fail an empty view.
  selected_year:=case when p_year=any(available_years) then p_year else available_years[1] end;
  if p_period='year' and selected_year is null then
    period_start:=null; period_end:=null;
  else
    select b.start_at,b.end_at into period_start,period_end
    from public.report_period_bounds(p_period,selected_year,snapshot_at) b;
  end if;

  with scoped_reports as materialized (
    select r.id,r.wilayah_id,r.status,r.created_at,
      extract(year from r.created_at at time zone 'Asia/Jakarta')::integer as report_year,
      extract(month from r.created_at at time zone 'Asia/Jakarta')::integer as report_month
    from public.reports r where exists(
      select 1 from public.wilayah_closure c where c.ancestor_id=selected_region.id and c.descendant_id=r.wilayah_id
    )
  ), cohort as materialized (
    select * from scoped_reports r
    where (p_period<>'year' or selected_year is not null)
      and (period_start is null or r.created_at>=period_start)
      and (period_end is null or r.created_at<period_end)
  ), targets as (
    select w.id,w.nama,w.level from public.wilayah w
    join public.wilayah_closure c on c.descendant_id=w.id and c.ancestor_id=selected_region.id
    where w.level=group_level
  ), grouped_reports as materialized (
    select r.*,(
      select t.id from targets t join public.wilayah_closure c
        on c.ancestor_id=t.id and c.descendant_id=r.wilayah_id limit 1
    ) as bucket_id from cohort r
  ), buckets as (
    select t.id,t.nama,t.level from targets t
    union all
    select null::uuid,
      case group_level when 'kelurahan' then 'Belum ditentukan kelurahan'
        when 'kecamatan' then 'Belum ditentukan kecamatan' else 'Wilayah belum ditentukan' end,
      group_level
    where exists(select 1 from grouped_reports where bucket_id is null)
  ), regional_rows as (
    select b.id,b.nama,b.level,count(r.id) as total,
      jsonb_build_object(
        'baru',count(r.id) filter(where r.status='baru'),
        'diverifikasi',count(r.id) filter(where r.status='diverifikasi'),
        'diproses',count(r.id) filter(where r.status='diproses'),
        'selesai',count(r.id) filter(where r.status='selesai'),
        'ditolak',count(r.id) filter(where r.status='ditolak')
      ) as counts
    from buckets b left join grouped_reports r on r.bucket_id is not distinct from b.id
    group by b.id,b.nama,b.level
  ), annual_rows as (
    select r.report_year as year,count(*) as total,
      jsonb_build_object(
        'baru',count(*) filter(where r.status='baru'),
        'diverifikasi',count(*) filter(where r.status='diverifikasi'),
        'diproses',count(*) filter(where r.status='diproses'),
        'selesai',count(*) filter(where r.status='selesai'),
        'ditolak',count(*) filter(where r.status='ditolak')
      ) as counts
    from scoped_reports r group by r.report_year
  ), monthly_rows as (
    select m as month,count(r.id) as total,
      jsonb_build_object(
        'baru',count(r.id) filter(where r.status='baru'),
        'diverifikasi',count(r.id) filter(where r.status='diverifikasi'),
        'diproses',count(r.id) filter(where r.status='diproses'),
        'selesai',count(r.id) filter(where r.status='selesai'),
        'ditolak',count(r.id) filter(where r.status='ditolak')
      ) as counts
    from generate_series(1,12) m left join scoped_reports r
      on r.report_year=selected_year and r.report_month=m
    where selected_year is not null group by m
  ), first_events as materialized (
    select s.report_id,
      min(s.created_at) filter(where s.status='baru') as created_time,
      min(s.created_at) filter(where s.status='diverifikasi') as verified_time,
      min(s.created_at) filter(where s.status='diproses') as processing_time,
      min(s.created_at) filter(where s.status='selesai') as completed_time
    from public.status_logs s join cohort r on r.id=s.report_id
    group by s.report_id
  ), duration_values as (
    select p.key,extract(epoch from (p.until_time-p.from_time))::double precision as seconds
    from first_events f cross join lateral (values
      ('created_completed',f.created_time,f.completed_time)
    ) p(key,from_time,until_time)
    where p.from_time is not null and p.until_time is not null and p.until_time>=p.from_time
  ), duration_rows as (
    select k.key,k.ordinal,count(v.seconds) as n,
      avg(v.seconds) as mean_seconds,
      null::double precision as median_seconds
    from (values ('created_completed',4)) k(key,ordinal)
    left join duration_values v on v.key=k.key group by k.key,k.ordinal
  )
  select jsonb_build_object(
    'scope',jsonb_build_object('id',account_scope.id,'nama',account_scope.nama,'level',account_scope.level,'parent_id',account_scope.parent_id),
    'selected',jsonb_build_object('id',selected_region.id,'nama',selected_region.nama,'level',selected_region.level,'parent_id',selected_region.parent_id),
    'regions',(select coalesce(jsonb_agg(jsonb_build_object('id',w.id,'nama',w.nama,'level',w.level,'parent_id',w.parent_id)
      order by array_position(array['kota','kecamatan','kelurahan'],w.level),w.nama,w.id),'[]'::jsonb)
      from public.wilayah w join public.wilayah_closure c on c.descendant_id=w.id and c.ancestor_id=account_scope.id
      where w.level in ('kota','kecamatan','kelurahan')),
    'group_level',group_level,'period',p_period,'period_start',period_start,'period_end',period_end,
    'as_of',snapshot_at,'years',to_jsonb(available_years),'selected_year',selected_year,
    'total',(select count(*) from cohort),
    'counts',(select jsonb_build_object(
      'baru',count(*) filter(where status='baru'),'diverifikasi',count(*) filter(where status='diverifikasi'),
      'diproses',count(*) filter(where status='diproses'),'selesai',count(*) filter(where status='selesai'),
      'ditolak',count(*) filter(where status='ditolak')) from cohort),
    'rows',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'nama',nama,'level',level,'total',total,'counts',counts)
      order by (id is null),nama,id),'[]'::jsonb) from regional_rows),
    'annual',(select coalesce(jsonb_agg(jsonb_build_object('year',year,'total',total,'counts',counts) order by year),'[]'::jsonb) from annual_rows),
    'monthly',(select coalesce(jsonb_agg(jsonb_build_object('month',month,'total',total,'counts',counts) order by month),'[]'::jsonb) from monthly_rows),
    'durations',(select jsonb_agg(jsonb_build_object('key',key,'n',n,'mean_seconds',mean_seconds,'median_seconds',median_seconds) order by ordinal) from duration_rows),
    'forwarded_count',0,'waiting_verification_count',0,'unassigned_count',0
  ) into result;
  return result;
end; $$;
revoke all on function public.guest_region_recap(uuid,text,text,integer) from public,anon;
grant execute on function public.guest_region_recap(uuid,text,text,integer) to anon,authenticated;


notify pgrst,'reload schema';
commit;
