# Login Google dan fitur administrasi

Fitur admin berada pada tab **Antrean** → subtab **Statistik** dan **Pengguna**. Statistik menghitung semua laporan yang dapat dibaca admin, termasuk Ditolak, per status dan per jenis sampah, beserta total selesai. Data diambil bertahap per 200 baris; hasil gagal tidak dipakai sebagai hitungan parsial. Tarik ke bawah atau tekan muat ulang untuk memperbarui. Ini pembacaan saat diminta, bukan statistik Realtime.

## 1. Jalankan migrasi nama profil Google

Buka SQL Editor proyek Supabase EcoSpot. Salin seluruh isi file berikut, lalu tekan **Run**:

`supabase/migrations/20261027000000_google_profile_name.sql`

Migrasi hanya memperbarui fungsi `handle_new_user` pada PRD bagian 8 agar nama dari metadata `nama`, `full_name`, atau `name` dapat dipakai. Tidak menambah tabel, kolom, policy, atau hak akses. Akun baru tetap **Warga**, meskipun metadata mencoba meminta peran Admin. Nama akun yang sudah ada tidak diubah.

Migrasi ini sudah diuji lokal, **belum dijalankan pada Supabase hosted oleh pengerjaan fase ini**. Statistik, ekspor, dan kelola pengguna memakai skema/RLS/trigger sebelumnya; tidak perlu migrasi lain untuk ketiganya.

## 2. Ambil SHA-1 debug

Jalankan di PowerShell:

```powershell
cd "C:\Semester 5\PPB\PROJECT ECOSPOT\ecospot\android"
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio1\jbr"
.\gradlew.bat signingReport
```

Cari bagian **Variant: debug**, lalu salin nilai **SHA1**. Alternatif langsung dari debug keystore:

```powershell
& "C:\Program Files\Android\Android Studio1\jbr\bin\keytool.exe" -list -v -alias androiddebugkey -keystore "$env:USERPROFILE\.android\debug.keystore" -storepass android -keypass android
```

Pada mesin pengembangan ini, fingerprint debug yang diperiksa 27 Oktober 2026 adalah:

```text
SHA-1: FF:C4:20:82:43:86:6A:6F:26:44:57:F6:D1:39:44:0B:68:DA:54:84
```

