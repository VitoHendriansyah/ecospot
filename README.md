# EcoSpot

Aplikasi Android berbasis Flutter untuk pelaporan titik pembuangan sampah liar. Warga membuat laporan dengan foto dan lokasi, admin memverifikasi serta menugaskan, dan petugas menangani sampai selesai dengan foto bukti.

Versi saat ini: **0.1.1+2**. Application ID: **com.ecospot.ecospot**. Minimum Android: **8.0 / API 26**.

## Fitur

- Login email/Google, sesi tersimpan, dan akses Warga/Petugas/Admin.
- Peta OpenStreetMap, GPS, pencarian alamat Nominatim, cluster serta filter status, jenis, dan radius.
- Laporan dengan foto, kompresi, dukungan, komentar, riwayat dan linimasa status.
- Verifikasi/penolakan admin, penugasan, foto bukti, statistik, CSV, dan pengelolaan peran.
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
docs/          # Spesifikasi dan panduan teknis
```

## Menjalankan aplikasi

1. Siapkan Flutter stable yang memenuhi constraint Dart pada `pubspec.yaml`, Android SDK, serta HP/emulator Android.
2. Periksa toolchain dengan `flutter doctor`.
3. Siapkan backend sesuai [panduan Supabase](docs/SUPABASE_SETUP.md). Untuk proyek baru, terapkan migrasi yang belum ada dari `supabase/migrations` berurutan; jangan mengulang migrasi yang sudah berhasil pada database yang sama.
4. Salin `config/supabase.example.json` menjadi `config/supabase.local.json`, lalu isi URL dan kunci publik Supabase secara lokal.
5. Ikuti [konfigurasi notifikasi](docs/NOTIFIKASI_FIREBASE.md) dan [Google login](docs/LOGIN_GOOGLE_DAN_ADMIN.md) untuk fitur terkait.

```powershell
flutter pub get
flutter devices
flutter run --dart-define-from-file=config/supabase.local.json
```

Konfigurasi lokal, keystore, password, service account dan secret server tidak disimpan di Git. Jangan memasukkan service_role atau client secret ke aplikasi.

## Build release

Siapkan signing sesuai [panduan build dan signing](docs/BUILD_DAN_SIGNING.md), kemudian jalankan:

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

Tes lokal memakai fixture/pengganti layanan. Pengujian di perangkat release tetap diperlukan; catat pada [lembar black-box](docs/PENGUJIAN_BLACKBOX.md). Keberhasilan tes otomatis tidak menggantikan hasil manual.

## Dokumentasi

| Dokumen | Kegunaan |
| --- | --- |
| [Spesifikasi](docs/PRD.md) | Kebutuhan, model data, akses peran dan kriteria penerimaan |
| [Setup Supabase](docs/SUPABASE_SETUP.md) | Database, Storage dan konfigurasi aplikasi |
| [Notifikasi Firebase](docs/NOTIFIKASI_FIREBASE.md) | FCM, Edge Function, secret dan diagnosis |
| [Google dan admin](docs/LOGIN_GOOGLE_DAN_ADMIN.md) | OAuth, SHA-1 dan pengujian fitur administrasi |
| [Build dan signing](docs/BUILD_DAN_SIGNING.md) | Keystore, build, verifikasi dan pemasangan APK |
| [Realtime](docs/REALTIME.md) | Publication, lifecycle, RLS dan uji dua sesi |
| [Filter radius](docs/FILTER_RADIUS.md) | Pusat radius, RPC dan pengujian |
| [Mode gelap](docs/MODE_GELAP.md) | Tema tersimpan dan pemeriksaan antarmuka |
| [Prestasi pelapor](docs/PRESTASI_PELAPOR.md) | Aturan poin/lencana dan migrasinya |
| [Panduan pemakaian](docs/PANDUAN_DAN_KETENTUAN_PEMAKAIAN.md) | Penggunaan aplikasi dan ketentuan |
| [Pengujian black-box](docs/PENGUJIAN_BLACKBOX.md) | 70 rencana kasus uji; hasil manual diisi setelah diuji |
| [Catatan rilis](docs/RILIS_0.1.1.md) | Paket 0.1.1 dan checklist distribusi |
