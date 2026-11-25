-- OPTIONAL, run in SQL Editor as postgres AFTER data import. No inferred nearest region.
begin;
create temporary table wilayah_backfill on commit drop as
  select r.id,array_agg(f.id) filter(where f.id is not null) as candidates
  from public.reports r left join lateral public.find_wilayah(
    extensions.st_y(r.lokasi::extensions.geometry),extensions.st_x(r.lokasi::extensions.geometry)) f on true
  where r.wilayah_id is null group by r.id;
update public.reports r set wilayah_id=b.candidates[1]
  from wilayah_backfill b where r.id=b.id and cardinality(b.candidates)=1 and r.wilayah_id is null;
-- Unresolved rows are intentionally retained, not assigned arbitrarily.
select id,case when candidates is null then 'Di luar poligon' else 'Perbatasan/ambigu' end as perlu_review,
  candidates from wilayah_backfill where coalesce(cardinality(candidates),0)<>1;
commit;
