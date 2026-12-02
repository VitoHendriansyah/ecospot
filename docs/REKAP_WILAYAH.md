# Rekap wilayah dan waktu respons admin

Pembaruan 2 Desember 2026. **Admin → Statistik** langsung menampilkan rekap kota, kecamatan, dan kelurahan. Hanya admin dengan cakupan kota atau kecamatan yang dapat memakainya. Pilihan wilayah dan angka berasal dari RPC, bukan dari penghitungan laporan pada perangkat.

## Susunan tampilan

- **Filter rekap:** tingkat, wilayah yang sesuai tingkat, periode, lalu tahun jika diperlukan. Bagian ini dapat ditutup untuk memberi ruang pada hasil. Pilihan tunggal wilayah tetap terlihat tetapi tidak perlu dibuka.
- **Ringkasan** (awal): jumlah laporan dan rincian status pada wilayah/periode terpilih, serta satu tombol **Ekspor CSV sesuai filter**. Tabel lebar yang hanya mengulang satu wilayah tidak ditampilkan.
- **Tren:** perbandingan antar tahun dan rincian Januari–Desember saat periode Per tahun dipilih.
- **Waktu respons:** empat ukuran durasi beserta rata-rata/median/n, laporan pernah diteruskan, serta antrean lebih dari 48 jam. Definisi tetap tersedia melalui ikon info.

Statistik lama per jenis sampah, total yang berulang, tombol pembuka halaman rekap, dan tombol ekspor lama dihapus dari antarmuka. Pergantian bagian tidak mengubah filter atau meminta data ulang. Tombol muat ulang rekap dan tarik-segarkan tetap tersedia. Revisi tampilan ini tidak memerlukan migrasi atau perubahan data.

## Pemasangan Supabase

Fondasi wilayah, impor referensi, dan migrasi verifikator/routing sebelumnya harus sudah selesai. Di **SQL Editor → query baru**, jalankan seluruh isi:

`supabase/migrations/20261125000000_region_recap.sql`

Jalankan satu kali. Migrasi ini membuat:

- `report_period_bounds(period,year,now)`: batas kalender WIB bersama dengan awal inklusif dan akhir eksklusif.
- `admin_region_recap(wilayah,level,period,year)`: agregat read-only yang memeriksa peran, cakupan, dan RLS pemanggil.
- Indeks wilayah/waktu laporan dan laporan/status/waktu log.

Tidak perlu mengulang impor wilayah, mengganti secret, atau deploy ulang `send-push`. Tidak ada penambahan kolom pada laporan, perubahan status, atau penulisan log/notifikasi oleh RPC rekap. Migrasi menyertakan reload schema API. Jika SQL gagal, selesaikan error sebelum memakai dashboard baru.

Setelah migrasi sukses, build dan pasang pembaruan menggunakan konfigurasi serta keystore yang sama:

```powershell
cd "C:\Semester 5\PPB\PROJECT ECOSPOT\ecospot"
flutter build apk --release --dart-define-from-file=config/supabase.local.json
```

## Aturan pembacaan

### Wilayah dan status

- Rekap kota/kecamatan/kelurahan mencakup laporan tepat pada wilayah terpilih dan semua turunannya. Satu laporan dihitung sekali. RT/RW bukan pilihan tingkat rekap.
- Wilayah dan status yang digunakan adalah **wilayah serta status saat ini**, bukan rekonstruksi keadaan pada akhir tahun. Perpindahan wilayah dapat mengubah kelompok laporan lama.
- Laporan yang masih diketahui sampai kecamatan termasuk total kecamatan/kota. Pada rincian kelurahan, laporan itu masuk **Belum ditentukan kelurahan**; tidak dibagi ke seluruh kelurahan.
- Laporan lama `wilayah_id NULL` tidak termasuk total, tahun, grafik, atau durasi wilayah. Admin kota dapat memperoleh peringatan jumlah laporan lama yang masih dapat dibacanya melalui RLS, terpisah dan tidak dijumlahkan ke total. Admin kecamatan tidak mendapat akses global ke laporan tanpa wilayah.
- Ditolak ikut dihitung hanya jika admin berwenang membacanya. Admin kecamatan A tidak dapat memilih kota induk atau kecamatan B melalui UI maupun RPC.

### Periode WIB dan kelompok laporan

Semua filter memakai **`reports.created_at`** dalam **Asia/Jakarta (WIB)**. Batas berasal dari database; aplikasi tidak menghitung batas memakai jam/zona perangkat. Akhir periode eksklusif (`created_at < akhir`).

| Pilihan | Rentang kalender WIB |
| --- | --- |
| Hari ini | Pukul 00.00 hari ini sampai sebelum 00.00 besok |
| 7 hari | Pukul 00.00 enam hari lalu sampai sebelum 00.00 besok; termasuk hari ini |
| 30 hari | Pukul 00.00 29 hari lalu sampai sebelum 00.00 besok; termasuk hari ini |
| Per tahun | 1 Januari 00.00 tahun terpilih sampai sebelum 1 Januari tahun berikutnya |
| Semua | Tanpa batas waktu pembuatan |

