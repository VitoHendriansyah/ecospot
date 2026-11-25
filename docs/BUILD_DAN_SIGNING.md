# Build dan pemasangan release EcoSpot

Konfigurasi release kini memakai keystore khusus melalui `android/key.properties`, bukan debug signing. Label launcher **EcoSpot**, application ID **com.ecospot.ecospot**, minimum Android **API26**. Ikon pin-daun tersedia sebagai vector/adaptive dan monochrome Android13+. Tidak ada dependency ikon baru; sumber desain ada di `assets/branding/ecospot-icon.svg`.

## 1. Pemeriksaan awal

Jalankan migrasi perbaikan retry yang telah disetujui pengguna: buka SQL Editor Supabase, salin seluruh isi `supabase/migrations/20261027000001_retry_before_photos.sql`, lalu Run. Fungsi tetap memakai signature/izin yang sama, tanpa tabel/kolom/RLS baru. Migrasi ini sudah diuji lokal tetapi belum diterapkan ke proyek hosted pada pengerjaan ini. Migrasi Fase 0–11 tetap diperlukan sesuai panduan sebelumnya.

Pastikan Android SDK, Java/Android Studio, Flutter dan koneksi internet tersedia. Proyek Supabase/Firebase/OAuth tetap memakai konfigurasi Fase 0–11. File `config/supabase.local.json` harus berisi URL dan public anon/publishable key yang sudah bekerja; jangan memakai service_role atau client secret dalam aplikasi.

```powershell
cd "C:\Semester 5\PPB\PROJECT ECOSPOT\ecospot"
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio1\jbr"
flutter doctor
flutter pub get
flutter analyze
flutter test
```

Jika lokasi instalasi Android Studio berbeda, sesuaikan JAVA_HOME ke folder `jbr` yang benar. Peringatan Visual Studio Windows tidak menghalangi target Android.

## 2. Buat keystore release sekali saja

Jika belum memiliki keystore release, jalankan helper ini **sendiri pada terminal interaktif**, dari folder proyek:

```powershell
& .\scripts\create-release-key.ps1
```

