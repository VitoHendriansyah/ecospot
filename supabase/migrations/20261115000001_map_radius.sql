begin;

-- Separate overload: existing three-argument duplicate checks remain unchanged.
-- No default argument, so PostgREST can distinguish both signatures explicitly.
create or replace function public.nearby_reports(
  lat double precision, lng double precision, radius_m double precision,
  include_completed boolean
)
returns setof public.reports language plpgsql stable security invoker
set search_path = '' as $$
begin
  if lat is null or lng is null or radius_m is null or include_completed is null
     or not (lat between -90 and 90) or not (lng between -180 and 180)
     or not (radius_m > 0 and radius_m < 'Infinity'::double precision) then
    raise exception 'Lokasi atau radius pencarian tidak valid.';
  end if;
  return query
    select r.* from public.reports r
    where r.status <> 'ditolak'
      and (include_completed or r.status <> 'selesai')
      and extensions.st_dwithin(r.lokasi,
        extensions.st_setsrid(extensions.st_makepoint(lng, lat),4326)::extensions.geography, radius_m)
    order by extensions.st_distance(r.lokasi,
      extensions.st_setsrid(extensions.st_makepoint(lng, lat),4326)::extensions.geography), r.id;
end;
$$;

revoke all on function public.nearby_reports(double precision,double precision,double precision,boolean) from public, anon;
grant execute on function public.nearby_reports(double precision,double precision,double precision,boolean) to authenticated;

commit;
