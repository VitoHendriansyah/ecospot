begin;

-- Calendar boundaries are computed once on the server in WIB. All consumers
-- use [start_at,end_at), never an inclusive 23:59:59 or a device UTC year.
create function public.report_period_bounds(
  p_period text, p_year integer default null, p_now timestamptz default now()
) returns table(start_at timestamptz,end_at timestamptz)
language plpgsql stable security invoker set search_path='' as $$
declare today_wib date; local_start timestamp; local_end timestamp;
begin
  if p_period is null or p_period not in ('today','7d','30d','year','all')
    or p_now is null or not isfinite(p_now) then
    raise exception 'Periode rekap tidak valid.';
  end if;
  if p_period='all' then
    return query select null::timestamptz,null::timestamptz; return;
  end if;
  today_wib:=(p_now at time zone 'Asia/Jakarta')::date;
  if p_period='year' then
    if p_year is null or p_year not between 1 and 9998 then
      raise exception 'Tahun rekap tidak valid.';
    end if;
    local_start:=make_date(p_year,1,1)::timestamp;
    local_end:=make_date(p_year+1,1,1)::timestamp;
  else
    local_start:=(today_wib-case p_period when '7d' then 6 when '30d' then 29 else 0 end)::timestamp;
    local_end:=(today_wib+1)::timestamp;
  end if;
  return query select local_start at time zone 'Asia/Jakarta',local_end at time zone 'Asia/Jakarta';
end; $$;
revoke all on function public.report_period_bounds(text,integer,timestamptz) from public,anon;
grant execute on function public.report_period_bounds(text,integer,timestamptz) to authenticated;

-- Supports territory/date cohorts and first-event aggregates without changing
-- any data, policy, status transition, webhook, or existing export contract.
create index reports_wilayah_created_idx on public.reports(wilayah_id,created_at desc);
create index status_logs_report_status_created_idx on public.status_logs(report_id,status,created_at);

create function public.admin_region_recap(
  p_wilayah_id uuid default null,
  p_level text default null,
  p_period text default 'all',
  p_year integer default null
) returns jsonb
language plpgsql stable security invoker set search_path='' as $$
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
  if auth.uid() is null or public.current_role() is distinct from 'admin'::public.user_role then
    raise exception 'Rekap wilayah hanya tersedia untuk admin dengan cakupan kota atau kecamatan.';
  end if;
  select * into account_scope from public.wilayah where id=public.my_scope();
  if not found or account_scope.level not in ('kota','kecamatan') then
    raise exception 'Rekap wilayah hanya tersedia untuk admin dengan cakupan kota atau kecamatan.';
  end if;
  select * into selected_region from public.wilayah where id=coalesce(p_wilayah_id,account_scope.id);
  if not found or not public.in_my_scope(selected_region.id) then
    raise exception 'Wilayah rekap berada di luar cakupan akun.';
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

  -- This read and every aggregate below retain the caller's table RLS. NULL
  -- legacy territories stay outside territorial totals, in a separate warning.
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
      ('created_verified',f.created_time,f.verified_time),
      ('verified_processing',f.verified_time,f.processing_time),
      ('processing_completed',f.processing_time,f.completed_time),
      ('created_completed',f.created_time,f.completed_time)
    ) p(key,from_time,until_time)
    where p.from_time is not null and p.until_time is not null and p.until_time>=p.from_time
  ), duration_rows as (
    select k.key,k.ordinal,count(v.seconds) as n,
      avg(v.seconds) as mean_seconds,
      percentile_cont(0.5) within group(order by v.seconds) as median_seconds
    from (values ('created_verified',1),('verified_processing',2),
      ('processing_completed',3),('created_completed',4)) k(key,ordinal)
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
    'forwarded_count',(select count(*) from cohort r where exists(select 1 from public.report_routing_logs l where l.report_id=r.id and l.aksi='teruskan')),
    'waiting_verification_count',(select count(*) from scoped_reports where status='baru' and created_at<snapshot_at-interval '48 hours'),
    'unassigned_count',(select count(*) from public.reports r where r.wilayah_id is null
      and selected_region.id=account_scope.id and account_scope.level='kota')
  ) into result;
  return result;
end; $$;
revoke all on function public.admin_region_recap(uuid,text,text,integer) from public,anon;
grant execute on function public.admin_region_recap(uuid,text,text,integer) to authenticated;

comment on function public.admin_region_recap(uuid,text,text,integer) is
  'Scoped admin recap: reports.created_at WIB cohorts, current status/current territory, earliest real status_logs for valid duration pairs; waiting >48h and unassigned warning ignore period. NULL territory excluded from regional totals.';
notify pgrst,'reload schema';
commit;
