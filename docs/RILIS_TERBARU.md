# Rilis EcoSpot 0.1.3

| Informasi | Nilai |
| --- | --- |
| Versi dan build | 0.1.3, build 4 |
| Paket Android | `com.ecospot.ecospot` |
| Android minimum | Android 8.0 (API 26) |
| Target APK | API 36 |
| Berkas distribusi | `EcoSpot.apk` |
| Tanggal paket distribusi | 9 Desember 2026 |

## Ringkasan rilis

- Verifikator memeriksa laporan dalam cakupan kelurahannya. Admin mengatur penugasan berdasarkan cakupan wilayah.
- Riwayat menampilkan linimasa dan foto bukti penanganan.
- Statistik admin menampilkan rekap per kota, kecamatan, atau kelurahan. Ekspor CSV mengikuti wilayah dan periode terpilih.

## Pemasangan

1. Gunakan `EcoSpot.apk` yang diberikan oleh tim.
2. Buka APK di perangkat Android. Beri izin pemasangan dari aplikasi pembuka file jika Android memintanya, lalu pilih **Instal**.
3. Buka EcoSpot dan masuk dengan akun yang sesuai.

Pembaruan APK memakai ID paket dan sertifikat signing yang sama. Paket distribusi berukuran 61.391.323 byte dengan SHA-256 berikut.

```text
5f5e3182603fd475e6cb75612c75771eec16e0cf83b4503207194ddc1c42da1c
```

## Build dari kode sumber

1. Siapkan Flutter stable, Android SDK, dan konfigurasi Supabase. Untuk database baru, terapkan migrasi di [supabase/migrations](../supabase/migrations) sesuai urutan nama berkas.
2. Salin [contoh konfigurasi Supabase](../config/supabase.example.json) ke `config/supabase.local.json`. Isi URL proyek dan kunci publik. Jika memakai login Google, siapkan OAuth dan SHA-1 sertifikat release pada konfigurasi Firebase/Google, lalu letakkan `google-services.json` di `android/app/`.
3. Salin [contoh konfigurasi signing](../android/key.properties.example) ke `android/key.properties` dan gunakan keystore release yang sesuai. Simpan kunci privat, kata sandi, dan secret backend di luar Git.
4. Dari direktori proyek, jalankan:

```powershell
flutter pub get
flutter build apk --release --dart-define-from-file=config/supabase.local.json
```

Hasil build tersedia di `build/app/outputs/flutter-apk/app-release.apk`. Gunakan `apksigner verify --verbose --print-certs` dari Android SDK Build Tools untuk verifikasi tanda tangan.