Helper meminta kata sandi dua kali, membuat kunci RSA/JKS beralias `ecospot`, lalu mengisi `android/key.properties` secara lokal. Kata sandi tidak dikirim lewat argumen command line dan tidak dicetak. File tidak ditimpa jika keystore atau key.properties sudah ada. Bila PowerShell memblokir script, gunakan terminal baru dengan izin proses saja:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\create-release-key.ps1
```

Default keystore: `%USERPROFILE%\.ecospot\keys\ecospot-release.jks`. Cadangkan keystore dan kata sandinya dengan aman; simpan kunci yang sama untuk pembaruan APK berikutnya. Keystore/password/key.properties bukan bagian repo atau salinan source. Jangan kirim password ke chat.

Untuk memakai **keystore yang sudah ada**, jangan buat kunci baru. Salin `android/key.properties.example` menjadi `android/key.properties`, lalu isi secara lokal:

```properties
storeFile=C:/Users/YOUR_USER/.ecospot/keys/ecospot-release.jks
storePassword=ISI_LOKAL
keyAlias=ecospot
keyPassword=ISI_LOKAL
```

Gunakan `/` pada path Windows. Path relatif dihitung dari folder file properties. Isi alias/password sesuai keystore lama, tidak harus sama dengan contoh. Jangan gunakan alias `androiddebugkey`. Helper menangani escape karakter khusus/Unicode; jika mengisi manual, ikuti sintaks Java Properties.

Verifikasi file lokal tidak akan masuk Git:

```powershell
git check-ignore android/key.properties
git status --short
```

`*.jks`, `*.keystore` dan `key.properties` sudah di-gitignore. Jangan menonaktifkan ignore tersebut. Dokumentasi resmi: [Flutter Android signing](https://docs.flutter.dev/deployment/android#sign-the-app).

## 3. Daftarkan SHA-1 release untuk Google login

Helper menampilkan fingerprint publik setelah keystore dibuat. Alternatif, jalankan tanpa password pada argumen agar keytool memintanya secara interaktif:

```powershell
& "$env:JAVA_HOME\bin\keytool.exe" -list -v -alias ecospot -keystore "$env:USERPROFILE\.ecospot\keys\ecospot-release.jks"
```

Tambahkan SHA-1 **release** tersebut ke aplikasi Android `com.ecospot.ecospot` pada Firebase Project settings → General → SHA certificate fingerprints. Unduh ulang `google-services.json` ke `android/app/`. Pastikan Google Cloud mempunyai Android OAuth client dengan package/SHA-1 release dan Web client ID yang cocok dengan provider Supabase. Fingerprint debug yang dipakai Fase 11 berbeda dari kunci release; berhasil login pada debug belum membuktikan login pada release.

Jika secret lama disamarkan Google Cloud, jangan menyalin tanda `***`: gunakan secret yang disimpan saat pembuatan atau tambahkan secret baru pada Web client yang sama dan salin saat ditampilkan. Secret hanya ke dashboard Supabase. [Google client authentication](https://developers.google.com/android/guides/client-auth), [pengelolaan OAuth client](https://support.google.com/cloud/answer/15549257?hl=en).

## 4. Build APK release

Pastikan tidak sedang memakai override QA/CI dari sesi terminal tersebut:

```powershell
$env:ECOSPOT_SIGNING_PROPERTIES = $null
flutter build apk --release --dart-define-from-file=config/supabase.local.json
```

Ini menjalankan `flutter build apk --release` dengan konfigurasi runtime yang diperlukan proyek. Jangan menghilangkan dart-define: URL/key kosong akan menampilkan halaman persiapan, bukan aplikasi yang siap demo. `google-services.json` diproses saat build, jadi perubahan file tersebut memerlukan build/pemasangan baru.

Hasil build produksi yang berhasil:

```text
C:\Semester 5\PPB\PROJECT ECOSPOT\ecospot\build\app\outputs\flutter-apk\app-release.apk
```

Tanpa keystore/key.properties valid, build release sengaja gagal dengan pesan **Signing release EcoSpot belum siap**. Build debug tetap dapat dilakukan tanpa kunci release. Tidak ada fallback diam-diam ke debug key.

Versi aplikasi saat ini tercantum di `pubspec.yaml` (`0.1.1+2`). Untuk pembaruan, gunakan nomor build yang naik, misalnya:

```powershell
flutter build apk --release --dart-define-from-file=config/supabase.local.json --build-name=0.1.1 --build-number=2
```

## 5. Periksa APK dan tanda tangan

Sesuaikan versi folder Build Tools bila SDK yang terpasang berbeda:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\build-tools\36.0.0\apksigner.bat" verify --verbose --print-certs .\build\app\outputs\flutter-apk\app-release.apk
Get-FileHash .\build\app\outputs\flutter-apk\app-release.apk -Algorithm SHA256
```

Pastikan verifikasi berhasil dan sertifikat cocok dengan keystore release yang kamu buat. Jangan membagikan APK yang ditandatangani kunci pengujian sementara. Sertifikat/signature harus tetap sama untuk upgrade; hash SHA-256 berkas APK berubah setiap build dan dicatat pada tabel pengujian.

## 6. Pasang di HP dan jalankan black-box

Gunakan perangkat uji atau pastikan draf pada aplikasi debug sudah tersinkron/dihapus secara sadar sebelum mempertimbangkan penggantian aplikasi.

```powershell
flutter devices
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -s 18548c77 install --no-streaming -r .\build\app\outputs\flutter-apk\app-release.apk
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -s 18548c77 shell am start -n com.ecospot.ecospot/.MainActivity
```

OPPO dapat meminta konfirmasi pemasangan di HP. Jika muncul `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, biasanya debug dan release ditandatangani sertifikat berbeda. **Jangan langsung uninstall**: uninstall/hapus data menghapus sesi dan draf lokal. Pilih perangkat uji lain atau amankan semua draf terlebih dahulu; baru putuskan pemasangan bersih secara manual. Perintah di atas tidak melakukan uninstall otomatis.

Isi [lembar pengujian black-box](PENGUJIAN_BLACKBOX.md) pada APK release. Uji alur tiga peran, batas input, izin, jaringan, Google, FCM, Storage dan ekspor. Catat hasil aktual hanya setelah pengujian dilakukan.