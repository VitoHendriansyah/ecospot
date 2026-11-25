# Verifikator dan routing wilayah

Implementasi 24 November 2026. Cakupan sampai kelurahan, memakai tabel wilayah dan closure yang sudah diimpor. Tidak menambah RT/RW, tidak menggambar ulang poligon, dan tidak mengubah grafik status laporan.

## Perilaku yang diterapkan

| Peran | Kewenangan |
| --- | --- |
| Warga | Membuat laporan, membaca laporan umum non-Ditolak dan laporan Ditolak miliknya; alur lama tetap |
| Verifikator | Satu kelurahan; membaca laporan dalam kelurahannya dan memeriksa laporan Baru; tidak dapat membaca atau mengubah laporan kelurahan lain melalui API |
| Admin kecamatan | Membaca laporan/rekap dalam kecamatannya, menangani laporan yang diteruskan, memindahkan ke kelurahan dalam cakupannya atau memverifikasi sendiri; menugaskan petugas yang memenuhi cakupan |
| Admin kota | Mencakup kota dan seluruh keturunannya; cadangan verifikasi dan penugasan, pengelolaan akun dalam kota; dapat memindahkan laporan antar-kecamatan di kotanya |
| Petugas | Daftar tugas hanya assigned_to dirinya dan berada dalam cakupan layanannya. Akses baca peta umum non-Ditolak yang sudah ada dipertahankan; bisa membaca laporan umum tidak berarti bisa menanganinya |

Aturan verifikator mengikuti permintaan terbaru: akses baca lintas kelurahan ditolak, lebih ketat daripada catatan peta umum bagi verifikator pada rancangan awal. Metadata foto, komentar, dukungan dan linimasa mengikuti hak baca laporan. Laporan Baru tetap tampil bagi pembaca yang berwenang. Ditolak tidak tampil di peta.

Admin yang sudah memiliki cakupan kota tidak diubah oleh migrasi. Tidak membuat akun atau memberikan cakupan kota kepada semua admin secara otomatis. Peran admin kota dan admin kecamatan sama-sama bernilai `admin`; perbedaannya berada pada `profiles.wilayah_id`.

## 1. Persiapan

- Fondasi wilayah sebelumnya harus sudah terpasang: migrasi `20261124000000_wilayah.sql`, `20261124000001_report_wilayah_submission.sql`, serta impor 1 kota/4 kecamatan/18 kelurahan.
- Admin utama sudah mempunyai cakupan kota `21.72`.
- Simpan cadangan database dan lakukan pembaruan saat tidak sedang menguji pengiriman/perubahan laporan. Jangan menghapus akun atau laporan untuk memasang fitur ini.
- Paket aplikasi lama belum mengenal peran verifikator. Perbarui aplikasi akun yang akan dijadikan verifikator sebelum mengganti perannya.

## 2. Urutan pemasangan server

### A. Tambah enum, jalankan sendiri

Di Supabase SQL Editor, jalankan seluruh isi:

`supabase/migrations/20261124000002_verifikator_role.sql`

Tunggu sukses sebelum langkah berikutnya. **Jangan menggabungkan migrasi enum dan migrasi berikutnya dalam satu Run/transaksi**, karena nilai enum baru harus sudah commit sebelum digunakan.

### B. Perbarui Edge Function send-push

Dari terminal Laragon/terminal yang memiliki Node.js, masuk ke proyek dan jalankan:

```powershell
cd "C:\Semester 5\PPB\PROJECT ECOSPOT\ecospot"
npx.cmd supabase@latest functions deploy send-push --project-ref mghrhaoysaawonewuljh --use-api
```

Secret Firebase dan webhook yang sudah dipakai tetap digunakan; tidak perlu membuat key atau menaruh secret di aplikasi.

Urutan ini menonaktifkan perilaku lama yang menyiarkan laporan Baru ke seluruh admin sebelum aturan baru aktif. Pada jeda sebelum migrasi C selesai, notifikasi dapat gagal karena kolom/RPC baru belum tersedia; jangan menguji pengiriman pada jeda tersebut. Kegagalan push tidak membatalkan laporan atau perubahan status. Ini pembaruan terkoordinasi, bukan jaminan notifikasi tanpa jeda selama pemasangan.

### C. Pasang fungsi, RLS dan trigger

Di query SQL Editor yang baru, jalankan seluruh isi:

`supabase/migrations/20261124000003_scoped_workflow.sql`

