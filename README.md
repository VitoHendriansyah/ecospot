# EcoSpot

Aplikasi Android berbasis Flutter untuk pelaporan titik pembuangan sampah liar. Warga membuat laporan dengan foto dan lokasi, verifikator memeriksa sesuai wilayah, admin menugaskan petugas, dan petugas mengirim foto bukti penanganan.

Versi saat ini **0.1.3, build 4** dengan ID paket **com.ecospot.ecospot** dan minimum **Android 8.0 / API 26**.

## Fitur

- Login email/Google, sesi tersimpan, dan akses Warga, Verifikator, Admin, serta Petugas.
- Peta OpenStreetMap, GPS, pencarian alamat Nominatim, cluster serta filter status, jenis, dan radius.
- Laporan dengan foto, kompresi, dukungan, komentar, riwayat dan linimasa status.
- Verifikasi, penolakan, penerusan, penugasan, foto bukti, rekap wilayah, ekspor CSV, dan pengelolaan peran.
- Draf offline Android dengan SQLite, sinkronisasi, notifikasi Firebase dan Supabase Realtime.
- Pilihan tema dan prestasi pelapor berupa poin serta lencana.

## Teknologi dan struktur

Flutter/Dart dan Material 3; Provider untuk state; Supabase Auth/PostgreSQL/PostGIS/Storage/Realtime/Edge Functions; Firebase Cloud Messaging; SQLite untuk draf Android.

```text
lib/
  core/        # Konfigurasi, tema, routing, utilitas
  models/      # Model data
  providers/   # State dan alur antarmuka
  services/    # Akses data dan kemampuan perangkat
  screens/     # Halaman aplikasi
  widgets/     # Komponen antarmuka
supabase/
  migrations/  # Skema, fungsi, trigger, dan aturan akses
  functions/   # Edge Function send-push
  tests/       # Pengujian SQL dan handler notifikasi
test/          # Pengujian Flutter
docs/          # Pembagian tugas dan dokumentasi rilis
```

## Menjalankan aplikasi

1. Siapkan Flutter stable yang memenuhi constraint Dart pada `pubspec.yaml`, Android SDK, serta HP/emulator Android.
2. Periksa toolchain dengan `flutter doctor`.
3. Untuk backend baru, terapkan [migrasi Supabase](supabase/migrations) sesuai urutan nama berkas.
4. Salin `config/supabase.example.json` menjadi `config/supabase.local.json`, lalu isi URL dan kunci publik Supabase secara lokal.
5. Untuk fitur Google dan notifikasi, hubungkan proyek Firebase. Pengiriman notifikasi di backend memakai [Edge Function send-push](supabase/functions/send-push).

```powershell
flutter pub get
flutter devices
flutter run --dart-define-from-file=config/supabase.local.json
```

Konfigurasi lokal, keystore, password, service account dan secret server tidak disimpan di Git. Jangan memasukkan service_role atau client secret ke aplikasi.

## Build release

Siapkan signing sesuai [dokumentasi rilis](docs/RILIS_TERBARU.md), kemudian jalankan:

```powershell
flutter build apk --release --dart-define-from-file=config/supabase.local.json
```

Hasil: `build/app/outputs/flutter-apk/app-release.apk`. Pembaruan memakai application ID dan sertifikat signing yang sama; simpan keystore dengan aman.

## Pemeriksaan

```powershell
flutter analyze
flutter test
```

Pengujian SQL lokal, dari direktori `supabase/tests`:

```powershell
npm install
npm test
node --test send_push_test.mjs
```

Tes lokal memakai fixture atau pengganti layanan. Uji APK pada perangkat Android untuk memeriksa pemasangan dan alur pengguna.

## Dokumentasi

| Dokumen | Kegunaan |
| --- | --- |
| [Pembagian tugas](docs/PEMBAGIAN_TUGAS.md) | Anggota, modul, dan lokasi kode |
| [Rilis terbaru](docs/RILIS_TERBARU.md) | Versi 0.1.3 build 4, pemasangan, dan build APK |