Pilihan tahun hanya berisi tahun WIB yang benar-benar memiliki laporan dalam wilayah terpilih, terbaru sebagai default. Wilayah tanpa laporan tidak mendapat pilihan tahun buatan. Contoh: 31 Desember 2024 23.30 WIB (`2024-12-31T16:30Z`) tetap tahun 2024; 1 Januari 2025 00.30 WIB (`2024-12-31T17:30Z`) masuk tahun 2025.

Jika tahun yang sebelumnya dipilih sudah tidak memiliki laporan karena data dipindahkan/dihapus sebelum refresh selesai, server memilih ulang tahun terbaru yang masih tersedia (atau tanpa tahun jika kosong). UI mengikuti pilihan kanonis dari server, sehingga tidak mempertahankan tahun tanpa data.

Semua total periode, rincian wilayah, durasi, dan jumlah laporan pernah diteruskan memakai **laporan yang dibuat dalam periode tersebut**. Laporan Desember yang selesai pada Januari tetap masuk kelompok Desember/tahun pembuatannya.

Grafik perbandingan tahun memakai seluruh tahun dengan data pada wilayah terpilih, **tidak mengikuti filter periode**. Batang dibagi menurut status saat ini. Saat memilih Per tahun, rincian Januari–Desember mengikuti tahun terpilih. Bulan/baris tanpa laporan ditandai Belum ada data.

### Durasi dan indikator

Database mengambil catatan pertama untuk setiap tahap di `status_logs`. Pasangan log yang belum lengkap atau memiliki waktu akhir lebih awal daripada awal tidak dihitung. Tidak menyimpulkan tahap dari status saat ini atau mengisi timestamp dari kolom lain. Catatan pada waktu yang sama menghasilkan durasi nol yang sah.

| Ukuran | Pasangan waktu yang digunakan |
| --- | --- |
| Dibuat → diverifikasi | Log Baru → Diverifikasi |
| Diverifikasi → mulai diproses | Log Diverifikasi → Diproses |
| Mulai diproses → selesai | Log Diproses → Selesai |
| Dibuat → selesai | Log Baru → Selesai |

Setiap ukuran menampilkan rata-rata, median, dan jumlah laporan yang benar-benar dihitung (`n`). `n` dapat berbeda antarukuran. Jika `n=0`, rata-rata/median bernilai NULL dan ditampilkan Belum ada data, bukan durasi nol. Durasi yang melewati akhir periode tetap dihitung bila laporan dibuat di periode terpilih.

- **Pernah diteruskan:** jumlah laporan unik dalam kelompok periode terpilih yang memiliki setidaknya satu routing log `aksi=teruskan`. Penerusan berulang pada laporan yang sama dihitung satu, pemindahan saja tidak dihitung.
- **Menunggu verifikasi >2 hari:** laporan saat ini Baru yang dibuat lebih dari **48 jam** lalu, dalam wilayah terpilih. Angka ini memakai **semua periode**, terlepas dari filter tanggal. Tepat 48 jam belum termasuk.
- Angka rekap adalah snapshot pada waktu pembacaan. Tombol refresh membaca ulang; pembacaan tidak mengirim notifikasi.

Halaman Statistik menyediakan satu **Ekspor CSV sesuai filter**, berisi daftar laporan kota/kecamatan/kelurahan yang dipilih pada periode pembuatan terpilih. Pilih Tingkat rekap dahulu; Wilayah rekap hanya berisi wilayah pada tingkat itu dalam cakupan akun. Pergantian tingkat memilih induk yang sesuai atau wilayah pertama yang tersedia dan memperbarui pilihan tahun.

CSV terfilter mempertahankan sembilan kolom laporan, dengan tanggal dalam ISO WIB `+07:00`, lalu menambahkan `wilayah_rekap,tingkat_rekap,periode,awal_wib_inklusif,akhir_wib_eksklusif`. Keterangan wilayah dan rentang tetap terbaca meskipun berkas diganti namanya. Semua memakai rentang server yang sama dengan dashboard. Perubahan batas periode/tahun selama ekspor ditolak dengan permintaan muat ulang, bukan diam-diam mengekspor rentang lain. Data terbaru dibaca saat ekspor; perubahan laporan yang terjadi sejak pembacaan dashboard dapat mengubah isi CSV. Nama yang berpotensi menjadi rumus spreadsheet dinetralkan. Semua halaman data harus berhasil diambil sebelum pilihan berbagi dibuka; ekspor ganda dan perubahan filter dikunci selama proses.