Migrasi berjalan sebagai satu transaksi dan memuat pemberitahuan reload schema API. Tidak perlu mengulang impor wilayah. Jika SQL gagal, kirim errornya dan selesaikan sebelum memasang/menggunakan APK baru.

Migrasi ini:

- Menambah `routing_version`, `original_wilayah_id`, `wilayah_sumber` pada reports, serta tabel append-only `report_routing_logs` dengan RLS.
- Mengganti policy permisif lama, menambah helper cakupan berbasis closure dan memperbarui trigger status/profil/wilayah. Hak klien menulis kolom peran/cakupan/routing dicabut; tindakan istimewa melalui RPC yang memeriksa aktor dari sesi.
- Menyediakan `review_report`, `route_report`, `manage_scoped_user`, `scoped_users`, `eligible_officers`, `my_scoped_tasks` dan fungsi penerima push yang hanya dapat dieksekusi server/service_role.
- Mempertahankan data admin, laporan, status/tanggal, dan penugasan lama. Tidak mengasumsikan cakupan untuk akun operasional yang belum ditetapkan.
- Menambah publikasi Realtime untuk log routing dan invalidasi aman pada perubahan wilayah/peran/cakupan. Sinyal tidak memuat ID, lokasi atau isi laporan.
- Membetulkan kontrak retry transaksi laporan: dibandingkan dengan wilayah awal yang immutable, sehingga pengiriman ulang tidak membatalkan pemindahan admin atau membuat laporan/foto ganda.

## 3. Pasang aplikasi terbaru

Setelah ketiga langkah server selesai, buat APK terbaru:

```powershell
flutter build apk --release --dart-define-from-file=config/supabase.local.json
```

Pasang `build/app/outputs/flutter-apk/app-release.apk` sebagai pembaruan menggunakan keystore rilis yang sama. Jangan menghapus aplikasi untuk pembaruan; draf lokal tetap perlu dipertahankan.

Jangan menggunakan APK lama untuk mengelola peran baru. Login ulang sebagai admin bila metadata cakupan belum terlihat.

## 4. Siapkan akun dan cakupan

Tidak perlu membuat semua verifikator sekaligus. Untuk demo dapat dimulai dengan dua verifikator kelurahan, satu admin kecamatan, satu petugas kecamatan, warga, serta admin kota yang sudah ada.

Semua orang tetap mendaftar sebagai warga. Sebagai admin kota, buka **Pengguna → Atur peran dan cakupan**:

1. Jadikan akun pemeriksa A sebagai Verifikator, pilih satu kelurahan.
2. Jadikan akun pemeriksa B sebagai Verifikator, pilih kelurahan lain untuk menguji isolasi.
3. Jadikan akun pengelola kecamatan sebagai Admin, pilih kecamatannya.
4. Atur akun petugas dengan cakupan yang mencakup lokasi tugas. Untuk menguji penanganan laporan yang masih berada di tingkat kecamatan, pilih cakupan petugas pada kecamatan tersebut.

Contoh dari data yang tersedia: verifikator Kelurahan Tanjungpinang Barat dan Kemboja, admin Kecamatan Tanjungpinang Barat, serta petugas Kecamatan Tanjungpinang Barat. Nama yang sama pada tingkat berbeda dibedakan dengan label level di pemilihan dan Profil. Jangan menyamakan Kelurahan Tanjungpinang Timur dengan Kecamatan Tanjungpinang Timur; kelurahan itu tetap di Bukit Bestari.

Admin tidak dapat mengubah peran/cakupannya sendiri. Admin kecamatan tidak dapat memberi cakupan kota atau mengambil akun yang sudah berada di kecamatan lain. Peran dan cakupan disimpan bersamaan, dengan pemeriksaan nilai lama agar form yang kedaluwarsa tidak menimpa perubahan lain.

Akun admin lama tanpa cakupan hanya dapat disiapkan operator melalui SQL Editor. Petugas lama tanpa cakupan muncul bagi admin kota untuk dilengkapi. Perubahan peran/cakupan petugas yang akan membuat tugas aktif tidak sah ditolak; tetapkan dahulu wilayah laporan/tugas atau tangani pengalihan yang diperlukan. Akun tanpa cakupan bukan akun dengan akses global.

## 5. Penerusan dan penugasan

