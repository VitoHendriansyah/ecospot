# Paket rilis EcoSpot 0.1.1 (build 2)

Tanggal paket: 15 November 2026. Identitas aplikasi tetap EcoSpot; nama proyek/pubspec tetap ecospot dan ID Android tetap com.ecospot.ecospot. Nomor versi naik dari 0.1.0+1 ke 0.1.1+2 agar pembaruan dapat dibedakan. Tidak ada perubahan alur atau logika aplikasi pada pekerjaan pengemasan ini.

## Lokasi hasil

- Paket baru: `C:\Semester 5\PPB\PROJECT ECOSPOT\Distribusi\Rilis_2026-11-15_0.1.1_build2\EcoSpot.zip`.
- APK di folder yang sama: `EcoSpot.apk`.
- Panduan enam halaman: `Panduan_dan_Ketentuan_EcoSpot.pdf` dan sumber `PANDUAN_DAN_KETENTUAN_PEMAKAIAN.md`.
- Daftar prioritas: `YANG_PERLU_DITES.md`.
- Lembar 70 kasus: `PENGUJIAN_BLACKBOX.md`; empat kolom hasil manual tetap kosong.
- Checklist 10 percobaan dua sesi: `CHECKLIST_REALTIME.md`.
- Metadata: `INFO_RILIS.md`, `MANIFEST_RILIS.json`, `SHA256SUMS.txt`, serta checksum ZIP terpisah `EcoSpot.zip.sha256.txt`.
- `Referensi/` memuat PRD dan dokumen fitur P2 agar tautan lembar pengujian tetap dapat dibuka secara lokal.

ZIP hanya berisi APK dan dokumentasi terkait, tanpa akun/sandi, keystore, key.properties, file konfigurasi lokal atau secret server. APK menggunakan konfigurasi public/publishable Supabase dan Firebase Android yang diperlukan untuk aplikasi; itu berbeda dari membagikan kredensial server/keystore.

## Paket lama dipertahankan

Kedua berkas root Distribusi tidak ditimpa:

| Berkas lama | SHA-256 |
| --- | --- |
| Distribusi/EcoSpot.apk (27 Oktober) | `067da104e329de3eadbc0020dae7d7e8e7cd0e8bb7f984550694142fa4b3d169` |
| Distribusi/Panduan_Penggunaan_EcoSpot.pdf (28 Oktober) | `68b638c9cabb1cf142462fd950426ce78ed4f6ce29e06601c14fdea5905e822e` |

Build APK yang ada tepat sebelum build baru juga disalin dan diverifikasi pada `Distribusi/Arsip_2026-11-15_sebelum_0.1.1_build2/EcoSpot.apk`; hash `fcfd38ea687038a308e8556d85d88ede104b0d49ec0204d5c4a795c53e7f61d3`. `ARSIP.json` mencatat identitasnya. Ini arsip pemasang, bukan cadangan database/draf pengguna.

## Identitas APK baru yang diverifikasi

| Atribut | Nilai |
| --- | --- |
| Nama berkas distribusi | EcoSpot.apk |
| Nama aplikasi | EcoSpot |
| Package Android | com.ecospot.ecospot |
| versionName / versionCode | 0.1.1 / 2 |
| minSdk / targetSdk | 26 / 36 |
| Ukuran APK | 60.948.483 byte (sekitar 58,1 MiB) |
| SHA-256 APK | `b12374b80cb2964e4c03c7ea50d5fda8ff9b7103358a8f562e3236f63ea89954` |
| SHA-256 sertifikat penandatangan | `49eaa684f36be9ebc27b4f87165f37236034b1de29df306c75213bf050c335ec` |
| SHA-1 sertifikat penandatangan | `563a12bbe480e69e499a8354ae091650aa9379c3` |

Sertifikat sama dengan release proyek sebelumnya. Gunakan kunci proyek yang sama untuk build selanjutnya; password/kunci tidak disertakan pada paket atau Git.

## Pemeriksaan pada pembuatan paket

- Build release berhasil: `flutter build apk --release --no-pub --dart-define-from-file=config/supabase.local.json`, assembleRelease 196,6 detik.
- `apksigner verify --print-certs` berhasil, exit0; `aapt dump badging` memastikan nama/package/versi/minSdk.
- `flutter analyze --no-pub`: bersih, exit0.
- `flutter test --no-pub --reporter expanded`: seluruh 304 tes lulus, exit0.
- PDF enam halaman dirender dan diperiksa visual; tidak ada konten terpotong atau tumpang tindih yang ditemukan.
- Pembentukan paket memverifikasi hash salinan APK, checksum payload/ZIP, integritas seluruh entri ZIP, dan hash berkas lama agar tidak berubah.

Build masih menampilkan peringatan Java native access dan kompatibilitas KGP plugin untuk versi Flutter mendatang; build saat ini berhasil. Tidak melakukan upgrade dependency/Flutter pada pekerjaan ini.

**Status manual:** APK baru ini belum dipasang atau diuji manual pada HP dalam pekerjaan pengemasan. Tes lokal/build berhasil tidak berarti semua 70 kasus manual lulus. Tidak mengisi Hasil aktual, Status, Tanggal uji, atau Penguji pada lembar black-box.

## Yang perlu dilakukan pemilik/penguji

1. Buka panduan PDF; pasang EcoSpot.apk baru sebagai pembaruan release lama. Tidak perlu uninstall. Jika tanda tangan tidak cocok, hentikan dan amankan draf; jangan hapus data otomatis.
2. Catat identitas APK/perangkat pada [lembar pengujian](PENGUJIAN_BLACKBOX.md), lalu jalankan daftar utama pada [panduan](PANDUAN_DAN_KETENTUAN_PEMAKAIAN.md), semua 70 kasus, dan [checklist Realtime](REALTIME.md).
3. Jalankan alur tiga akun, Ditolak/RLS, offline, push, tema, radius, poin/lencana, statistik, CSV dan logout. Kasus database dilengkapi request API manual memakai JWT akun uji, bukan service_role/SQL Editor.
4. Perhatikan konflik BB-029: PRD mengizinkan petugas membaca laporan umum non-Ditolak, tetapi hanya mengubah tugasnya. Build ini mempertahankan aturan tersebut. Sepakati aturan sebelum menilai kasus penolakan baca laporan bukan tugas.
5. Bila hasil sesuai, bagikan EcoSpot.zip atau EcoSpot.apk bersama PDF panduan dari folder rilis baru, bukan salinan lama di root Distribusi. Jangan sertakan akun admin atau sandi.

Backend tetap proyek Supabase/Firebase yang sama; paket ini tidak menjalankan migrasi, mereset akun/laporan, atau membuat backend terpisah. Jika migrasi fitur P2/Realtime belum diterapkan, ikuti dokumen fitur terkait; jangan menjalankan ulang migrasi yang sudah diterapkan tanpa pemeriksaan.