**Migrasi revisi ekspor:** setelah migrasi rekap `20261125000000_region_recap.sql`, jalankan seluruh isi `supabase/migrations/20261125000001_region_export.sql` satu kali melalui SQL Editor. Migrasi menambah RPC read-only `admin_region_reports` dengan RLS/cakupan dan batas WIB yang sama. Tidak perlu mengulang migrasi rekap, impor wilayah, atau deploy push jika sudah selesai. Setelah sukses, pasang APK terbaru.

## Checklist manual setelah server dan APK diperbarui

| Pemeriksaan | Hasil yang diharapkan |
| --- | --- |
| Admin kota memilih kota, kecamatan, kelurahan | Pilihan dalam cakupan, total induk tidak menjumlahkan ulang baris anak |
| Admin kecamatan A | Tidak dapat memilih kota/B atau melihat angka B |
| Per tahun | Dropdown hanya tahun dengan laporan pada wilayah itu, terbaru terpilih |
| Ganti wilayah | Pilihan tahun diperbarui; tahun lama yang tidak tersedia tidak dipertahankan |
| Hari ini / 7 hari / 30 hari | Rentang WIB terlihat dan mengikuti aturan kalender di atas |
| Laporan dibuat Desember, selesai Januari | Durasi tetap masuk tahun Desember saat memilih tahun pembuatannya |
| Tahun dan bulan kosong | Belum ada data; tidak ada durasi 0 palsu |
| Beberapa penerusan untuk satu laporan | Indikator pernah diteruskan bertambah satu |
| Laporan Baru >48 jam lalu di luar periode | Tetap masuk indikator menunggu, yang berlabel semua periode |
| Rincian kelurahan saat ada laporan diteruskan | Kelompok Belum ditentukan kelurahan terlihat dan total tetap konsisten |
| Mode terang/gelap, layar kecil | Filter, ringkasan, pilihan bagian, legenda, angka, grafik dan dialog info terbaca tanpa overflow |
| Buka tab Statistik | Langsung rekap wilayah; tidak ada statistik lama atau tombol menuju halaman rekap lain |
| Beralih Ringkasan/Tren/Waktu respons | Filter tetap sama; setiap bagian hanya menampilkan informasi terkait |

Hasil aktual dan pengiriman FCM nyata tidak diklaim dari tes lokal. Pengujian otomatis SQL memakai PostgreSQL/PostGIS lokal dengan fixture Auth/Storage/Vault/pg_net; tidak menerapkan migrasi ke Supabase hosted.

## Hasil pemeriksaan otomatis, 25 November 2026

| Pemeriksaan | Hasil |
| --- | --- |
| `flutter analyze --no-pub` | Tidak ada issue |
| `flutter test --no-pub --reporter expanded` | 369 tes lulus |
| Harness migrasi PostgreSQL/PostGIS `supabase/tests/migration_test.mjs` | 164 pemeriksaan lulus |
| `node supabase/tests/send_push_test.mjs` | 20 tes lulus |
| `node --test scripts/import-wilayah.test.mjs` | 3 tes lulus |

Regresi SQL lama berjalan sebelum aturan cakupan baru, kemudian dilanjutkan tes migrasi routing dan rekap. Fixture historis rekap dibuat hanya dalam transaksi database lokal yang dibatalkan setelah tes; tidak membuat akun/laporan contoh di Supabase hosted. Tes Flutter juga memeriksa respons kedaluwarsa, pencabutan cakupan saat halaman terbuka, menu Statistik → rekap, dan ekspor CSV lama yang tetap bekerja.

### Pemeriksaan revisi tampilan, 2 Desember 2026

`flutter analyze --no-pub` bersih dan seluruh **371 tes Flutter lulus**. Pemeriksaan mencakup integrasi langsung tab Statistik, hilangnya tampilan lama, pilihan tingkat/wilayah yang sesuai cakupan, filter/tahun yang bertahan saat berpindah bagian, CSV sesuai pilihan, serta layar kecil dalam tema terang dan gelap. Pratinjau widget juga diperiksa secara visual. Ini pemeriksaan lokal; pengujian manual pada APK di HP masih perlu dilakukan setelah pembaruan dipasang.

## Berkas utama

- Migrasi `supabase/migrations/20261125000000_region_recap.sql`.
- Model `lib/models/region_recap.dart`, kontrak `lib/services/region_recap_service.dart`, integrasi `supabase_service.dart`/`scoped_messages.dart`/`main.dart`.
- `lib/providers/region_recap_provider.dart`, `lib/screens/admin/region_recap_screen.dart`, `lib/widgets/region_recap_charts.dart`, dan integrasi langsung pada `lib/screens/admin/stats_screen.dart`.
- Tes `test/region_recap_service_test.dart`, `test/region_recap_screen_test.dart`, `test/region_recap_navigation_test.dart`, `supabase/tests/region_recap_checks.mjs`, dan harness migrasi.
- Panduan ini dan catatan pembaruan `docs/REVISI_WILAYAH.md`.
