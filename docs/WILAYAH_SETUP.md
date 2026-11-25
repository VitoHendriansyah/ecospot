# Setup wilayah EcoSpot

> Lanjutan peran verifikator, pembatasan cakupan, dan routing tersedia di [VERIFIKATOR_DAN_ROUTING.md](VERIFIKATOR_DAN_ROUTING.md). Dokumen ini menjelaskan tahap fondasi; pernyataan fitur yang belum diaktifkan di bawah berlaku pada tahap tersebut.

Implementasi ini hanya fondasi wilayah: referensi kota/kecamatan/kelurahan, closure cakupan, lookup koordinat, pilihan bertingkat pada form, detail dan pengisian wilayah laporan lama. Peran verifikator, penerusan, notifikasi wilayah, rekap wilayah dan pembatasan verifikasi/penugasan berdasarkan cakupan belum diaktifkan. Alur status/peran lama tetap berlaku.

## 1. Periksa sumber terlebih dahulu

Sumber lokal:

- `data/wilayah/wilayah_kelurahan_tanjungpinang.csv`
- `data/wilayah/batas_kelurahan_tanjungpinang.geojson`

CSV dan GeoJSON mempunyai 18 kode unik yang cocok, empat kecamatan. Kode `21.72.04.1001` adalah Kelurahan Tanjungpinang Timur di Kecamatan Bukit Bestari. Nama baku dibaca dari CSV dan diperiksa terhadap GeoJSON. Sumber tidak diedit oleh skrip.

**Validasi 24 November 2026:** sumber awal mempunyai self-intersection pada Air Raja (`21.72.02.1003`). Pengguna kemudian mengganti GeoJSON dengan sumber baru. Pemeriksaan ulang seluruh 18 geometri valid dan impor sumber baru berhasil di database tes PostGIS lokal. Skrip tetap menolak sumber tidak valid dan melakukan rollback seluruh impor; tidak memakai ST_MakeValid otomatis. Tidak ada perbaikan poligon atau perubahan nama oleh implementasi.

Asal yang diberikan: Alf-Anas/batas-administrasi-indonesia, Juni 2023. Data bersifat **indikatif, bukan batas resmi**. Keterangan ini juga muncul pada pemilihan wilayah. SRID 4326; longitude sebelum latitude pada GeoJSON. Kota/kecamatan dihitung dengan ST_Union, tidak digambar ulang.

## 2. Migrasi wajib di Supabase

Cadangkan data, lalu di Supabase → SQL Editor jalankan berkas berikut sesuai urutan, dengan seluruh migrasi proyek sebelumnya sudah terpasang:

1. `supabase/migrations/20261124000000_wilayah.sql`
2. `supabase/migrations/20261124000001_report_wilayah_submission.sql`

Migrasi pertama membuat `wilayah_levels`, `wilayah`, `wilayah_closure`, indeks GiST, RLS referensi hanya baca bagi pengguna login, `profiles.wilayah_id`, `reports.wilayah_id`, RPC find_wilayah dan RPC pengisian laporan lama. Pasangan closure memuat diri sendiri dan seluruh leluhur; penambahan tingkat di bawah kelurahan tidak perlu menulis ulang predicate is_within_scope. Tulis data referensi/cakupan akun hanya lewat operator database, bukan dari aplikasi.

Migrasi kedua menambah overload transaksi laporan dengan parameter `p_wilayah_id` wajib valid; fungsi tujuh parameter lama dipertahankan bagi retry/draf lama. Insert lama tanpa wilayah hanya berhasil jika koordinat menghasilkan tepat satu kelurahan. Hasil kosong/ambigu harus dipilih manual. Sesudah migrasi, laporan lama masih nullable; laporan baru wajib mempunyai kelurahan. Jangan membuka form produksi sebelum data wilayah berhasil diimpor.

Tidak ada koneksi otomatis ke Supabase dari skrip lokal. Tidak perlu memasukkan service-role key ke aplikasi.

## 3. Buat SQL impor di komputer

Gunakan terminal yang memiliki Node.js (terminal Laragon dapat dipakai), masuk ke folder proyek:

```powershell
cd "C:\Semester 5\PPB\PROJECT ECOSPOT\ecospot"
node scripts/import-wilayah.mjs
```

Hasil: `build/import-wilayah.sql`. Lokasi output boleh diberikan sebagai argumen kedua, misalnya `node scripts/import-wilayah.mjs "C:\Temp\import-wilayah.sql"`.

Skrip memeriksa kode unik, baris CSV tanpa GeoJSON, fitur GeoJSON tanpa CSV, kecamatan/nama baku berbeda pada kode sama, dan jumlah 18 kelurahan/4 kecamatan. Jika ada ketidakcocokan, daftar kode/baris bermasalah dicetak dan SQL baru tidak dibuat. Jangan memakai output lama jika perintah terbaru gagal. SHA-256 kedua sumber dicantumkan pada header output.