- Verifikator masuk ke tab **Verifikasi**, hanya antrean Baru di kelurahannya. Buka Detail untuk memeriksa foto, titik dan informasi wilayah.
- Verifikasi: status menjadi Diverifikasi; admin menugaskan petugas.
- Tolak: alasan wajib; status menjadi Ditolak. Sesudah sukses, verifikator tidak harus dapat membaca kembali laporan yang kini tersembunyi. Respons RPC cukup berupa keberhasilan, bukan baris laporan Ditolak.
- Teruskan “bukan wilayah saya”: alasan wajib; wilayah dinaikkan ke **kecamatan induk kelurahan verifikator**, status tetap Baru. Klien tidak bisa memilih kota atau induk yang tidak sah.
- Admin melihat tab **Diteruskan**. Ia dapat memindahkan ke kelurahan yang benar dalam cakupannya, atau memverifikasi sendiri tanpa persetujuan berjenjang tambahan. Jika diverifikasi pada tingkat kecamatan, kelurahan tetap belum ditentukan; bukan diisi secara acak.
- Penugasan tetap oleh admin, hanya saat Diverifikasi. Daftar pilihan petugas hanya yang berada dalam cakupan admin dan cakupan layanan petugasnya mencakup laporan. Petugas kelurahan tidak dapat menangani laporan yang masih berwilayah satu kecamatan; petugas kecamatan dapat menangani kelurahan-kelurahan anaknya.
- Mulai Tangani dan Selesai tetap milik petugas yang ditugaskan; Selesai memerlukan bukti sesudah. Kegagalan unggah tidak mengubah status.

Untuk mencegah putaran: satu kelurahan hanya dapat meneruskan laporan yang sama sekali, maksimal 3 penerusan dan 3 pemindahan per laporan. Tujuan yang sudah pernah meneruskan tidak dipilih kembali. Jika batas tercapai, admin memeriksa dan memverifikasi/menolak sendiri. Koreksi wilayah laporan yang sudah Diverifikasi/Diproses/Selesai tidak dibuka pada tahap ini.

RPC mengunci laporan, memeriksa versi, dan menyimpan log/perubahan dalam transaksi yang sama. Pengulangan request routing memakai request ID yang sama dan payload sama. Jika koneksi terputus, muat ulang hasil sebelum membuat tindakan baru; dialog retry mempertahankan isian dan request ID.

Linimasa menggabungkan status_logs dan report_routing_logs menurut waktu. Entri penerusan menampilkan asal, tujuan, alasan dan pemeriksa. Penerusan tidak membuat status Baru palsu berulang, tidak mengubah koordinat dan tidak menambah poin verifikasi.

## 6. Penerima notifikasi

| Peristiwa | Penerima |
| --- | --- |
| Laporan Baru pada kelurahan | Verifikator kelurahan itu saja |
| Tidak ada akun verifikator yang mencakup kelurahan | Admin kecamatan induknya |
| Laporan diteruskan ke kecamatan | Admin kecamatan tujuan |
| Admin memindahkan laporan ke kelurahan | Verifikator tujuan atau fallback admin kecamatan |
| Status berubah | Pelapor, seperti sebelumnya |
| Penugasan sah | Petugas yang ditugaskan dan cakupannya masih sesuai |

Tidak ada fallback otomatis ke admin kota. Jika belum ada verifikator maupun admin kecamatan, tidak ada penerima push untuk laporan Baru; laporan tetap tersimpan dan admin kota dapat memeriksa antreannya secara manual. Verifikator yang ada tetapi tidak mempunyai token FCM bukan berarti tidak ada verifikator: tidak menyiarkan ulang ke admin hanya karena token kosong/offline.

Penerima dihitung di database oleh fungsi khusus server, bukan ditentukan ID dari payload klien. Edge Function membaca ulang log, tujuan dan versi untuk melewati event routing kedaluwarsa. Tap notifikasi membaca ulang detail melalui RLS. Push tetap best effort dan memakai event ID stabil; bukan layanan pengiriman exactly-once.

## 7. Data lama dan batas privasi

- Laporan lama yang sudah berwilayah memakai cakupan itu; tidak direset atau diimpor ulang.
- Laporan NULL wilayah tidak dapat diverifikasi/ditugaskan sebelum wilayahnya ditetapkan. Admin kota dapat melihat NULL yang koordinatnya tercakup poligon kotanya untuk mengisi wilayah. NULL di luar seluruh poligon memerlukan penetapan oleh operator, bukan akses global semua admin.
- Update peran/cakupan memicu pembacaan profil dan antrean ulang. Saluran ditutup saat rute/akun dilepas atau aplikasi tidak aktif; tombol refresh manual tetap ada.
- Metadata foto/komentar/dukungan/log ikut RLS laporan, termasuk laporan yang berubah Ditolak atau diteruskan keluar cakupan.
- **Bucket report-photos tetap publik seperti sebelumnya.** RLS metadata tidak menutup URL berkas publik yang sudah diketahui. Pemindahan ke bucket private/signed URL belum termasuk; jangan mengklaim byte foto publik menjadi privat karena RLS laporan.

