-- FASE 2: DATA CONTOH SAJA. Jalankan manual di SQL Editor pada proyek pengembangan.
-- Tidak mengubah schema, RLS, fungsi, atau menonaktifkan trigger.
-- Aman diulang: UUID khusus contoh dan transisi hanya dijalankan bila masih perlu.
begin;
do $$
declare
  warga_id uuid;
  petugas_id uuid;
begin
  select id into warga_id from public.profiles where peran = 'warga' order by created_at limit 1;
  select id into petugas_id from public.profiles where peran = 'petugas' order by created_at limit 1;
  if warga_id is null or petugas_id is null then
    raise exception 'Siapkan akun Warga dan Petugas dari Fase 1 terlebih dahulu.';
  end if;

  insert into public.reports (id, reporter_id, lokasi, alamat, jenis_sampah, volume, deskripsi)
  values
    ('20000000-0000-0000-0000-000000000001', warga_id,
      extensions.st_setsrid(extensions.st_makepoint(104.4538, 0.9198), 4326)::extensions.geography,
      'Tanjungpinang - titik contoh merah', 'plastik', 'kecil', 'CONTOH FASE 2 - Baru'),
    ('20000000-0000-0000-0000-000000000002', warga_id,
      extensions.st_setsrid(extensions.st_makepoint(104.4568, 0.9198), 4326)::extensions.geography,
      'Tanjungpinang - titik contoh biru', 'rumah_tangga', 'sedang', 'CONTOH FASE 2 - Diverifikasi'),
    ('20000000-0000-0000-0000-000000000003', warga_id,
      extensions.st_setsrid(extensions.st_makepoint(104.4538, 0.9168), 4326)::extensions.geography,
      'Tanjungpinang - titik contoh oranye', 'konstruksi', 'besar', 'CONTOH FASE 2 - Diproses'),
    ('20000000-0000-0000-0000-000000000004', warga_id,
      extensions.st_setsrid(extensions.st_makepoint(104.4568, 0.9168), 4326)::extensions.geography,
      'Tanjungpinang - titik contoh hijau', 'organik', 'sedang', 'CONTOH FASE 2 - Selesai'),
    ('20000000-0000-0000-0000-000000000005', warga_id,
      extensions.st_setsrid(extensions.st_makepoint(104.4553, 0.9183), 4326)::extensions.geography,
      'Tanjungpinang - contoh ditolak, tidak tampil', 'lainnya', 'kecil', 'CONTOH FASE 2 - Ditolak')
  on conflict (id) do nothing;

  update public.reports set status = 'diverifikasi'
  where id in ('20000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000003',
    '20000000-0000-0000-0000-000000000004') and status = 'baru';

  update public.reports set assigned_to = petugas_id
  where id in ('20000000-0000-0000-0000-000000000003','20000000-0000-0000-0000-000000000004')
    and status = 'diverifikasi' and assigned_to is null;

  update public.reports set status = 'diproses'
  where id in ('20000000-0000-0000-0000-000000000003','20000000-0000-0000-0000-000000000004')
    and status = 'diverifikasi';

  -- Foto placeholder KHUSUS fixture. Bukan bukti pembersihan sungguhan.
  -- Ganti dengan URL foto dari bucket Anda jika ingin menguji foto sesudah.
  insert into public.report_photos(id, report_id, url, tipe)
  values ('30000000-0000-0000-0000-000000000004', '20000000-0000-0000-0000-000000000004',
    'https://example.invalid/foto-bukti-contoh-fase2.jpg', 'sesudah')
  on conflict (id) do nothing;

  update public.reports set status = 'selesai'
  where id = '20000000-0000-0000-0000-000000000004' and status = 'diproses';

  update public.reports set status = 'ditolak', alasan_penolakan = 'Data contoh pengujian status Ditolak.'
  where id = '20000000-0000-0000-0000-000000000005' and status = 'baru';

  insert into public.report_supports(report_id,user_id)
  values ('20000000-0000-0000-0000-000000000001',warga_id),
    ('20000000-0000-0000-0000-000000000001',petugas_id)
  on conflict (report_id,user_id) do nothing;
end;
$$;
select id, status, support_count, extensions.st_asgeojson(lokasi) as lokasi
from public.reports
where id between '20000000-0000-0000-0000-000000000001'::uuid and '20000000-0000-0000-0000-000000000005'::uuid
order by id;
commit;