Buka SQL hasil itu di SQL Editor Supabase dan jalankan sebagai operator `postgres`. Seluruh impor dalam satu transaksi; geometri tidak valid, induk salah atau nama/poligon tersimpan berbeda menyebabkan rollback. Impor ulang sumber sama tidak membuat duplikat atau mengganti ID. Sumber baru yang berbeda tidak menimpa data diam-diam. Gunakan hasil generator dari sumber terbaru, bukan SQL lama sebelum GeoJSON diganti pengguna.

Pemeriksaan setelah impor sukses:

```sql
select level, count(*) from public.wilayah group by level;
-- kota 1, kecamatan 4, kelurahan 18
select count(*) from public.wilayah_closure;
-- 63 pasangan, termasuk diri sendiri
select k.kode_kemendagri,k.nama,p.nama as kecamatan
from public.wilayah k join public.wilayah p on p.id=k.parent_id
where k.kode_kemendagri='21.72.04.1001';
-- Tanjungpinang Timur / Bukit Bestari
```

## 4. Tetapkan admin tingkat kota

Belum ada UI untuk mengubah cakupan akun. Jangan memberikan cakupan kota ke semua admin secara otomatis. Tentukan UUID admin kota yang benar dari Authentication/Profiles, lalu jalankan sebagai operator SQL Editor:

```sql
update public.profiles
set wilayah_id=(select id from public.wilayah where kode_kemendagri='21.72')
where id='GANTI_DENGAN_UUID_ADMIN_KOTA'::uuid and peran='admin';
```

Ganti placeholder UUID sebelum menjalankan. Admin login ulang atau buka ulang aplikasi agar profil/cakupan dimuat. Hanya admin berperan admin dan cakupannya level kota dapat memakai tombol **Isi wilayah laporan lama** pada Detail. Backend menolak admin tanpa cakupan, admin kecamatan, warga, petugas, atau kelurahan tujuan di luar kota cakupannya. Wilayah laporan yang sudah terisi tidak bisa dipindahkan lewat fitur ini. Perubahan wilayah lama dicatat di `report_wilayah_logs`, tidak membuat status log palsu atau mengubah status.

## 5. Backfill laporan lama (opsional)

Sesudah impor sukses, jalankan `supabase/optional/backfill_report_wilayah.sql` melalui SQL Editor. Berkas sengaja berada di luar direktori migrations agar tidak dijalankan otomatis.

- Memakai find_wilayah untuk setiap laporan NULL.
- Hanya mengisi jika hasilnya tepat satu kelurahan.
- Titik kosong atau ambigu tetap NULL dan ditampilkan pada hasil query untuk review.
- Tidak mengubah lokasi, foto, pelapor, status, tanggal dibuat/diverifikasi/selesai, dukungan atau penugasan. `updated_at` mengikuti trigger yang sudah ada.
- Aman dijalankan ulang: laporan yang sudah terisi dilewati.

Jangan memakai pilihan kelurahan terdekat atau nama alamat untuk mengisi laporan yang tidak cocok. Admin kota dapat memilih manual di Detail; laporan lama tetap menampilkan **Belum ditentukan** sampai diisi.

## 6. Pengujian aplikasi

1. Login warga, buat laporan; geser pin beberapa kali. Pencarian menunggu 450 ms, hanya hasil lokasi terbaru yang digunakan.
2. Titik di dalam poligon mengisi kecamatan dan kelurahan otomatis. Coba Tanjungpinang Timur di Bukit Bestari untuk memastikan tidak tertukar nama.
3. Ubah kecamatan secara manual: kelurahan lama dikosongkan; daftar kelurahan hanya anak kecamatan pilihan. Tanpa kelurahan, Kirim ditolak.
4. Titik di laut/luar seluruh poligon menampilkan pesan; pilih kecamatan/kelurahan manual. Titik batas dengan beberapa kandidat tidak memilih kandidat pertama secara acak.
5. Kirim dengan foto; buka detail untuk melihat kecamatan dan kelurahan. Status, warna marker dan linimasa lama tetap sama.
6. Putuskan jaringan sesudah wilayah terpilih: draf menyimpan wilayah bersama isian lain. Buka ulang dan kirim saat online. Daftar wilayah yang sebelumnya berhasil dimuat disimpan sebagai cache lokal referensi (bukan profil/laporan/token), agar pilihan manual tetap tersedia saat offline. Setelah pemasangan/pembaruan pertama, buka form online sekali untuk memuat referensi. Draf lama tanpa wilayah dapat memilih lewat tombol **Pilih wilayah draf lama** di Riwayat jika lookup otomatis tidak tunggal.
7. Buka laporan lama NULL sebagai warga: tampil Belum ditentukan. Sebagai admin kota: isi wilayah, muat ulang dan periksa label. Admin kecamatan/warga/petugas tidak mendapat aksi tersebut; API langsung juga ditolak.

Tes otomatis:

```powershell
flutter analyze
flutter test
node --test scripts/import-wilayah.test.mjs
```

