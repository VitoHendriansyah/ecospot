# Konfigurasi dan pengujian notifikasi Firebase

Kode sudah tersedia. Push sungguhan belum bisa diuji sebelum kamu membuat Firebase, memasang `google-services.json`, mengisi secret, menerapkan migrasi dan deploy fungsi. Akun/login tetap memakai Supabase. Tidak perlu membuat Firebase Authentication atau Firestore.

## 1. Buat Firebase dan daftarkan aplikasi Android

1. Buka [Firebase Console](https://console.firebase.google.com/), pilih **Create a project**, beri nama EcoSpot. Analytics boleh dimatikan.
2. Dalam proyek tersebut pilih **Add app → Android**.
3. Isi **Android package name** tepat `com.ecospot.ecospot`. Nama panggilan boleh EcoSpot. SHA-1 belum diperlukan untuk FCM; Google login tetap Fase 11.
4. Unduh `google-services.json`, lalu taruh tepat di:
   `C:\Semester 5\PPB\PROJECT ECOSPOT\ecospot\android\app\google-services.json`.
   Jangan di folder lib, jangan mengubah isinya, dan pastikan nama tidak menjadi `(1)` atau `.json.json`.
5. Bagian penambahan plugin/SDK Gradle sudah ditangani proyek. Jangan menempel ulang contoh native SDK dari wizard. Selesaikan wizard.

Penempatan berkas dan plugin mengikuti [panduan Android Firebase](https://firebase.google.com/docs/android/setup). Plugin Google Services hanya diterapkan jika berkas ada. Tanpanya aplikasi tetap berjalan dan Profil menampilkan notifikasi belum dikonfigurasi. Setelah menambahkan/mengubah JSON, hentikan aplikasi lalu build/run ulang penuh; hot reload saja tidak cukup.

## 2. Siapkan kredensial server Firebase

1. Firebase **Project settings → Cloud Messaging**: pastikan **Firebase Cloud Messaging API (V1)** aktif. Jika belum, buka tautan pengelolaan API ke Google Cloud dan aktifkan **Firebase Cloud Messaging API** untuk proyek Firebase yang sama.
2. Firebase **Project settings → Service accounts → Firebase Admin SDK → Generate new private key**. Unduh JSON dan simpan pribadi, misalnya di Downloads. Ini berbeda dari `google-services.json` Android.
3. Service account tersebut harus berhak mengirim pesan pada proyek Firebase ini. Bila menggunakan akun khusus, berikan peran **Firebase Cloud Messaging API Admin** (`roles/firebasecloudmessaging.admin`) melalui IAM Google Cloud.

Service account hanya untuk server Edge Function. Jangan kirim berkas/isinya ke chat atau menaruhnya di aplikasi/Git. Fungsi menukar JWT RS256 menjadi OAuth access token berumur pendek lalu menggunakan FCM HTTP v1, sesuai [otorisasi FCM](https://firebase.google.com/docs/cloud-messaging/send/v1-api).

## 3. Isi secret dan deploy Edge Function

Perintah berikut dijalankan sendiri di PowerShell. Kamu perlu Node.js LTS dengan npm/npx di PATH; cek `node --version` dan `npx --version`. Jika belum tersedia, pasang Node.js LTS dari situs resminya dan buka ulang terminal.

```powershell
cd "C:\Semester 5\PPB\PROJECT ECOSPOT\ecospot"
npx supabase@latest login
```

Perintah login membuka proses login Supabase. Gunakan akun pemilik proyek. Tidak perlu menyalin kunci database ke kode.

Siapkan env lokal. **Ganti path contoh** pada `$firebaseAccountFile` dengan file private key yang diunduh di langkah 2, lalu jalankan blok ini sekali:

```powershell
$firebaseAccountFile = "C:\Users\VICTUS\Downloads\NAMA-FILE-PRIVATE-KEY.json"
$firebaseAccountJson = Get-Content -LiteralPath $firebaseAccountFile -Raw | ConvertFrom-Json | ConvertTo-Json -Compress -Depth 20
$pushSecretBytes = New-Object byte[] 32
$pushSecretGenerator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$pushSecretGenerator.GetBytes($pushSecretBytes)
$pushSecretGenerator.Dispose()
$pushWebhookSecret = [Convert]::ToBase64String($pushSecretBytes)
$pushEnvPath = Join-Path (Get-Location) "config\push.local.env"
[System.IO.File]::WriteAllLines($pushEnvPath, @(
  "PUSH_WEBHOOK_SECRET=$pushWebhookSecret",
  "FIREBASE_SERVICE_ACCOUNT='$firebaseAccountJson'"
), [System.Text.UTF8Encoding]::new($false))

npx supabase@latest secrets set --env-file config/push.local.env --project-ref mghrhaoysaawonewuljh
npx supabase@latest functions deploy send-push --project-ref mghrhaoysaawonewuljh --use-api
```

`config/push.local.env` sudah di-gitignore. Jangan dicetak/dibagikan. Jika mengulang blok pembuat secret, nilai Vault di langkah berikut harus ikut diganti. Perintah `--use-api` memungkinkan deployment tanpa Docker, sesuai [panduan Edge Functions](https://supabase.com/docs/guides/functions/quickstart). Secret memakai [mekanisme Supabase](https://supabase.com/docs/guides/functions/secrets).

Fungsi menggunakan `SUPABASE_URL` dan key `SUPABASE_SECRET_KEYS.default` bawaan lingkungan Edge Supabase (fallback ke `SUPABASE_SERVICE_ROLE_KEY` pada lingkungan legacy); tidak memasukkannya ke Flutter. Key baru dikirim sebagai apikey, bukan JWT. Dua secret yang kamu tambahkan adalah `FIREBASE_SERVICE_ACCOUNT` dan `PUSH_WEBHOOK_SECRET`.

`supabase/config.toml` menetapkan `verify_jwt = false` karena pemanggilnya webhook dengan header `x-ecospot-webhook-secret`, bukan JWT pengguna. Handler memeriksa header rahasia sebelum akses database. Jangan mengganti secret ini dengan public anon/publishable key.

## 4. Isi Vault dan jalankan migrasi baru

Di dashboard Supabase proyek EcoSpot, cari **Vault** (Database/Vault atau pencarian dashboard). Tambahkan dua secret dengan nama tepat:

| Nama Vault | Nilai |
| --- | --- |
| `ecospot_push_url` | `https://mghrhaoysaawonewuljh.supabase.co/functions/v1/send-push` |
| `ecospot_push_webhook_secret` | Sama persis dengan `PUSH_WEBHOOK_SECRET` dari langkah 3 |

Untuk menyalin nilai secret tanpa mencetaknya, di terminal yang sama jalankan `Set-Clipboard -Value $pushWebhookSecret`, lalu paste ke Vault. Jika terminal sudah ditutup, buka file env lokal secara pribadi dan salin nilai `PUSH_WEBHOOK_SECRET` saja (tanpa nama dan tanda `=`).

Jika Vault belum tersedia, aktifkan extension **supabase_vault** lewat Database → Extensions terlebih dahulu. Migrasi juga memastikan extension `pg_net` dan `supabase_vault` tersedia.

Kemudian buka SQL Editor dan jalankan **seluruh isi kedua migrasi Fase 9 secara berurutan**:
1. `supabase/migrations/20261025000000_push_webhooks.sql` — fungsi dan trigger webhook.
2. `supabase/migrations/20261026000000_push_server_permissions.sql` — izin minimum role server untuk membaca data penerima dan membersihkan token kedaluwarsa. BYPASSRLS saja tidak memberi hak SELECT/UPDATE tabel.

Jika file pertama sudah berhasil, cukup jalankan file kedua. Migrasi fase-fase lama tidak perlu diulang. Di proyek pengguna, kedua file ini sudah berhasil diterapkan pada 26 Oktober 2026. Jika menjalankan ulang file pertama yang sudah sukses, trigger akan dilaporkan sudah ada; periksa dahulu hasil eksekusi sebelumnya.

Tidak perlu membuat webhook tambahan lewat menu Database Webhooks: migrasi sudah membuat tiga trigger, dengan payload webhook standar. Membuat webhook kedua untuk kejadian sama akan menggandakan pengiriman. Rahasia diambil dari Vault; tidak ditulis literal ke SQL trigger. `pg_net` mengantrekan HTTP setelah transaksi commit, sehingga tidak menahan proses laporan selama menunggu FCM. Pola ini mengikuti [database webhooks Supabase](https://supabase.com/docs/guides/database/webhooks). Izin tambahan hanya untuk `service_role` milik server; authenticated/anon dan RLS tetap. Jangan mengatasi error server dengan memberi hak baca token kepada pengguna aplikasi.

Untuk memeriksa instalasi tanpa menampilkan rahasia, jalankan di SQL Editor:

```sql
select tgname from pg_trigger
where tgname in ('push_report_created', 'push_report_assigned', 'push_status_changed');

select name from vault.decrypted_secrets
where name in ('ecospot_push_url', 'ecospot_push_webhook_secret');
```

Hasil yang diharapkan: tiga nama trigger dan dua nama secret. Tidak ada perubahan tabel, enum, RLS, atau alur transisi status.

## 5. Jalankan ulang aplikasi

```powershell
cd "C:\Semester 5\PPB\PROJECT ECOSPOT\ecospot"
flutter pub get
flutter run -d 18548c77 --dart-define-from-file=config/supabase.local.json
```

Masuk, pilih **Izinkan notifikasi** saat Android bertanya. Buka **Profil → Notifikasi**: seharusnya tertulis **Notifikasi aktif untuk akun ini**. Jika gagal koneksi, perbaiki internet lalu tekan **Aktifkan / coba lagi**. Jika izin ditolak permanen, aktifkan dari Pengaturan HP → Aplikasi → EcoSpot → Notifikasi dan coba lagi. HP membutuhkan Google Play services.

Verifikasi keberadaan token lewat SQL Editor, tanpa menyalin token mentah:

```sql
select id, nama, peran,
  coalesce(length(fcm_token) > 0, false) as notifikasi_aktif
from public.profiles order by nama;
```

Logout Android yang berhasil harus mengubah token akun itu menjadi NULL. Jika penghapusan token gagal karena offline, logout menampilkan error dan sesi tetap ada agar dapat dicoba ulang. Penulisan token yang sedang berlangsung ditunggu sebelum pembersihan logout; refresh baru diabaikan selama logout. Chrome tidak mendaftarkan FCM sehingga logout Chrome hanya mengakhiri sesi web dan mempertahankan token akun di Android. Bug pembersihan token HP akibat logout Chrome diperbaiki pada 26 Oktober 2026.

## 6. Checklist uji manual

Gunakan laporan sungguhan dan tiga akun yang sudah ada. Untuk notifikasi antarperan, dua sesi harus aktif bersamaan. Dengan satu HP, kamu bisa menjaga akun penerima di HP dan melakukan aksi admin di aplikasi Chrome dari komputer:

```powershell
flutter run -d chrome --dart-define-from-file=config/supabase.local.json
```

Chrome di sini hanya untuk melakukan aksi; integrasi push fase ini khusus Android. Untuk menguji semua penerima termasuk admin saat warga membuat laporan, paling mudah memakai dua HP Android. Satu HP yang logout lalu berganti akun akan menghapus token akun sebelumnya, sehingga akun sebelumnya tidak akan menerima push.

| ID | Cara uji | Hasil yang diharapkan |
| --- | --- | --- |
| N01 | Login warga di HP, izinkan notifikasi | Profil aktif, `notifikasi_aktif=true` untuk warga |
| N02 | Buka kembali aplikasi dengan sesi tersimpan | Tetap login dan token didaftarkan kembali |
| N03 | Warga di HP tekan Home; admin di sesi lain verifikasi laporannya | Android menampilkan status Diverifikasi |
| N04 | Ketuk notifikasi N03 | Detail laporan yang benar terbuka; linimasa tetap dari database |
| N05 | Tutup EcoSpot dari daftar aplikasi (bukan Paksa berhenti); admin ubah status laporan lain | Notifikasi diterima; ketuk membuka aplikasi lalu detail setelah sesi siap |
| N06 | Login petugas di HP; admin di sesi lain menugaskan laporan Diverifikasi | Petugas menerima Tugas baru; ketuk membuka detail; status tetap Diverifikasi |
| N07 | Petugas mulai dan selesaikan dengan foto; pelapor aktif di HP lain | Pelapor mendapat Diproses lalu Selesai dan detail sesuai |
| N08 | Login admin di HP, warga buat laporan dari sesi/perangkat lain | Admin menerima Laporan baru; log awal Baru tidak mengirim notifikasi status ganda ke pelapor |
| N09 | Aplikasi penerima sedang terbuka saat status berubah | Pemberitahuan dalam aplikasi dengan tombol Buka, bukan banner sistem Android ganda |
| N10 | Logout saat online | Token NULL, kembali login; akun lama tidak didaftarkan lagi oleh refresh yang terlambat |
| N11 | Ketuk notifikasi lama setelah masuk sebagai akun berbeda | Detail akun lama tidak dibuka; RLS tetap berlaku |
| N12 | Tolak izin notifikasi | Fitur aplikasi tetap berjalan; Profil menjelaskan cara mengaktifkan |
| N13 | Login tanpa internet / token gagal tersimpan, kemudian online dan tekan coba lagi | Pesan Indonesia, aplikasi tidak macet, token berhasil setelah retry |
| N14 | Matikan internet sebelum logout | Pesan gagal yang jelas; ulangi saat online dan pastikan token NULL |
| N15 | Rotasi/refresh token FCM pada perangkat uji | `profiles.fcm_token` diperbarui; logout tetap membersihkannya. Perubahan dapat diamati pribadi lewat SQL Editor, jangan dibagikan |

Penerimaan background/terminated memakai `onMessageOpenedApp`/`getInitialMessage` sesuai [Flutter FCM](https://firebase.google.com/docs/cloud-messaging/flutter/receive-messages). **Paksa berhenti / Force stop** Android menghentikan penerimaan sampai aplikasi dibuka lagi. Pengaturan baterai OPPO juga dapat menunda penerimaan.

## Diagnosis bila tidak ada notifikasi

Pembaruan diagnosis 26 Oktober 2026: respons HTTP 502 sekarang menyertakan `code` yang aman (untuk kegagalan per penerima, lihat array `diagnostics`). `DATABASE_REPORTS`/`DATABASE_STATUS_LOGS`/`DATABASE_PROFILES` menunjukkan tahap akses tabel; `upstream_status` dan kode SQL yang diizinkan membantu membedakan autentikasi/privilege. `FIREBASE_SERVICE_ACCOUNT_JSON` berarti JSON secret tidak dapat dibaca, `FIREBASE_SERVICE_ACCOUNT_FIELDS` berarti file/kolom bukan service account, `FIREBASE_PRIVATE_KEY` berarti kunci tidak dapat dipakai. `FIREBASE_OAUTH` menyertakan alasan Google yang sudah dibatasi, seperti `invalid_grant`; `FCM_SEND` dapat menunjukkan `SENDER_ID_MISMATCH`. Kode `*_NETWORK` menunjukkan kegagalan koneksi. Tidak ada token, private key, email service account, atau pesan mentah provider di respons. Kode diagnosis memperjelas penyebab; bukan bukti masalah pengiriman sudah selesai.

1. Pastikan Profil menyatakan aktif dan akun penerima belum logout.
2. Periksa izin Android, internet, Play services, dan kecocokan package/project pada JSON.
3. Dashboard Supabase → Edge Functions → send-push → Invocations: 401 berarti secret header tidak cocok; 503 berarti konfigurasi belum lengkap; 502 berarti akses DB/OAuth/FCM belum berhasil. Fungsi tidak mengembalikan token atau error rahasia mentah.
4. Untuk memeriksa HTTP webhook dari SQL Editor (tanpa membuka header request), gunakan:

```sql
select id, status_code, timed_out, created
from net._http_response order by created desc limit 10;
```

5. Pastikan FCM HTTP v1 aktif dan service account memiliki hak mengirim pada proyek yang sama dengan aplikasi. Setelah mengubah secret, deploy ulang jika diperlukan.
6. Notifikasi tidak dikirim ulang untuk riwayat sebelum setup; buat perubahan status/penugasan baru yang sah. Jangan memaksa transisi ilegal atau menonaktifkan trigger status.

## Batas yang masih berlaku

- Pengiriman push bersifat best effort. Status laporan tetap tersimpan jika Firebase/webhook gagal. Tidak ada outbox atau retry otomatis persisten pada fase ini; `pg_net` menyimpan hasil sementara untuk diagnosis. Pengulangan webhook manual bisa mengirim ulang push. Android memakai tag kejadian yang sama untuk mengurangi duplikasi notifikasi tertunda, dan aplikasi mengabaikan ketukan kejadian sama selama sesi.
- Satu `fcm_token` per profil sesuai PRD: login pada HP lain menggantikan token sebelumnya. Tidak ada daftar banyak perangkat.
- Foreground memakai SnackBar dengan aksi Buka; tidak menambah library notifikasi lokal di luar stack PRD.
- Service account ada hanya di secret server; URL webhook dan secret header ada di Vault. Akses sebagai pemilik database ke antrean internal pg_net tetap harus dibatasi; jangan membagikan hasil query yang berisi header.
- Kode dan tes lokal tidak membuktikan push sungguhan. N01–N15 baru dapat dicentang setelah konfigurasi Firebase/Supabase dan uji HP selesai.