Gunakan hasil mesin/keystore yang benar-benar membangun APK. Fingerprint adalah identitas sertifikat publik, bukan kata sandi atau private key. Jika kelak memakai signing release atau Play App Signing, daftarkan fingerprint sertifikat penandatangan APK tersebut juga; finalisasi signing rilis tetap Fase 12. [Dokumentasi autentikasi klien Google](https://developers.google.com/android/guides/client-auth).

## 3. Konfigurasi Firebase dan Google Cloud

Gunakan proyek Firebase EcoSpot yang sudah dipakai FCM:

1. Firebase Console → **Project settings** → **General** → aplikasi Android **com.ecospot.ecospot**.
2. Pada **SHA certificate fingerprints**, tambahkan SHA-1 debug tadi dan simpan.
3. Buka **Authentication** → **Sign-in method**, aktifkan **Google**, pilih email dukungan, lalu simpan. Langkah ini membantu menyiapkan OAuth pada proyek Firebase/Google Cloud yang sama; sesi aplikasi tetap memakai **Supabase Auth**, bukan Firebase Auth.
4. Unduh ulang `google-services.json` dari pengaturan aplikasi Android. Ganti file di:

   `C:\Semester 5\PPB\PROJECT ECOSPOT\ecospot\android\app\google-services.json`

5. Pastikan package name sesuai. Konfigurasi baru harus memiliki OAuth client bertipe Web (`client_type: 3`) dan Android yang sesuai package/SHA-1. File lokal yang diperiksa sebelum setup Fase 11 **belum memiliki Web OAuth client**.
6. Di Google Cloud Console proyek yang sama, buka **Google Auth Platform / Clients** (atau **APIs & Services → Credentials**). Cari **OAuth client tipe Web application**, salin **Client ID** dan **Client secret**. Client secret hanya untuk dashboard Supabase; jangan masukkan ke aplikasi atau kirimkan lewat chat.
7. Jika perlu membuat Web client, tambahkan **Authorized redirect URI** yang ditampilkan provider Google pada dashboard Supabase (`https://<project-ref>.supabase.co/auth/v1/callback`). Pastikan Android OAuth client memakai package `com.ecospot.ecospot` dan SHA-1 yang sesuai. Jika consent screen masih Testing, tambahkan akun penguji pada daftar test users bila diminta Google.

Google Sign-In Android memakai Web client ID sebagai `serverClientId`, bukan Android client ID. File Firebase yang memiliki Web OAuth entry bisa menyediakannya otomatis. [Panduan plugin Android](https://pub.dev/packages/google_sign_in_android), [panduan Firebase Google Sign-In](https://firebase.google.com/docs/auth/android/google-signin).

## 4. Aktifkan Google di Supabase

1. Supabase Dashboard → **Authentication** → **Sign In / Providers** → **Google**.
2. Aktifkan provider. Masukkan Web OAuth client ID yang sama dengan langkah sebelumnya pada **Client IDs**, dan Web OAuth client secret pada kolom secret.
3. Bila memakai lebih dari satu client ID, ikuti format daftar dari dashboard/dokumentasi dan letakkan Web client ID lebih dahulu. Jangan memakai service account FCM sebagai OAuth secret.
4. Simpan. Biarkan pemeriksaan nonce pada konfigurasi normal; integrasi ini memakai native Google ID token Android tanpa nonce tambahan dan tidak memerlukan penonaktifan nonce secara umum.

[Panduan Google Supabase](https://supabase.com/docs/guides/auth/social-sign-in/auth-google), [referensi signInWithIdToken Flutter](https://supabase.com/docs/reference/dart/auth-signinwithidtoken).

## 5. Konfigurasi aplikasi dan jalankan

Opsional: tambahkan **Web client ID publik** ke file lokal `config/supabase.local.json`, bersama URL dan public anon/publishable key yang sudah ada:

```json
{
  "SUPABASE_URL": "https://YOUR_PROJECT_REF.supabase.co",
  "SUPABASE_ANON_KEY": "YOUR_PUBLIC_ANON_OR_PUBLISHABLE_KEY",
  "GOOGLE_WEB_CLIENT_ID": "YOUR_WEB_OAUTH_CLIENT_ID.apps.googleusercontent.com"
}
```

Jika `GOOGLE_WEB_CLIENT_ID` kosong/tidak diisi, plugin menggunakan Web OAuth client pada `google-services.json`. Jika diisi, ID harus cocok dengan client Web dan provider Supabase. Client secret tidak pernah dibaca aplikasi. File lokal, Firebase JSON, dan keystore tetap di-gitignore.

```powershell
cd "C:\Semester 5\PPB\PROJECT ECOSPOT\ecospot"
flutter pub get
flutter run -d 18548c77 --dart-define-from-file=config/supabase.local.json
```

Google dan share_plus adalah plugin baru: pasang ulang APK sebagai pembaruan melalui flutter run, jangan hanya hot reload. Jangan uninstall/hapus data jika masih memiliki draf offline. Untuk Google login, gunakan HP Android; tombol native Google tetap nonaktif di Chrome. Login email dan fitur online Chrome tetap tersedia.

## 6. Checklist uji manual

### Statistik dan CSV

1. Masuk sebagai Admin → Antrean → Statistik. Cocokkan total laporan dan setiap hitungan status/jenis dengan Table Editor Supabase, termasuk baris Ditolak. Status/jenis tanpa laporan harus bernilai 0. Total selesai harus sama dengan hitungan Selesai.
2. Verifikasi/tolak/selesaikan laporan dengan alur yang sudah ada, lalu muat ulang Statistik. Hitungan harus mengikuti perubahan.
3. Tekan **Ekspor CSV**, pilih aplikasi berbagi/penyimpanan yang tersedia pada HP. Buka berkas dengan spreadsheet atau editor teks. Membuka pilihan berbagi belum berarti file sudah dikirim; pilih tujuan sampai selesai.
4. Header persis: `id,tanggal,jenis,volume,status,lat,lng,pelapor,petugas`. Satu baris per laporan, termasuk Ditolak; jumlah baris data sama dengan total saat ekspor. Tanggal memakai UTC ISO 8601; jenis/volume/status memakai nilai enum database. Pelapor/petugas berisi nama, petugas kosong bila belum ditugaskan. Koordinat lat/lng jangan tertukar.
5. Nama berkoma, tanda kutip, baris baru, dan Unicode tetap menjadi satu sel. Nama yang dimulai penanda formula diberi apostrof agar dibaca sebagai teks. CSV memakai koma, CRLF, dan UTF-8 BOM; pada Excel dengan pemisah lokal berbeda gunakan **Data → From Text/CSV**, pilih delimiter koma.
6. Batalkan dialog berbagi: aplikasi tetap dapat dipakai. Matikan internet sebelum ekspor: pesan ramah muncul, tidak membagikan data cache lama seolah-olah baru. Aktifkan internet, coba ulang. Ketukan ganda selama loading tidak membuat dua ekspor.

### Kelola pengguna

1. Buka subtab Pengguna. Cari sebagian nama tanpa memperhatikan huruf besar/kecil, lalu coba ID pengguna. Pencarian lokal atas seluruh profil yang dimuat; tidak mengakses `auth.users`, email, atau token FCM.
2. Ubah akun uji Warga menjadi Petugas. **Batal** pada dialog harus mempertahankan peran. Ulangi dan konfirmasi **Ubah peran**: tampil pesan sukses dan nilai baru. Muat ulang untuk memeriksa hasil server.
3. Login akun yang diubah pada perangkat/sesi lain, atau tutup-buka kembali: diarahkan sesuai `profiles.peran`. Uji kembali perubahan Petugas → Warga atau promosi akun uji menjadi Admin. Gunakan akun uji yang aman untuk diubah.
4. Peran admin yang sedang dipakai dinonaktifkan dan ada penjelasan tidak bisa menurunkan diri sendiri. Proteksi database tetap berlaku jika UI dilewati. Akun Warga/Petugas tidak mendapat tab Statistik/Pengguna.
5. Jika admin lain mengubah peran yang sama lebih dahulu, pembaruan ditolak dengan pesan untuk memuat ulang. Jika respons write terputus, muat ulang daftar sebelum mengulang; tidak ada retry write otomatis.

### Login Google

1. Logout, tekan **Masuk dengan Google**. Pilih akun penguji. Akun baru harus masuk sebagai Warga, nama terisi dari metadata, marker/riwayat mengikuti akun tersebut.
2. Tutup lalu buka aplikasi: sesi Supabase tetap dipulihkan. Logout tersedia di Profil dan mengikuti cleanup FCM Android yang sudah ada.
3. Batalkan pemilih akun: tetap di login, tombol dapat ditekan kembali, tidak membuat sesi baru. Uji internet mati: tampil pesan ramah dan loading berakhir.
4. Ubah peran akun Google melalui admin lalu masuk ulang: routing mengikuti peran server, bukan identitas Google. Pengguna tidak pernah memilih peran saat login.
5. Bila akun Google memakai email akun email/password yang sudah ada, periksa identitas/UID pada Supabase: penautan mengikuti kebijakan Supabase dan verifikasi email, bukan penggabungan profil buatan aplikasi. Gunakan akun Google baru untuk uji signup pertama.
6. Jika login langsung batal tanpa memilih akun atau token tidak tersedia, periksa SHA-1, package name, Web client ID, Web OAuth entry dalam Firebase JSON terbaru, test users, dan provider Google Supabase. Jangan menempelkan token/client secret ke log atau chat.