Tes SQL lokal menggunakan dependensi pada `supabase/tests/package.json` (PGlite/PostGIS). Instal pada lingkungan tes, lalu jalankan `node migration_test.mjs` dari direktori tes dengan dependensi tersedia. Mode standar memakai CSV/GeoJSON asli terbaru, bukan poligon pengganti. PostgreSQL lokal ini memakai fixture Auth/Storage/pg_net/Vault, bukan layanan Supabase hosted; tetap perlu uji manual migrasi dan APK release. Sumber tidak valid tetap menggagalkan suite.

Untuk menjalankan regresi SQL secara terpisah dari masalah sumber, tersedia argumen `--wilayah-fixture`: `node migration_test.mjs ../migrations --wilayah-fixture`. Mode ini memakai persegi panjang sintetis hanya di database tes terisolasi, tidak menulis GeoJSON/CSV dan tidak menghasilkan data produksi. Mode ini membuktikan fungsi/RLS/union/idempotensi pada geometri valid, **bukan bukti bahwa impor sumber asli sudah berhasil**.

Hasil pemeriksaan otomatis lokal terakhir (24 November 2026):

| Pemeriksaan | Hasil |
| --- | --- |
| `flutter analyze --no-pub` | Lulus, tidak ada masalah |
| `flutter test --no-pub` | 313 tes lulus |
| Importer Node | 3 tes lulus |
| SQL/PostGIS, seluruh migrasi dan sumber GeoJSON terbaru pengguna | 135 pemeriksaan lulus, termasuk impor ulang, titik dalam/luar/batas, RLS, transaksi dan backfill |
| Notifikasi yang sudah ada | 16 tes lulus |

Sumber GeoJSON yang lulus mempunyai SHA-256 `a2833009bf8d5a6a333a89874d75c5529a778d7b32819b6f40005770a7d912d1`. CSV: `cd3ef35a6ff9a6d0e0fd7f80c0b6839fb8fc0cbdf781be51fbc6c5e124c6d3b5`. Ini hasil tes lokal, bukan pengakuan bahwa SQL sudah diterapkan atau APK sudah diuji manual pada Supabase hosted. Tabel hasil black-box manual proyek tidak diisi/diubah.

## 7. Batas implementasi tahap ini

RLS fondasi hanya mengatur referensi wilayah dan izin khusus pengisian laporan lama. RLS baca laporan umum/Ditolak dan kewenangan admin lama tidak diam-diam diubah menjadi alur verifikator. Cakupan penuh untuk verifikasi, penugasan, kelola pengguna, rekap dan push dikerjakan pada tahap lanjutan sesuai rancangan. Bucket foto tetap seperti sebelumnya.

## 8. Daftar berkas implementasi

Migrasi dan alat impor:

- `supabase/migrations/20261124000000_wilayah.sql`
- `supabase/migrations/20261124000001_report_wilayah_submission.sql`
- `supabase/optional/backfill_report_wilayah.sql`
- `scripts/import-wilayah.mjs`
- `scripts/import-wilayah.test.mjs`

Aplikasi:

- `lib/main.dart`
- `lib/models/wilayah.dart`
- `lib/models/profile.dart`
- `lib/models/report.dart`
- `lib/models/report_submission.dart`
- `lib/models/draft.dart`
- `lib/services/wilayah_service.dart`
- `lib/services/supabase_service.dart`
- `lib/services/draft_store.dart`
- `lib/services/draft_database.dart`
- `lib/providers/wilayah_selection.dart`
- `lib/providers/create_report_provider.dart`
- `lib/providers/draft_provider.dart`
- `lib/widgets/wilayah_fields.dart`
- `lib/widgets/report_wilayah.dart`
- `lib/widgets/draft_list.dart`
- `lib/screens/report/create_report_screen.dart`
- `lib/screens/report/detail_screen.dart`

Tes dan petunjuk:

- `test/wilayah_selection_test.dart`
- `test/wilayah_service_test.dart`
- `test/draft_database_test.dart`
- `test/auth_service_test.dart`
- `test/report_submission_service_test.dart`
- `supabase/tests/wilayah_checks.mjs`
- `supabase/tests/migration_test.mjs`
- `docs/WILAYAH_SETUP.md`

`docs/REVISI_WILAYAH.md`, `docs/PRD.md`, kedua berkas sumber wilayah dan dependensi proyek tidak diubah oleh implementasi ini.

Berkas acuan/masukan yang sebelumnya belum dilacak dan ikut dicatat dalam commit fitur (isinya dipertahankan dari masukan pengguna):

- `docs/REVISI_WILAYAH.md`
- `docs/Rangkuman_Revisi_Voice_20261123.md`
- `data/wilayah/wilayah_kelurahan_tanjungpinang.csv`
- `data/wilayah/batas_kelurahan_tanjungpinang.geojson` (versi terbaru yang diganti pengguna saat pengujian)
