# Rilis EcoSpot 0.1.4

| Informasi | Nilai |
| --- | --- |
| Versi dan build | 0.1.4, build 5 |
| Paket Android | `com.ecospot.ecospot` |
| Android minimum | Android 8.0 (API 26) |
| Target APK | API 36 |
| Berkas distribusi | `EcoSpot.apk` |
| Paket ZIP | `EcoSpot-0.1.4-build5-20261221.zip` |
| Tanggal paket distribusi | 21 Desember 2026 |

## Ringkasan rilis

- Guest Mode dapat diakses dari halaman login melalui tombol Lanjut sebagai Guest.
- Guest dapat melihat peta, detail laporan publik, dan statistik kota, kecamatan, serta kelurahan tanpa akun. Identitas akun disembunyikan dari data publik.
- Profil Guest menyediakan pilihan masuk, daftar, tema, dan kebijakan data. Pelaporan, dukungan, dan komentar memerlukan autentikasi.
- Statistik publik menampilkan jumlah per status, tren tahunan dan bulanan, serta rata-rata penyelesaian. Ekspor CSV tersedia bagi admin sesuai cakupan.
- Verifikasi, penugasan, riwayat, notifikasi, draf offline, dan rekap admin tetap tersedia sesuai peran.
- Tampilan tombol Masuk dan Daftar di Profil Guest telah dirapikan dan ikon mata di tombol Lanjut sebagai Guest dihapus.

## Pemasangan

1. Gunakan `EcoSpot.apk` dari paket distribusi tim.
2. Buka APK di perangkat Android. Beri izin pemasangan dari aplikasi pembuka file jika diminta, lalu pilih **Instal** atau **Perbarui**.
3. Buka EcoSpot, masuk dengan akun atau pilih **Lanjut sebagai Guest**.
4. Gunakan panduan dan checklist uji manual dalam ZIP untuk pengujian build ini.

APK telah diverifikasi menggunakan apksigner (skema v2 valid). ID paket dan sertifikat signing sama dengan build 4. APK berukuran 61568739 byte dengan SHA-256 berikut.

```text
eb4ec3a80d22aef00f476a7ad10de7892577920252d9ecdfeb126b7563f47948
```

Pengujian otomatis Guest Mode mencakup 374 tes Flutter, 168 pemeriksaan SQL lokal, dan 2 tes proxy foto yang lulus pada implementasi awal. Revisi tampilan berikutnya lulus analisis Flutter dan 3 tes Guest Mode. Pengujian manual APK 0.1.4 build 5 pada perangkat perlu dicatat dalam checklist distribusi.

## Build dari kode sumber

1. Siapkan Flutter stable, Android SDK, dan konfigurasi Supabase. Terapkan migrasi di [supabase/migrations](../supabase/migrations) sesuai urutan nama berkas. Guest Mode memerlukan [migrasi Guest Mode](../supabase/migrations/20261218000000_guest_mode.sql) serta Edge Function [guest-photo](../supabase/functions/guest-photo).
2. Salin [contoh konfigurasi Supabase](../config/supabase.example.json) ke `config/supabase.local.json`. Isi URL proyek dan kunci publik. Jika memakai login Google, siapkan OAuth dan SHA-1 sertifikat release pada konfigurasi Firebase/Google, lalu letakkan `google-services.json` di `android/app/`.
3. Salin [contoh konfigurasi signing](../android/key.properties.example) ke `android/key.properties` dan gunakan keystore release yang sesuai. Simpan kunci privat, kata sandi, dan secret backend di luar Git.
4. Dari direktori proyek, jalankan perintah berikut.

```powershell
flutter pub get
flutter build apk --release --dart-define-from-file=config/supabase.local.json
```

Hasil build tersedia di `build/app/outputs/flutter-apk/app-release.apk`. Gunakan `apksigner verify --verbose --print-certs` dari Android SDK Build Tools untuk verifikasi tanda tangan.
