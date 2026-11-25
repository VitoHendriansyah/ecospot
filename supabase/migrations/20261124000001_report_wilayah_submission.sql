begin;

-- Explicit kelurahan overload; original signature remains for legacy clients/drafts.
-- Invoker rights preserve all existing RLS, grants and status triggers.
create or replace function public.create_report_with_photos(
  p_id uuid,
  p_lat double precision,
  p_lng double precision,
  p_waste_type public.waste_type,
  p_volume public.waste_volume,
  p_description text,
  p_photos jsonb,
  p_wilayah_id uuid
) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
  actor uuid := auth.uid();
  item jsonb;
  photo_id uuid;
  expected_path text;
  saved public.reports%rowtype;
begin
  if actor is null or public.current_role() is distinct from 'warga'::public.user_role then
    raise exception 'Hanya warga yang dapat membuat laporan.';
  end if;
  if p_id is null or p_lat is null or p_lng is null
    or not (p_lat between -90 and 90) or not (p_lng between -180 and 180)
    or p_waste_type is null or p_volume is null
    or char_length(coalesce(p_description, '')) > 300 then
    raise exception 'Data laporan belum lengkap atau tidak valid.';
  end if;
  if p_photos is null or jsonb_typeof(p_photos) <> 'array' then
    raise exception 'Tambahkan 1–3 foto.';
  end if;
  if jsonb_array_length(p_photos) not between 1 and 3 then
    raise exception 'Tambahkan 1–3 foto.';
  end if;
  if (select count(distinct value->>'id') from jsonb_array_elements(p_photos))
    <> jsonb_array_length(p_photos) then
    raise exception 'Foto tidak boleh berulang.';
  end if;

  if not exists(select 1 from public.wilayah w join public.wilayah_levels l on l.level=w.level where w.id=p_wilayah_id and l.report_target) then
    raise exception 'Pilih kelurahan yang valid.';
  end if;

  -- Serializes retries of this ID without a table or a new UPDATE policy.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(actor::text), pg_catalog.hashtext(p_id::text));
  for item in select value from jsonb_array_elements(p_photos) loop
    photo_id := (item->>'id')::uuid;
    expected_path := actor::text || '/' || p_id::text || '/' || photo_id::text || '.jpg';
    if photo_id is null or (item->>'path') is distinct from expected_path
      or coalesce(item->>'url', '') !~ '^https://[^/]+/storage/v1/object/public/report-photos/'
      or right(item->>'url', length(expected_path) + 1) <> '/' || expected_path
      or not exists (select 1 from storage.objects
        where bucket_id = 'report-photos' and name = expected_path) then
      raise exception 'Foto belum berhasil diunggah atau bukan milik Anda.';
    end if;
  end loop;

  select * into saved from public.reports where id = p_id;
  if found then
    -- Return the original report even after the officer has added after-proof.
    if saved.wilayah_id is distinct from p_wilayah_id or saved.reporter_id <> actor
      or extensions.st_x(saved.lokasi::extensions.geometry) <> p_lng
      or extensions.st_y(saved.lokasi::extensions.geometry) <> p_lat
      or saved.jenis_sampah <> p_waste_type or saved.volume <> p_volume
      or coalesce(saved.deskripsi, '') <> btrim(coalesce(p_description, ''))
      or (select count(*) from public.report_photos where report_id = p_id and tipe = 'sebelum')
        <> jsonb_array_length(p_photos)
      or exists (
        select 1 from jsonb_array_elements(p_photos) q
        where not exists (select 1 from public.report_photos f
          where f.id = (q.value->>'id')::uuid and f.report_id = p_id
          and f.url = q.value->>'url' and f.tipe = 'sebelum')
      ) then
      raise exception 'ID pengiriman sudah dipakai untuk laporan berbeda.';
    end if;
  else
    insert into public.reports (id, reporter_id, lokasi, jenis_sampah, volume, deskripsi, wilayah_id)
      values (p_id, actor,
        extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography,
        p_waste_type, p_volume, nullif(btrim(coalesce(p_description, '')), ''), p_wilayah_id)
      returning * into saved;
    insert into public.report_photos (id, report_id, url, tipe)
      select (value->>'id')::uuid, p_id, value->>'url', 'sebelum'
      from jsonb_array_elements(p_photos);
  end if;
  return to_jsonb(saved) || jsonb_build_object(
    'lokasi', extensions.st_asgeojson(saved.lokasi::extensions.geometry)::jsonb);
end;
$$;

revoke all on function public.create_report_with_photos(uuid, double precision,
  double precision, public.waste_type, public.waste_volume, text, jsonb, uuid)
  from public, anon;
grant execute on function public.create_report_with_photos(uuid, double precision,
  double precision, public.waste_type, public.waste_volume, text, jsonb, uuid)
  to authenticated;

commit;