## 8. Checklist uji manual setelah server dan APK diperbarui

| Uji | Hasil diharapkan |
| --- | --- |
| Login verifikator A/B | Tab Verifikasi dan Profil menunjukkan kelurahan masing-masing |
| Warga mengirim laporan A | Hanya verifikator A melihat di antreannya; B tidak melihat laporan A pada daftar/detail/peta |
| Tolak/Teruskan tanpa alasan | Ditahan dengan pesan alasan wajib |
| Verifikator A meneruskan | Hilang dari antrean A, tetap Baru, masuk Diteruskan admin kecamatan; linimasa pelapor mencatat alasan dan tujuan |
| Admin memindahkan ke B | Masuk antrean B; A tetap tidak dapat membuka; status tetap Baru |
| Admin kecamatan memilih tujuan luar cakupan | Tidak tersedia di UI dan request API langsung ditolak |
| Admin memverifikasi sendiri pada kecamatan | Diverifikasi, kelurahan tetap belum ditentukan, dapat ditugaskan ke petugas kecamatan yang sah |
| Kelola pengguna: cakupan sendiri/luar wilayah | Ditolak; tidak ada perubahan parsial peran/cakupan |
| Petugas tugas sendiri dalam cakupan | Dapat Mulai Tangani dan Selesai dengan foto bukti |
| Petugas bukan tugasnya/di luar cakupan | Tidak masuk daftar tugas; perubahan status dan bukti ditolak server |
| Routing/status setelah koneksi terputus | Refresh menunjukkan hasil server; tidak ada log atau laporan ganda |
| Notifikasi dan tap | Penerima mengikuti tabel di atas, detail hanya terbuka bila masih berwenang |

Hasil aktual, tanggal dan penguji manual belum diisi. Tes lokal tidak menggantikan uji APK release, Supabase hosted, dan pengiriman FCM nyata.

## 9. Berkas utama

- Migrasi: `20261124000002_verifikator_role.sql`, `20261124000003_scoped_workflow.sql`.
- `lib/services/scoped_workflow_service.dart`, `scoped_messages.dart`, `supabase_service.dart`.
- `lib/screens/verifier/queue_screen.dart`; tab Diteruskan admin, Pengguna, Penugasan dan Profil yang sudah ada.
- Model profile/report/routing_log/report_detail; linimasa dan dialog review/routing/peran-cakupan.
- AuthGate/main/Realtime untuk routing peran dan pembaruan cakupan akun.
- `supabase/functions/send-push/handler.ts` dan tes notifikasinya.
- Tes SQL `routing_checks.mjs` dan migrasi; tes widget `verifier_screen_test.dart` dan layanan `scoped_workflow_service_test.dart`, beserta regresi kontrak API yang diperbarui.

Tidak ada perubahan pada sumber CSV/GeoJSON, koordinat laporan, keystore, konfigurasi rahasia atau paket dependensi.

## 10. Verifikasi otomatis pada 24 November 2026

| Pemeriksaan | Hasil lokal |
| --- | --- |
| `flutter analyze --no-pub` | Tidak ada issue |
| `flutter test --no-pub --reporter expanded` | 327 tes lulus |
| Harness migrasi PostgreSQL/PostGIS (`supabase/tests/migration_test.mjs`) | 150 pemeriksaan SQL lulus, termasuk upgrade data lama dan RLS routing |
| `node supabase/tests/send_push_test.mjs` | 20 tes lulus |
| `node --test scripts/import-wilayah.test.mjs` | 3 tes lulus |
| `deno check supabase/functions/send-push/index.ts` | Pemeriksaan tipe lulus |

Harness SQL menggunakan PGlite/PostGIS lokal dengan fixture Auth, Storage, pg_net dan Vault. Regresi migrasi terdahulu dijalankan sebelum pemasangan aturan cakupan baru, dilanjutkan uji preservasi data dan aturan baru. Tes push menggunakan respons layanan tiruan; tidak mengirim FCM nyata. Migrasi Supabase hosted, deployment Edge Function, pemasangan APK dan checklist manual bagian 8 belum dijalankan untuk perubahan ini.
