begin;
-- Read-only export uses the same authorization, year normalization and WIB
-- period helper as the dashboard. Expected bounds detect a stale selection;
-- they never grant the caller custom date/territory access.
create function public.admin_region_reports(
 p_wilayah_id uuid, p_level text, p_period text, p_year integer,
 p_expected_start timestamptz default null, p_expected_end timestamptz default null
) returns table(id uuid,tanggal timestamptz,jenis text,volume text,status text,
 lat double precision,lng double precision,pelapor text,petugas text)
language plpgsql stable security invoker set search_path='' as $$
declare context jsonb; selected_id uuid; start_at timestamptz; end_at timestamptz;
begin
 context:=public.admin_region_recap(p_wilayah_id,p_level,p_period,p_year);
 selected_id:=(context->'selected'->>'id')::uuid;
 start_at:=(context->>'period_start')::timestamptz;
 end_at:=(context->>'period_end')::timestamptz;
 if (p_period='year' and (context->>'selected_year')::integer is distinct from p_year)
   or start_at is distinct from p_expected_start or end_at is distinct from p_expected_end then
  raise exception 'Periode rekap berubah. Muat ulang rekap sebelum mengekspor.';
 end if;
 return query select r.id,r.created_at,r.jenis_sampah::text,r.volume::text,r.status::text,
 extensions.st_y(r.lokasi::extensions.geometry),extensions.st_x(r.lokasi::extensions.geometry),
 coalesce(p.nama,''),coalesce(o.nama,'')
 from public.reports r left join public.profiles p on p.id=r.reporter_id
 left join public.profiles o on o.id=r.assigned_to
 where exists(select 1 from public.wilayah_closure c where c.ancestor_id=selected_id and c.descendant_id=r.wilayah_id)
 and (p_period<>'year' or (context->>'selected_year') is not null)
 and (start_at is null or r.created_at>=start_at) and (end_at is null or r.created_at<end_at)
 order by r.created_at,r.id;
end; $$;
revoke all on function public.admin_region_reports(uuid,text,text,integer,timestamptz,timestamptz) from public,anon;
grant execute on function public.admin_region_reports(uuid,text,text,integer,timestamptz,timestamptz) to authenticated;
notify pgrst,'reload schema';
commit;
