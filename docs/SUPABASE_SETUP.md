# Menyiapkan Supabase untuk EcoSpot

## 1. Buat proyek

1. Masuk ke [Supabase Dashboard](https://supabase.com/dashboard), pilih **New project**.
2. Pilih organisasi, isi nama `EcoSpot`, buat kata sandi database yang kuat, dan pilih region yang sesuai. Tunggu database siap.
3. Gunakan proyek baru/kosong untuk migrasi awal ini. Jangan jalankan di proyek yang sudah memiliki tabel EcoSpot.

## 2. Jalankan migrasi

Buka **SQL Editor → New query**. Salin seluruh isi berkas berikut, jalankan satu per satu sesuai urutan, dan pastikan masing-masing sukses:

1. `supabase/migrations/20261017000000_ecospot_schema.sql`
2. `supabase/migrations/20261017000001_ecospot_rls_storage.sql`

Jangan membuat tabel, enum, trigger, atau policy secara terpisah di Table Editor. Semua definisi ada dalam migrasi. Setiap berkas memakai transaksi; bila gagal, perbaiki penyebab sebelum mengulang berkas tersebut. Migrasi awal bukan skrip yang dijalankan ulang setelah sukses.

Migrasi pertama memasang PostGIS pada schema `extensions`, membuat enam tabel PRD, lima enum, dua index, trigger, serta RPC. Jika PostGIS sudah aktif di schema `public`, fungsi tetap dapat menemukannya melalui search path `public, extensions`. Jangan mengaktifkan extension tersebut di schema lain.

**Catatan riwayat:** menjalankan SQL Editor tidak mencatat riwayat migrasi CLI secara otomatis. Jika nanti beralih ke `supabase db push`, tautkan proyek lalu tandai versi `20261017000000` dan `20261017000001` sebagai applied melalui `supabase migration repair` setelah memastikan isi database cocok. Jangan menjalankan ulang CREATE TABLE di database yang sama.

## 3. Bucket foto

Migrasi kedua **membuat bucket `report-photos` beserta policy Storage**. Buka **Storage**, pastikan bucket tersedia dan **Public bucket** aktif. Tidak perlu membuat bucket kedua melalui tombol dashboard.

Jika bucket sudah dibuat manual dengan nama persis tersebut sebelum migrasi, migrasi mempertahankan bucket dan menetapkannya publik. Object key saat unggah nantinya: `{user_id}/{uuid-foto}.jpg` di dalam bucket `report-photos`, bukan `report-photos/{user_id}/...` sebagai object key. Unggah memakai `upsert: false`.

Sesuai PRD, berkas di bucket publik dapat dibaca lewat URL publik, termasuk jika laporan kemudian ditolak. RLS membatasi akses record laporan/foto, bukan kerahasiaan URL bucket publik. Upload hanya untuk pengguna login ke folder UID sendiri; update/delete object tidak diberikan.

## 4. Matikan konfirmasi email untuk pengembangan/demo

Buka **Authentication → Sign In / Providers → Email** (nama menu dapat berbeda pada versi dashboard), nonaktifkan **Confirm email**, lalu **Save**. Pastikan provider Email dan pendaftaran pengguna aktif. Registrasi email baru akan langsung dianggap terkonfirmasi; fitur registrasi aplikasi baru dibuat di Fase 1.

## 5. Isi konfigurasi lokal

Ambil **Project URL** dari dialog **Connect** atau **Settings → Data API**. Ambil **anon public key** atau **publishable key** dari **Settings → API Keys**. Jangan gunakan `service_role`, secret key, atau kata sandi database di aplikasi.

Dari root proyek:

```powershell
Copy-Item config/supabase.example.json config/supabase.local.json
```

Isi nilai lokal di `config/supabase.local.json`, yang sudah di-gitignore. Jalankan:

```powershell
flutter pub get
flutter run --dart-define-from-file=config/supabase.local.json
```

Alternatif langsung:

```powershell
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_KEY
```

Keduanya menggunakan nilai compile-time `String.fromEnvironment`; tidak ada dependency dotenv. Setelah mengubah nilai, hentikan lalu jalankan ulang aplikasi. Kunci publik pada aplikasi klien memang dapat diekstrak; keamanan data ditegakkan oleh RLS, bukan kerahasiaan kunci publik.

## 6. Verifikasi manual

1. Tekan **Uji koneksi Supabase**: harus tampil **Berhasil terhubung ke Supabase.** Permintaan ke `/auth/v1/settings` memverifikasi keterjangkauan Auth API dan public key tanpa login. Ini tidak membuktikan migrasi telah diterapkan.
2. Di **Table Editor**, pastikan `profiles`, `reports`, `report_photos`, `report_supports`, `comments`, `status_logs` tersedia dengan RLS aktif. `spatial_ref_sys` milik PostGIS bukan tabel aplikasi.
3. Jalankan pemeriksaan read-only berikut di SQL Editor:

```sql
select tablename, rowsecurity from pg_tables
where schemaname = 'public' and tablename in
('profiles','reports','report_photos','report_supports','comments','status_logs');
select id, public from storage.buckets where id = 'report-photos';
select schemaname, tablename, policyname from pg_policies
where schemaname = 'public'
   or (schemaname = 'storage' and policyname like 'ecospot_%');
```

4. Aktifkan mode pesawat, tekan tombol uji: muncul pesan ramah, loading berhenti paling lambat sekitar 15 detik, tombol dapat dicoba kembali. Matikan mode pesawat dan ulangi.
5. Coba key publik salah: aplikasi menampilkan pesan konfigurasi/koneksi, tanpa response mentah atau kunci.
6. Login/peran, unggah foto, dan peta diuji pada fase masing-masing. Pengujian SQL lokal tersedia dalam `supabase/tests/`; tidak menyentuh proyek Supabase Anda.

## Ketentuan untuk fase berikutnya

- Semua akun otomatis mendapat peran `warga`; abaikan nilai peran dalam metadata registrasi.
- Query profil harus memilih `id,nama,peran,created_at` secara eksplisit, **bukan `select('*')`**. `fcm_token` tidak boleh dibaca lintas pengguna. Pemilik dapat membaca token sendiri lewat RPC `get_my_fcm_token()` dan menulis token sendiri lewat update profil.
- Admin pertama dapat ditetapkan lewat SQL Editor sesuai PRD setelah akun dibuat. Jika membutuhkan skrip bootstrap, simpan sebagai migrasi baru berisi identitas akun demo yang sudah disepakati; tidak ada akun atau UUID yang ditebak pada Fase 0.
- Transisi status di database: `baru → diverifikasi/ditolak`, `diverifikasi → diproses`, `diproses → selesai`. Penugasan dari status Diverifikasi dilakukan terpisah dan tidak mengubah status. Foto `sesudah` harus sudah tercatat sebelum penyelesaian.
- Petugas dapat membaca laporan umum, tetapi hanya mengubah status tugas sendiri (klarifikasi pengguna pada `docs/PRD.md`). Admin memverifikasi/menolak dan menugaskan; petugas terkait memulai/menyelesaikan.
- Skema SQLite `drafts` dari bagian 8 ditujukan untuk perangkat di Fase 10; tidak dibuat sebagai tabel PostgreSQL.

Referensi: [API keys](https://supabase.com/docs/guides/getting-started/api-keys), [pengaturan Auth](https://supabase.com/docs/guides/auth/general-configuration), [RLS](https://supabase.com/docs/guides/database/postgres/row-level-security), [column privileges](https://supabase.com/docs/guides/database/postgres/column-level-security).
