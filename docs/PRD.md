# PRD EcoSpot

**Versi dokumen: 2.1 · Diperbarui: 2 Desember 2026 · Platform utama: Android (Flutter).**

Dasar: PRD EcoSpot.pdf v1.0 (17 Oktober 2026), proposal PBL PPB UMRAH, keputusan pengguna selama pengembangan, serta [rancangan revisi wilayah](REVISI_WILAYAH.md). Dokumen ini menyelaraskan kebutuhan dengan implementasi wilayah dan revisi tampilan Statistik pada 2 Desember 2026. Versi dokumen tidak mengubah versi aplikasi.

Bagian 19 mencatat perubahan dari kebutuhan awal. Untuk aturan yang bertentangan, ketentuan terbaru di dokumen ini berlaku. Implementasi dalam repositori, penerapan migrasi pada Supabase hosted, pemasangan APK, dan kelulusan uji manual adalah bukti yang berbeda; dokumen ini tidak menganggap semuanya sudah selesai hanya karena kode tersedia. Berkas SQL di `supabase/migrations/` adalah sumber skema yang dapat dijalankan; tabel ringkasan di bawah bukan skrip untuk membuat ulang database.

## 1. Ringkasan Produk

EcoSpot memungkinkan warga melaporkan titik pembuangan sampah liar dengan foto, koordinat, jenis, volume, deskripsi, dan wilayah. Laporan tampil di peta, diperiksa verifikator kelurahan atau admin yang berwenang, ditugaskan oleh admin, ditangani petugas, dan dipantau sampai selesai dengan bukti foto.

Wilayah operasional yang telah disiapkan adalah **Kota Tanjungpinang → 4 kecamatan → 18 kelurahan**. Rekap wilayah, pembatasan kewenangan, dan routing memakai identitas wilayah yang sama. Cakupan saat ini berhenti di kelurahan; RT/RW belum dikerjakan.

## 2. Tujuan dan Indikator Keberhasilan

| Tujuan | Kriteria keberhasilan |
| --- | --- |
| Alur pelaporan terstruktur | Warga → pemeriksa → admin → petugas mencapai Baru → Diverifikasi → Diproses → Selesai tanpa mengedit status langsung di SQL Editor |
| Kewenangan wilayah | Verifikator A tidak membaca/mengubah laporan B; admin kecamatan A tidak memperoleh rekap atau akses operasional kecamatan B |
| Ketepatan wilayah | Form memanggil pencarian poligon, meminta pilihan manual jika perlu, dan selalu mengirim kelurahan yang valid |
| Transparansi | Waktu, durasi, alasan penolakan serta penerusan/pemindahan terlihat berdasarkan log yang benar-benar tersimpan |
| Ketahanan jaringan | Draf dan foto lokal tidak dihapus sebelum pengiriman berhasil; percobaan ulang tidak membuat laporan/foto ganda |
| Rekap konsisten | Setiap laporan dihitung sekali; periode dan tahun memakai WIB; ekspor terfilter memakai rentang server yang sama |
| Kesiapan rilis | APK release bertanda tangan dapat dipasang dan lolos pengujian manual pada perangkat; hasil pengujian dicatat berdasarkan bukti |

## 3. Pengguna dan Peran

Enum database `user_role` berisi **warga, petugas, admin, verifikator**. Identitas sesi berasal dari Supabase Auth; kewenangan berasal dari `profiles.peran` dan `profiles.wilayah_id`, bukan input peran saat registrasi.

| Peran | Cakupan akun | Hak dan navigasi utama |
| --- | --- | --- |
| Warga | Domisili opsional; bukan batas lokasi pelaporan | Peta, membuat laporan, dukungan, komentar, Riwayat/draf sendiri, Profil dan prestasi |
| Verifikator | Satu kelurahan | Tab Verifikasi: antrean Baru dalam kelurahannya, Verifikasi/Tolak/Teruskan; tidak menugaskan petugas |
| Admin | Satu kota atau kecamatan | Antrean, Penugasan, Ditolak, Diteruskan, Statistik/rekap, CSV dan Pengguna dalam cakupannya; boleh memverifikasi sebagai cadangan |
| Petugas | Wilayah layanan kota/kecamatan/kelurahan | Daftar tugas hanya `assigned_to` dirinya dan dalam cakupan; Mulai Tangani dan Selesai dengan bukti |

Admin kota dan admin kecamatan memakai **peran admin yang sama**, dibedakan oleh cakupan. Semua peran memakai satu layar Profil, yang menampilkan cakupan jika ada. Semua registrasi, termasuk Google, membuat Warga. Pengangkatan pemeriksa/admin/petugas dilakukan oleh admin berwenang; admin awal/cakupan admin lama yang belum terpetakan disiapkan operator terpercaya.

## 4. Ruang Lingkup dan Prioritas

| Kelompok | Status ruang lingkup |
| --- | --- |
| P0 | Auth email, peta/marker, foto/lokasi, laporan, detail/riwayat, verifikasi/tolak, penugasan, bukti penyelesaian dan RLS sudah dibuat |
| P1 | Google login, cluster, Cari alamat, filter status/jenis, duplikat 50 m, dukungan, komentar, FCM, draf Android, statistik, CSV, kelola pengguna sudah dibuat |
| P2 yang diaktifkan | Filter radius 1/3/5 km/Semua, tema Terang/Gelap/Ikuti sistem, poin dan lencana pelapor sudah dibuat; tidak lagi disebut fitur tertunda |
| Revisi wilayah | Referensi wilayah/poligon, verifikator, cakupan akun, penerusan/pemindahan, notifikasi wilayah, linimasa waktu, rekap WIB dan ekspor terfilter sudah dibuat sebagai kode/migrasi |

### Sengaja belum dikerjakan

- **RT/RW:** belum ada data, pilihan form, tingkat rekap, peran pemeriksa RT/RW, atau RLS khusus RT/RW. Desain tabel level dan closure memungkinkan penambahan keturunan kemudian, dengan data/config/UI yang disiapkan; ini bukan klaim RT/RW sudah didukung penuh.
- **Akun per tingkat:** belum ada paket akun institusional resmi untuk tiap kota/kecamatan/kelurahan/RT/RW, pembuatan akun otomatis per wilayah, atau dashboard/peran terpisah untuk setiap tingkat. Yang tersedia adalah akun biasa dengan empat peran dan satu cakupan; admin kota/kecamatan dapat ditetapkan manual melalui pengelolaan pengguna. Keputusan kebutuhan akun resmi per tingkat masih perlu disepakati.
- **Data resmi Bappelitbang:** belum diperoleh/diintegrasikan sebagai pengganti referensi indikatif. Validasi instansi, lisensi, pemutakhiran dan pengesahan batas resmi belum diklaim selesai.
- Koreksi wilayah setelah Diverifikasi/Diproses/Selesai; rekap berdasarkan wilayah/status pada tanggal historis; persetujuan berjenjang pada setiap tingkat; fallback push otomatis ke admin kota.
- Bucket foto private/signed URL, layanan sinkronisasi OS saat aplikasi dimatikan, proxy Nominatim/penyedia sendiri, pembatasan spam formal, serta uji beban/keamanan mendalam.
- iOS, panel admin web khusus, klasifikasi sampah dengan ML, integrasi operasional dinas dan pengangkutan fisik. Chrome dipakai untuk pengujian online, bukan bukti seluruh fitur native tersedia di web.

## 5. Keputusan Desain

1. **Peta:** laporan Baru langsung tampil bagi pembaca yang berwenang. Ditolak tidak tampil di peta umum. Warga/petugas dapat membaca laporan umum non-Ditolak; verifikator dan admin dibatasi cakupan pada API maupun peta.
2. **Ditolak:** tersedia di Riwayat pelapor dan tab Ditolak admin berwenang, dengan alasan dan log. Pemilik tetap harus lolos hak baca perannya; verifikator bukan pemilik tidak mendapat pengecualian baca Ditolak, dan operator tidak memperoleh akses lintas cakupan karena menjadi pelapor.
3. **Wilayah:** cakupan sampai kelurahan; satu tabel wilayah berinduk dan closure. Pencocokan memakai `kode_kemendagri`, bukan nama. Laporan memakai wilayah terkecil yang saat ini diketahui; profil memakai cakupan kewenangan.
4. **Penentuan wilayah:** `find_wilayah(lat,lng)` menggunakan `ST_Covers` dengan indeks GiST, tanpa Nominatim. Nol kandidat meminta pilihan manual; beberapa kandidat pada perbatasan tidak dipilih secara acak. Pilihan manual tidak menggeser koordinat atau mengesahkan batas.
5. **Verifikasi tunggal:** verifikator kelurahan atau admin dalam cakupannya dapat memverifikasi/tolak laporan Baru. Tidak ada kewajiban persetujuan ulang di kecamatan/kota. Admin tetap menugaskan petugas.
6. **Teruskan:** alasan wajib, wilayah naik ke kecamatan induk kelurahan verifikator, status tetap Baru. Admin memindahkan ke kelurahan yang benar dalam kewenangannya atau memverifikasi sendiri. Pemindahan tidak memalsukan kepastian kelurahan bila laporan masih diketahui sampai kecamatan.
7. **Batas putaran:** satu kelurahan hanya sekali meneruskan laporan yang sama; maksimal tiga penerusan dan tiga pemindahan per laporan. Tujuan yang pernah meneruskan tidak dipilih kembali. Setelah batas tercapai, admin mengambil keputusan verifikasi/tolak.
8. **Idempotensi:** routing memakai request ID, versi, dan kunci baris. Permintaan identik dapat diulang, payload berbeda dengan ID sama ditolak. `original_wilayah_id` menjaga retry pengiriman asli setelah laporan dipindahkan.
9. **Kelola akun:** peran dan cakupan disimpan atomik. Admin tidak mengubah peran/cakupannya sendiri atau mengelola akun/cakupan di luar kewenangannya. Perubahan yang membuat tugas aktif tidak sah ditolak. Cakupan kosong bukan akses global.
10. **Penugasan/status:** penugasan tidak mengubah Diverifikasi. Petugas yang ditugaskan dan sesuai cakupan melakukan Diproses lalu Selesai. Foto sesudah wajib lebih dahulu; kegagalan unggah tidak mengubah status. Trigger tetap menolak transisi lain.
11. **Notifikasi:** laporan Baru menuju verifikator kelurahannya; bila tidak ada akun verifikator, menuju admin kecamatan. Token verifikator kosong bukan alasan fallback. Tidak ada fallback otomatis ke admin kota. Status menuju pelapor, penugasan menuju petugas sah, routing menuju pemeriksa tujuan.
12. **Waktu:** Detail memakai satu linimasa untuk tahap, tanggal/jam, durasi, aktor, catatan dan perpindahan wilayah. Riwayat memakai ringkasan. Waktu tahap berasal dari `status_logs`; tahap tanpa log tampil menunggu. Durasi tidak dikarang bila pasangan waktu hilang/terbalik.
13. **Rekap:** wilayah dan status saat ini; periode menurut **`reports.created_at` dalam Asia/Jakarta (WIB)**. Laporan yang selesai di periode berikutnya tetap masuk kelompok waktu pembuatannya. Batas awal inklusif, akhir eksklusif, dihitung fungsi SQL bersama.
14. **Kalender:** Hari ini = 00.00 WIB–sebelum 00.00 besok; 7/30 hari mencakup hari ini dan 6/29 hari sebelumnya; Per tahun = 1 Januari–sebelum 1 Januari berikutnya; Semua tanpa batas. Dropdown tahun hanya tahun dengan laporan dalam wilayah terpilih, terbaru default. Tahun yang hilang setelah perubahan data dinormalisasi server ke terbaru atau kosong.
15. **Analitik:** rata-rata, median dan `n` untuk log Baru→Diverifikasi, Diverifikasi→Diproses, Diproses→Selesai, Baru→Selesai. Pakai catatan pertama tiap tahap dan pasangan tidak negatif. Pasangan belum lengkap dikecualikan per ukuran; `n=0` menghasilkan NULL, bukan durasi nol palsu. Durasi nol dari timestamp sama tetap sah.
16. **Indikator:** pernah diteruskan menghitung laporan unik dalam kelompok periode pembuatan. Menunggu verifikasi >2 hari menghitung Baru lebih dari **48 jam**, semua periode dalam wilayah terpilih; tepat 48 jam belum termasuk. Laporan NULL wilayah tidak masuk rekap, hanya peringatan migrasi terpisah bagi admin kota yang dapat membacanya.
17. **CSV:** Statistik menyediakan satu ekspor rekap terfilter yang menambah konteks wilayah/periode pada sembilan kolom laporan, memakai WIB dan filter server yang sama. Tombol ekspor lama tidak lagi ditampilkan. Bila batas/tahun berubah saat ekspor, minta refresh; tidak diam-diam mengekspor periode lain. CSV dibagikan lewat share_plus setelah seluruh halaman data berhasil dibaca.
18. **Fitur tetap:** duplikat 50 m adalah peringatan Dukung/Tetap kirim, bukan blokir. Foto laporan 1–3, sisi terpanjang ≤1280 px, kualitas sekitar 80. Deskripsi maksimal 300 karakter; komentar maksimal 500. Dukungan unik per pengguna dan hitungan melalui trigger.
19. **Enum sampah:** `rumah_tangga,plastik,konstruksi,organik,elektronik,lainnya`; volume `kecil,sedang,besar`. Warna status Baru merah, Diverifikasi biru, Diproses oranye, Selesai hijau. Marker laporan lingkaran bertengah koordinat; cluster tetap lebih besar dan bernomor.
20. **Pencarian alamat:** Cari/Enter, tanpa autocomplete; throttle klien ≤1 request/detik, tombol nonaktif selama request, User-Agent EcoSpot, cache sesi, limit lima. Nominatim hanya mencari alamat, bukan menetapkan wilayah administratif. Batas klien tidak menjamin batas trafik gabungan semua HP.
21. **P2 yang tetap berlaku:** tema Terang/Gelap/Ikuti sistem (default) disimpan lewat shared_preferences dan dimuat sebelum runApp. Prestasi hanya milik pemanggil dan ditampilkan bagi Warga: +10 sekali per laporan Diverifikasi/Diproses/Selesai, +5 tambahan saat Selesai, +1 tiap dukungan pengguna lain maksimal20 per laporan non-Ditolak (termasuk Baru); dukungan sendiri tidak dihitung. Lencana kumulatif 1/5/15 laporan terverifikasi adalah Pelapor Pertama/Pelapor Aktif/Penjaga Lingkungan. Radius peta memakai Semua atau 1/3/5 km dari GPS sah atau titik hasil pencarian, bukan fallback/kamera peta.

## 6. Tech Stack

| Lapisan | Teknologi |
| --- | --- |
| Aplikasi | Flutter/Dart, Material 3, provider |
| Backend | Supabase Auth, PostgreSQL/PostGIS, Storage, Realtime, Edge Functions |
| Peta/alamat | flutter_map, latlong2, flutter_map_marker_cluster, OSM; Nominatim via HTTP untuk Cari eksplisit |
| Lokasi/media | geolocator, image_picker, flutter_image_compress; flutter_svg untuk aset tombol |
| Lokal | sqflite, path_provider, connectivity_plus; shared_preferences untuk tema |
| Auth/push | supabase_flutter, google_sign_in + signInWithIdToken, firebase_core/firebase_messaging; FCM HTTP v1 dari server |
| CSV | csv dan share_plus; grafik rekap sederhana tanpa dependency grafik tambahan |

Konfigurasi aplikasi melalui `--dart-define-from-file=config/supabase.local.json`; kredensial server, service account, webhook secret dan keystore tidak masuk kode/aplikasi/Git. Publishable key bukan service-role key. Keystore rilis yang sama diperlukan untuk pembaruan APK.

## 7. Struktur Proyek dan Acuan Implementasi

- `lib/core/`: tema, konfigurasi, routing Auth/role/notifikasi, utilitas tanggal/durasi.
- `lib/models/`, `lib/providers/`, `lib/services/`: model wilayah/routing/rekap/draf, provider serta layanan Supabase dan perangkat.
- `lib/screens/`: auth, map, report, verifier, admin, officer, profile. Satu Profil untuk semua peran.
- `lib/widgets/`: marker, mini-map, linimasa, ringkasan waktu, grafik rekap, dialog routing dan peran/cakupan.
- `supabase/migrations/`: perubahan schema/grant/RLS/RPC/trigger versioned; `supabase/functions/send-push/`: push server.
- `scripts/import-wilayah.mjs`, `data/wilayah/`: impor serta referensi sumber; `supabase/tests/` dan `test/`: regresi SQL dan aplikasi.

Panduan rinci: [fondasi wilayah](WILAYAH_SETUP.md), [verifikator/routing](VERIFIKATOR_DAN_ROUTING.md), [rekap/CSV](REKAP_WILAYAH.md). Dokumen panduan menjelaskan urutan pemasangan; PRD ini tidak menginstruksikan menjalankan ulang migrasi lama.

## 8. Model Data

### 8.1 Tabel bisnis dan lokal

| Objek | Struktur dan aturan pokok |
| --- | --- |
| `profiles` | `id uuid` FK auth.users, `nama text`, `peran user_role` default Warga, `fcm_token text`, `created_at timestamptz`, `wilayah_id uuid` FK wilayah; admin/verifikator/petugas operasional harus mempunyai cakupan yang sah |
| `reports` | UUID; FK `reporter_id`, `verified_by`, `assigned_to`; `lokasi geography(Point,4326)`; alamat, jenis/volume enum, deskripsi, status, alasan_penolakan, support_count; created_at/verified_at/resolved_at/updated_at timestamptz; wilayah_id, original_wilayah_id, routing_version, wilayah_sumber |
| `report_photos` | UUID, report_id FK cascade, URL, tipe sebelum/sesudah, created_at |
| `report_supports` | UUID, report_id FK cascade, user_id FK, unique(report_id,user_id) |
| `comments` | UUID, report_id/user_id FK, isi 1–500 karakter, created_at |
| `status_logs` | UUID, report_id FK cascade, status enum, diubah_oleh FK, catatan, created_at; log tahap nyata, tidak digunakan untuk memalsukan status pada perpindahan |
| SQLite `drafts` v2 | id lokal autoincrement, lat/lng, jenis_sampah, volume, deskripsi, photo_paths JSON, created_at, sync_status, wilayah_id nullable; database/foto dipisahkan per UID |

Enum `report_status` tetap `baru,diverifikasi,diproses,selesai,ditolak`; `photo_type` tetap `sebelum,sesudah`. Tidak menambah kolom poin, rata-rata, median atau waktu mulai Diproses di reports. Poin dihitung saat dibaca; waktu Diproses diambil dari log.

### 8.2 Struktur wilayah dan audit

| Objek | Struktur/constraint yang diimplementasikan |
| --- | --- |
| `wilayah_levels` | level text PK, parent_level FK ke tabel yang sama, report_target boolean; konfigurasi kota→kecamatan→kelurahan, kelurahan sebagai tujuan laporan baru |
| `wilayah` | id UUID PK, nama tidak kosong, level FK, parent_id FK self, kode_kemendagri text unique, geometri geometry(MultiPolygon,4326) not null; bukan induk diri dan tidak boleh siklus/level induk salah |
| `wilayah_closure` | ancestor_id/descendant_id FK, depth≥0; PK pasangan, termasuk diri depth=0; lookup cakupan memakai relasi ini, bukan awalan nama |
| `reports.wilayah_id` | Wilayah terkecil yang diketahui sekarang; laporan baru kelurahan, setelah Teruskan dapat kecamatan; NULL hanya pengecualian lama |
| `reports.original_wilayah_id` | Wilayah awal untuk pemeriksaan retry pengiriman setelah routing, diatur server |
| `reports.routing_version` | Integer ≥0, bertambah per perpindahan, diatur server |
| `reports.wilayah_sumber` | Penanda server otomatis/manual/migrasi/diteruskan/koreksi_admin; membantu menjelaskan wilayah yang dipilih manual |
| `report_wilayah_logs` | UUID, report_id, wilayah_id, actor_id, created_at; audit pengisian wilayah laporan lama yang sebelumnya NULL |
| `report_routing_logs` | UUID, report_id, aksi teruskan/pindah, from/to_wilayah_id, verifier_wilayah_id, actor_id, alasan tidak kosong ≤1000, request_id, routing_version, snapshot from_nama/to_nama, created_at; unique(actor_id,request_id), unique(report_id,routing_version), penerusan unik per laporan/kelurahan |
| `realtime_revision` | Singleton id boolean dan revision bigint; sinyal invalidasi tanpa ID, lokasi, atau isi laporan |

Closure dipelihara trigger dengan penguncian saat perubahan pohon; indeks pasangan ancestor/descendant mendukung cek `is_within_scope(target,scope)`. Penambahan tingkat lebih dalam kelak memerlukan konfigurasi/data/UI, tetapi predicate cakupan tidak ditulis ulang menjadi policy per RT/RW. Referensi saat ini 23 node dan 63 pasangan closure. Geometri wilayah dan reports.lokasi memakai GiST; indeks wilayah/status/waktu, wilayah/waktu pembuatan, dan report_id/status/waktu log mendukung antrean serta analitik.

### 8.3 Fungsi dan trigger

| Fungsi/kelompok | Tanggung jawab |
| --- | --- |
| `handle_new_user`, `current_role`, `my_scope`, `in_my_scope`, `is_within_scope` | Registrasi aman serta pembacaan peran/cakupan tanpa policy rekursif; helper khusus tidak menjadi hak edit klien |
| `find_wilayah` | Validasi koordinat, pencarian poligon kelurahan dengan bbox/GiST dan ST_Covers; semua kandidat diurutkan kode |
| `create_report_with_photos` | Transaksi laporan+foto sebelum, ID pengiriman/foto stabil; memvalidasi wilayah dan retry terhadap wilayah awal |
| `protect_report_wilayah`, `set_report_wilayah`, audit wilayah | Penetapan wilayah baru/NULL serta pembatasan jalur perubahan; admin kota hanya mengisi NULL yang dapat dipastikan berada di kotanya; kasus di luar semua poligon memerlukan operator |
| `review_report`, `route_report` | Verifikasi/tolak dan routing terotorisasi; penguncian, alasan, versi, request idempoten, batas putaran serta log atomik |
| `manage_scoped_user`, `scoped_users`, `eligible_officers`, `my_scoped_tasks` | Edit peran/cakupan atomik, direktori aman tanpa token/email Auth, pilihan petugas dan tugas sesuai kewenangan |
| `enforce_status_transition`, `log_status_change`, `update_support_count`, perlindungan profil | Menegakkan transisi, bukti, field otomatis dan penugasan; mencatat status; hitungan dukungan; menolak eskalasi peran/cakupan langsung |
| `nearby_reports` | RPC tiga argumen untuk duplikat aktif 50 m; overload include_completed untuk radius peta yang dapat menyertakan Selesai, tetap tanpa Ditolak |
| `reporter_stats` | Poin/lencana pemanggil dari laporan/dukungan; tanpa kolom poin yang dapat ditulis klien |
| `report_push_recipients`, dispatch webhook/routing | Penerima dihitung server; helper token hanya service_role; pg_net/Vault dan FCM HTTP v1 tidak membatalkan transaksi laporan bila push gagal |
| `report_period_bounds`, `admin_region_recap` | Satu definisi batas kalender WIB; total/status/wilayah/tahun/bulan dan durasi read-only dengan RLS |
| `admin_region_reports` | Baris CSV terfilter melalui otorisasi dan batas server yang sama; expected bounds mendeteksi filter kedaluwarsa, bukan memberi kebebasan rentang di luar validasi |

### 8.4 Sumber dan status data wilayah

Provenans referensi yang digunakan: repositori **Alf-Anas/batas-administrasi-indonesia**, data **Juni 2023**. Berkas lokal `data/wilayah/wilayah_kelurahan_tanjungpinang.csv` memuat 18 kelurahan/kode/kecamatan; `data/wilayah/batas_kelurahan_tanjungpinang.geojson` memuat poligon 18 kelurahan dalam EPSG:4326. Data **indikatif**, bukan batas resmi yang disahkan pemerintah dan bukan data resmi Bappelitbang. Pencantuman sumber tidak berarti audit lisensi atau pengesahan instansi telah dilakukan.

Impor mencocokkan kode Kemendagri, melaporkan baris tidak cocok/duplikat, dan tidak mengarang nama/poligon. Kota berkode `21.72`, kecamatan `21.72.01` Tanjungpinang Barat (4 kelurahan), `21.72.02` Tanjungpinang Timur (5), `21.72.03` Tanjungpinang Kota (4), `21.72.04` Bukit Bestari (5). **Kelurahan Tanjungpinang Timur `21.72.04.1001` berada di Kecamatan Bukit Bestari**. Geometri kecamatan/kota dibentuk dengan ST_Union dari anak, bukan bounding box. Impor memeriksa validitas/SRID/jenis/kosong dan bersifat idempoten; perubahan topologi tidak boleh dilakukan diam-diam. Batas yang menyentuh/overlap dapat menghasilkan beberapa kandidat.

Migrasi wilayah berada pada `20261124000000`–`20261124000003`; rekap dan ekspor pada `20261125000000_region_recap.sql` serta `20261125000001_region_export.sql`. Enum verifikator harus commit terpisah sebelum migrasi workflow memakainya. Backfill koordinat laporan lama tersedia sebagai langkah opsional; hasil kosong/ambigu tetap perlu ditetapkan, tidak diisi acak. Akun admin kota yang sudah mempunyai cakupan sah dipertahankan, bukan direset atau semua admin otomatis dijadikan admin kota.

## 9. Aturan Akses (RLS dan Hak Kolom)

RLS diaktifkan pada tabel bisnis, referensi wilayah, audit, dan sinyal. RLS dibaca bersama grant kolom dan trigger: policy UPDATE tidak berarti semua kolom boleh ditulis. Klien tidak menulis log, closure, geometri, token akun lain, field otomatis atau kolom routing secara langsung.

| Tabel/endpoint | Baca | Tulis/aksi |
| --- | --- | --- |
| profiles | Metadata aman id/nama/peran/created_at/wilayah_id bagi login; bukan SELECT bebas fcm_token/email Auth. Direktori pengelolaan disaring RPC ke cakupan admin | Nama/token sendiri; peran/cakupan lewat RPC atomik admin, cek cakupan asal/tujuan, jenis level, versi nilai lama, larangan edit diri serta tugas aktif |
| reports: Warga/Petugas | Non-Ditolak umum serta milik sendiri yang Ditolak | Warga INSERT sebagai auth.uid(); petugas hanya status tugas sendiri dalam cakupan; tidak mengubah isi/penugasan |
| reports: Verifikator | Hanya dalam cakupan kelurahannya; Ditolak hanya jika pemilik dan masih dalam cakupan | Verifikasi/Tolak Baru; Teruskan via RPC, tanpa penugasan |
| reports: Admin | Hanya cakupan sendiri, termasuk Ditolak; NULL lama hanya pengecualian admin kota jika titik tercakup poligon kotanya | Review/penugasan/routing dalam kewenangan; NULL kota dapat diisi lewat jalur terotorisasi; tidak edit bebas laporan |
| report_photos | Metadata mengikuti laporan yang terbaca | Sebelum oleh pelapor; sesudah oleh petugas yang ditugaskan, dalam cakupan, saat Diproses |
| report_supports | Hanya pada laporan yang terbaca | Insert/delete dukungan sendiri pada laporan yang terbaca; unique per pengguna/laporan |
| comments | Hanya pada laporan yang terbaca | Insert sendiri; hapus sendiri atau admin berwenang, tetap memerlukan akses laporan |
| status_logs/report_routing_logs | Memerlukan akses laporan dan hubungan pelapor/petugas terkait/pemeriksa yang berwenang | Hanya trigger/RPC server; tidak INSERT/UPDATE/DELETE klien |
| report_wilayah_logs | Pelapor atau admin berwenang dengan akses laporan | Hanya audit server pengisian NULL |
| wilayah/levels/closure | Referensi read-only bagi login; membaca referensi bukan izin membaca laporan seluruh wilayah | Impor/pemeliharaan terpercaya, bukan klien |
| realtime_revision | Login hanya SELECT sinyal nomor | Hanya trigger; tidak memuat payload laporan tersembunyi |
| RPC rekap/CSV | Admin kota/kecamatan dengan scope sah; cek wilayah pilihan, RLS reports/log tetap berlaku | Read-only security invoker; nonadmin/anon atau wilayah di luar cakupan ditolak |
| Helper penerima push | Hanya server/service_role, bukan aplikasi pengguna | Digunakan oleh Edge Function bersecret untuk membaca penerima/token yang sah |

Bucket `report-photos` **tetap publik**. RLS metadata tidak membuat URL berkas publik yang sudah diketahui menjadi privat. Upload hanya login pada folder UID sendiri. Tidak mengklaim penghapusan metadata atau perubahan status langsung mencabut akses byte foto publik.

## 10. Alur Status dan Routing

```text
Baru --(verifikator/admin berwenang)--> Diverifikasi --(petugas ditugaskan)--> Diproses --(bukti sesudah)--> Selesai
  \--(Tolak + alasan)---------------> Ditolak

Baru di kelurahan --(Teruskan + alasan)--> Baru di kecamatan
Baru di kecamatan --(Pindah + alasan oleh admin)--> Baru di kelurahan tujuan
```

Routing mengubah wilayah dan menambah report_routing_logs, bukan menambah status Baru palsu atau poin verifikasi. Admin dapat memverifikasi pada tingkat kecamatan bila kelurahan belum dapat dipastikan. Penugasan mempertahankan Diverifikasi; foto gagal unggah mempertahankan status sebelumnya. Transisi ilegal melalui API langsung ditolak database, bukan hanya tombol disembunyikan.

## 11. Kebutuhan Fungsional dan Kriteria Penerimaan

### 11.1 Modul awal yang dipertahankan

ID KF-01–KF-17 dan UC-01–UC-21 tetap mengikuti proposal; ID tambahan di bagian 11.2 adalah perluasan PRD, bukan penomoran ulang proposal.

| Modul | Kebutuhan dan kriteria penerimaan yang berlaku |
| --- | --- |
| M1 Auth (KF-01; UC-01/02) | Daftar nama/email/sandi min 8; kesalahan jelas; Google native menukar ID token; peran Warga/Petugas/Admin/Verifikator membuka halaman yang sesuai; sesi persisten; Profil mengonfirmasi logout, membersihkan sesi dan token FCM terkait |
| M2 Peta (KF-03; UC-03/12) | OSM, atribusi/User-Agent, cluster, lingkaran status dan ringkasan; Cari eksplisit sesuai keputusan 20; filter status/jenis/radius dapat digabung; radius nonaktif bila tidak ada pusat GPS/hasil pencarian yang sah; fallback peta bukan bukti lokasi pengguna |
| M3 Laporan (KF-02/04; UC-04–07) | Foto 1–3, GPS/pin geser, enum jenis/volume, deskripsi≤300, foto/lokasi/kelurahan wajib; cek duplikat 50 m Dukung/Tetap kirim; unggah lalu transaksi laporan+foto, loading dan cegah kirim ganda; marker Baru tampil setelah sukses |
| M4 Draf (KF-09; UC-13) | Kegagalan jaringan menyimpan foto/path/wilayah lokal per UID; Riwayat menampilkan Menunggu kirim di atas laporan; sinkron saat aktif, jaringan kembali atau resume; hapus hanya setelah sukses; duplikat menahan draf untuk keputusan pengguna; draf lama tanpa wilayah meminta penetapan sebelum terkirim |
| M5 Pantau/interaksi (KF-05–07; UC-08–10) | Riwayat sendiri terbaru, Detail foto/mini-map/jenis/volume/deskripsi; satu linimasa waktu dan routing, alasan Ditolak, sebelum/sesudah berdampingan; satu dukungan per pengguna dengan pesan pada penekanan kedua, komentar≤500 |
| M6 Admin (KF-10–14; UC-14–18) | Baru/Diteruskan/Ditolak dan penugasan dalam scope; alasan wajib; status/log sesuai trigger; Statistik langsung menampilkan rekap wilayah/status dan CSV sesuai filter; pengelolaan peran/cakupan atomik tanpa edit diri/eskalasi |
| M7 Petugas (KF-15–17; UC-19–21) | Hanya tugas assigned_to sendiri dalam scope, filter status, Mulai Tangani dan Selesai wajib foto; gagal upload tidak mengubah status. Membaca laporan umum bukan tugasnya diperbolehkan, menanganinya ditolak |
| M8 Push (KF-08; UC-11) | Token diperbarui dan dibersihkan saat logout; penerima mengikuti keputusan 11; tap membaca ulang Detail lewat sesi/RLS; foreground, background dan terminated diuji terpisah; kegagalan push tidak menggagalkan laporan |
| P2/Realtime | ThemeProvider memuat preferensi sebelum runApp; prestasi Warga dari SQL: +10 per laporan terverifikasi, +5 saat selesai, dukungan orang lain max20, Ditolak0, lencana1/5/15; Realtime menginvalidasi peta/Detail/antrean/tugas, reconnect membaca snapshot, langganan dilepas saat layar tidak aktif dan refresh manual tetap |

### 11.2 Kebutuhan revisi wilayah

| ID / UC / modul | Kebutuhan | Kriteria penerimaan |
| --- | --- | --- |
| KF-18 / UC-22 / M9 | Referensi wilayah dan impor | 18 kode cocok tanpa duplikat, 4 kecamatan+1 kota terbentuk dari union; geometri invalid/baris tidak cocok dilaporkan; lookup interior/luar/batas benar; sumber indikatif dijelaskan |
| KF-19 / UC-23 / M9 | Form dan draf berwilayah | Perubahan lokasi memanggil find_wilayah dengan jeda; kecamatan/kelurahan terisi jika tunggal, dapat dikoreksi lewat dropdown; kosong/ambigu meminta manual; kelurahan wajib; Detail menunjukkan kecamatan/kelurahan atau Belum ditentukan; NULL lama hanya diisi oleh pihak sah |
| KF-20 / UC-24 / M10 | Antrean verifikator | Login menuju Verifikasi; hanya Baru di kelurahannya; Verifikasi/Tolak sah tercatat di status_logs; Tolak wajib alasan dan kehilangan hak baca setelah penolakan tidak dianggap gagal menulis |
| KF-21 / UC-25 / M10 | Teruskan/pindahkan | Teruskan wajib alasan, parent kecamatan sah, tetap Baru, log/tanggal tampak dan hilang dari antrean asal; admin melihat Diteruskan, memindahkan ke kelurahan benar dalam kewenangannya atau memverifikasi sendiri; request/versi/putaran dilindungi |
| KF-22 / UC-26 / M10 | Kelola peran, scope dan tugas | Admin menetapkan peran/cakupan sekaligus dalam kewenangan; verifier hanya kelurahan, admin kota/kecamatan; edit diri/di luar scope/tugas aktif tidak kompatibel ditolak; Profil menunjukkan cakupan; penugasan dan daftar tugas konsisten |
| KF-23 / UC-27 / M8 | Routing push dan Realtime | Laporan baru hanya verifikator tujuan atau fallback admin kecamatan jika akun verifikator tidak ada; bukan broadcast semua admin; perpindahan/scope memicu baca ulang, reconnect tidak mempertahankan data tak berwenang |
| KF-24 / UC-28 / M5 | Tanggal dan durasi laporan | Dilaporkan/Diverifikasi/Mulai diproses/Selesai memakai log nyata; tahap belum terjadi menunggu; durasi pasangan sah berbahasa ringkas; Detail satu linimasa tanpa ringkasan berulang, Riwayat ringkasan; routing memuat tanggal/asal/tujuan/alasan |
| KF-25 / UC-29 / M11 | Rekap wilayah | Total/status sesuai kota/kecamatan/kelurahan dalam scope; tidak menghitung ganda induk-anak; laporan kecamatan masuk Belum ditentukan kelurahan; NULL tidak dipaksakan ke kota; kosong menampilkan Belum ada data |
| KF-26 / UC-29 / M11 | Periode dan perbandingan | Hari ini/7/30/Per tahun/Semua memakai fungsi SQL WIB; tahun hanya yang ada datanya pada wilayah; grafik batang per tahun dibagi status dan rincian Januari–Desember; grafik tahun memakai semua tahun pada wilayah, dilabeli terpisah dari filter periode |
| KF-27 / UC-30 / M11 | Ukuran waktu/indikator | Empat ukuran SQL rata-rata/median/n mengikuti kelompok created_at; pasangan kosong/negatif dikecualikan, n0 bukan durasi0; penerusan unik mengikuti periode; menunggu >48 jam semua periode dilabeli jelas; ikon info menjelaskan tiap ukuran |
| KF-28 / UC-31 / M11 | CSV terfilter | Tombol pada Rekap mengekspor daftar laporan sesuai wilayah/level/periode; tanggal dan batas WIB, 14 kolom termasuk konteks; tahun/batas kedaluwarsa ditolak, seluruh halaman dibaca sebelum share, data kosong tidak menghasilkan CSV menyesatkan, filter/ekspor ganda dikunci, nama rawan rumus dinetralkan |
| KF-29 / UC-29/31 / M11 | Filter tingkat lalu wilayah | Tingkat rekap di atas Wilayah rekap; Kecamatan hanya daftar kecamatan, Kelurahan hanya kelurahan, Kota hanya kota yang sah; tingkat dapat dikembalikan ke induk dalam scope; penggantian wilayah/tingkat mereset pilihan tahun melalui server |

CSV terfilter: sembilan kolom lama `id,tanggal,jenis,volume,status,lat,lng,pelapor,petugas`, diikuti `wilayah_rekap,tingkat_rekap,periode,awal_wib_inklusif,akhir_wib_eksklusif`. Ekspor ini berisi daftar laporan, bukan mengekspor seluruh kartu analitik sebagai tabel lain. Data dibaca terbaru saat ekspor; dashboard yang belum di-refresh dapat berbeda akibat laporan baru/perubahan data.

## 12. Layar dan Navigasi

| Layar | Pemakai/alur |
| --- | --- |
| Login/Register | Email/Google; registrasi selalu Warga |
| Peta | Semua peran sesuai RLS; Cari, status/jenis/radius, legenda, cluster; FAB logo membuka laporan bagi Warga |
| Form laporan | Foto, GPS/pin, kecamatan→kelurahan, enum, deskripsi, dialog duplikat |
| Riwayat/Detail | Warga: draf di atas laporan dan ringkasan waktu; Detail berotorisasi: satu linimasa tahap/routing, foto, peta, alasan/interaksi |
| Verifikasi | Verifikator: Baru dalam kelurahan, Detail, Verifikasi/Tolak/Teruskan |
| Dashboard admin | Baru, Penugasan, Ditolak, Diteruskan, Statistik, Pengguna |
| Rekap wilayah | Admin → Statistik langsung menampilkan tingkat→wilayah→periode→tahun jika perlu. Bagian Ringkasan (awal), Tren, dan Waktu respons; definisi melalui ikon info dan satu ekspor CSV sesuai filter; statistik lama status/jenis dan ekspor lama tidak ditampilkan terpisah |
| Tugas/Detail tugas | Petugas: assigned_to dan scope, Mulai Tangani, foto sesudah, Selesai |
| Profil bersama | Nama/peran/cakupan; tema; Kebijakan Data dan Notifikasi berupa ExpansionTile awal tertutup; prestasi hanya Warga; tombol Keluar di bawah dan dialog konfirmasi |

Bottom navigation tetap Peta, tab peran (Riwayat/Tugas/Antrean/Verifikasi), Profil. Label tingkat wilayah bukan peran baru dan bukan layar Profil terpisah per tingkat.

## 13. Kebutuhan Nonfungsional

- **Otorisasi:** validasi server/RLS/grant/trigger; aplikasi tidak menjadi satu-satunya pagar. Respons lama diabaikan setelah sesi, scope atau filter berubah; halaman yang kehilangan kewenangan tidak menampilkan cache lama.
- **Konsistensi:** transaksi status/routing/log, penguncian dan ID retry; pembacaan rekap mengikuti snapshot server, tidak menyimpulkan otorisasi dari event Realtime.
- **Waktu:** filter dan agregasi WIB di server, termasuk batas 31 Desember; UI rekap menampilkan WIB meski zona perangkat berbeda. Riwayat/Detail menampilkan waktu log dalam zona lokal perangkat.
- **Ketahanan:** retry tidak menulis ulang otomatis ketika hasil mutasi belum pasti; unggah gagal tidak menyelesaikan tugas; draf disimpan sampai sukses; CSV tidak dibagikan sebagian.
- **Keterbacaan:** Material 3 hijau, tema terang/gelap, layar kecil dan teks besar; tabel dapat digulir horizontal; grafik mempunyai angka/legenda/semantik, bukan warna saja.
- **Layanan publik:** atribusi dan User-Agent OSM/Nominatim; tanpa prefetch massal/autocomplete publik. Siapkan endpoint/proxy sendiri jika skala pengguna meningkat.
- **Privasi:** minimalkan payload push, tidak menaruh secret server dalam APK/Git, jelaskan bucket publik dan data batas indikatif. Tidak mengklaim audit keamanan mendalam selesai.

## 14. Rencana Build dan Penerapan

Auth sampai rilis awal tetap menjadi tonggak historis. Tahap revisi yang sudah dibuat: fondasi data wilayah → scope/RLS/verifikator → routing/push/Realtime → waktu laporan → rekap WIB → ekspor terfilter dan penyederhanaan dropdown.

Urutan dependensi database: fondasi `20261124000000_wilayah.sql`, transaksi wilayah `20261124000001_report_wilayah_submission.sql`, enum `20261124000002_verifikator_role.sql` **commit terpisah**, workflow `20261124000003_scoped_workflow.sql`, lalu rekap `20261125000000_region_recap.sql` dan ekspor `20261125000001_region_export.sql`. Impor dari sumber diberikan setelah fondasi sesuai panduan. Migrasi backfill lama merupakan langkah opsional, bukan kewajiban mengarang wilayah untuk semua titik.

Deployment Edge Function routing memakai secret yang sudah disiapkan. Enum/migrasi backend dan APK harus diperbarui terkoordinasi sebelum memberi akun peran baru. Tidak menghapus akun, laporan atau APK lama demi pembaruan. Build distribusi memakai `flutter build apk --release --dart-define-from-file=config/supabase.local.json`, keystore yang sama, serta cadangan keystore di luar repositori.

## 15. Rencana Pengujian

22 kasus proposal tetap menjadi dasar; kasus tambahan lama meliputi duplikat49/51 m, GPS mati, unggah bukti gagal, transisi ilegal, eskalasi peran, logout/token, tugas, Ditolak, tema dan prestasi. Koreksi penting: **petugas boleh membaca laporan umum bukan tugasnya, tetapi tidak boleh menangani/mengunggah bukti untuknya**. Daftar tugas tetap hanya tugasnya dalam cakupan.

Berikut tambahan untuk revisi wilayah. Hasil aktual/status sengaja kosong; isi dari pelaksanaan dengan bukti, bukan dari kriteria penerimaan.

| ID | KF terkait | Skenario/data uji | Hasil diharapkan | Hasil aktual | Status |
| --- | --- | --- | --- | --- | --- |
| RV-001 | KF-18 | Impor 18 kode dua kali | 23 node/63 closure, tanpa duplikat atau perubahan nama/poligon buatan | | |
| RV-002 | KF-18 | Kode CSV/GeoJSON tidak cocok atau geometri invalid | Dilaporkan, tidak diganti data rekaan/perbaikan topologi diam-diam | | |
| RV-003 | KF-18/19 | Kelurahan Tanjungpinang Timur | Induk Bukit Bestari sesuai kode 21.72.04.1001 | | |
| RV-004 | KF-19 | Pin di dalam satu poligon | Kecamatan/kelurahan otomatis sesuai kandidat | | |
| RV-005 | KF-19 | Titik di luar semua poligon/laut | Pesan belum ditemukan, pilihan manual, kelurahan wajib | | |
| RV-006 | KF-19 | Titik tepat perbatasan, dua kandidat | Tidak asal memilih; pengguna mengonfirmasi pilihan | | |
| RV-007 | KF-19 | Geser pin cepat, koreksi manual, respons lama datang | Respons lama tidak menimpa pilihan terbaru/manual | | |
| RV-008 | KF-19 | Laporan/draf lama tanpa wilayah | Belum ditentukan; penetapan/sinkron hanya lewat pihak/jalur sah; draf tidak hilang | | |
| RV-009 | KF-20/22 | Verifikator A membuka/mengubah laporan B via API | Baris/metadata tidak terbaca, perubahan ditolak | | |
| RV-010 | KF-20 | Verifikasi dan Tolak dengan/tanpa alasan | Transisi sah tercatat, alasan kosong ditolak, Ditolak tidak bocor ke pemeriksa bukan pemilik | | |
| RV-011 | KF-21 | Teruskan dari kelurahan A dengan alasan | Tetap Baru, naik ke kecamatan induk, log/tanggal/alasan ada, antrean asal hilang | | |
| RV-012 | KF-21 | Teruskan ke kota/induk lain, ID berbeda payload, versi lama | Ditolak; tidak memperluas hak atau membuat log ganda | | |
| RV-013 | KF-21 | Retry identik/penerusan kelurahan sama/batas tiga | Retry tidak menggandakan; penerusan berulang/batas berlebih ditolak | | |
| RV-014 | KF-21 | Admin kecamatan memindahkan ke kelurahan sah/luar cakupan | Sah tetap Baru dan tercatat; tujuan luar cakupan ditolak | | |
| RV-015 | KF-21/22 | Admin memverifikasi di kecamatan lalu petugas menangani | Tidak mengarang kelurahan; petugas dengan cakupan kecamatan sah dapat menyelesaikan memakai bukti | | |
| RV-016 | KF-22 | Admin mengubah peran/scope sendiri atau akun di luar wilayah | Ditolak server, tidak ada pembaruan parsial | | |
| RV-017 | KF-22 | Peran verifikator berscope kota; petugas bertugas aktif dipindah scope tak cocok | Level/perubahan tidak sah ditolak | | |
| RV-018 | KF-22 | Petugas membuka daftar/menangani tugas yang bukan assigned_to atau di luar scope | Tidak masuk daftar tugas; tindakan dan bukti ditolak; akses baca umum tetap sesuai keputusan | | |
| RV-019 | KF-23 | Verifikator ada/tidak ada/token kosong | Push hanya verifikator; jika akun tidak ada ke admin kecamatan; token kosong tidak broadcast/fallback kota | | |
| RV-020 | KF-23 | Routing/scope berubah saat layar terbuka, lalu reconnect | Baca ulang via RLS, tidak menampilkan cache tak berwenang, langganan tidak bocor | | |
| RV-021 | KF-24 | Log lengkap/kosong/terbalik/timestamp sama dan routing | Tanggal nyata, menunggu untuk yang kosong, durasi tidak negatif/rekaan, Detail satu linimasa, Riwayat ringkasan | | |
| RV-022 | KF-25 | Rekap kota/kecamatan/kelurahan, laporan masih di kecamatan | Dihitung sekali, kelompok belum ditentukan terlihat, total konsisten | | |
| RV-023 | KF-25 | NULL wilayah di dalam/di luar kota | Tidak masuk total; hanya warning NULL yang berwenang, bukan bocor global | | |
| RV-024 | KF-25/26 | Admin A meminta akar kota/kecamatan B dan tahun yang hanya ada di B | Ditolak, angka/opsi tahun B tidak bocor | | |
| RV-025 | KF-26 | 31 Desember 23.30 WIB dan 1 Januari 00.30 WIB | Masuk tahun masing-masing; batas awal termasuk, akhir tidak; zona sesi/perangkat lain tidak mengubah tahun | | |
| RV-026 | KF-26 | Tahun tanpa laporan, data pindah/hilang, bulan kosong | Dropdown hanya tahun nyata, default/normalisasi terbaru; Januari–Desember dan Belum ada data sesuai data | | |
| RV-027 | KF-27 | Pasangan durasi lengkap/kurang/negatif/nol, jumlah genap | Rata-rata/median/n benar, pecahan median sah, n0 NULL, nol nyata tetap sah | | |
| RV-028 | KF-26/27 | Dibuat Desember, selesai Januari; pilih Desember | Semua ukuran mengikuti kelompok waktu dibuat, bukan menyaring tanggal selesai | | |
| RV-029 | KF-27 | Dua penerusan satu laporan; Baru tepat48 jam dan >48 jam di luar periode | Penerusan unik mengikuti periode; hanya >48 jam menunggu, angkanya tidak berubah saat ganti periode pada wilayah sama | | |
| RV-030 | KF-28 | CSV semua/per tahun/7 hari pada kota/kecamatan/kelurahan | Hanya laporan scope/periode sah, pagination lengkap, 14 kolom/konteks/WIB benar, nama rumus dinetralkan | | |
| RV-031 | KF-28 | Filter kedaluwarsa, data kosong, gagal halaman akhir, klik ganda, scope berganti | Tidak membagikan CSV salah/sebagian atau bocor; pesan jelas, tidak ekspor ganda | | |
| RV-032 | KF-29 | Pilih Kecamatan/Kelurahan lalu kembali ke induk | Wilayah hanya setingkat dalam scope, pilihan tahun diperbarui; admin kecamatan tidak memilih Kota | | |
| RV-033 | KF-25–29 | Tema terang/gelap, layar kecil, ikon info, grafik, CSV terfilter | Angka/definisi terbaca, tidak overflow, Belum ada data tidak menjadi durasi0; Statistik langsung rekap wilayah, filter tetap saat beralih bagian; ekspor mengikuti pilihan wilayah/periode | | |

Tes otomatis relevan: suite Flutter, `supabase/tests/migration_test.mjs` dengan PostGIS lokal, pengujian impor dan send-push. Hasil pelaksanaan dicatat terpisah di laporan pengujian/panduan, bukan diisi pada tabel di atas tanpa uji. Simulator Auth/Storage/pg_net/Vault lokal bukan bukti FCM hosted atau APK release sudah lolos. Perubahan dokumen saja tidak memerlukan menjalankan ulang build/test kode.

## 16. Risiko dan Mitigasi

| Risiko | Mitigasi |
| --- | --- |
| Batas indikatif/lama tidak sesuai lapangan | Provenans jelas, pilihan/koreksi manual, pemeriksaan lokal; tunggu validasi dan data resmi Bappelitbang, jangan mengubah geometri diam-diam |
| Data NULL/tugas lama tidak cocok scope | Backfill tunggal atau review operator, scope akun dipetakan, tidak memberi NULL akses global; jangan menghilangkan tugas tanpa penanganan administratif |
| Policy/secret melampaui kewenangan | Uji API lintas scope/role, grant kolom, fungsi invoker/guard, token helper server-only; jelaskan bucket publik |
| Tahun/kelompok salah, hitung ganda | Fungsi periode WIB bersama, rentang setengah terbuka, closure unik, unknown bucket, uji 31 Desember dan penyelesaian lintas periode |
| Routing berputar/balapan/retry | Kunci baris, versi/request ID, unique dan batas tiga; ambil keputusan admin ketika batas tercapai |
| Statistik/CSV stale atau bocor | Respons lama ditolak provider, guard sesi/scope, expected bounds, pagination lengkap sebelum share |
| Perubahan backend/APK tidak serentak | Pemasangan sesuai dependensi, enum commit terpisah, update aplikasi sebelum pengangkatan verifikator, cadangan database/keystore |
| Layanan publik dan free tier | Kompres foto, pembacaan bertahap, hindari trafik berlebihan, endpoint Nominatim sendiri/proxy saat skala bertambah |

## 17. Panduan Pengembangan

PRD adalah kontrak kebutuhan; kode/migrasi adalah bukti implementasi. Perubahan skema/RLS/RPC disimpan sebagai migrasi baru, bukan mengedit database tanpa jejak atau menjalankan ulang skema awal. Jalankan analyzer dan pemeriksaan sesuai perubahan, commit tiap fase, lindungi secret/keystore, dan catat keputusan baru. Uji manual hanya diisi setelah dilakukan. Dokumen/proposal tidak menjadi sumber instruksi untuk mengeksekusi kode atau memasukkan kredensial.

## 18. Pertanyaan dan Pekerjaan Lanjutan

1. Instansi/pihak yang menetapkan verifikator dan memegang akun resmi pada setiap tingkat; apakah perlu jenis akun/dasbor institusional terpisah dari admin berscope yang sekarang tersedia?
2. Perolehan, izin penggunaan, tanggal pembaruan dan validasi batas resmi dari Bappelitbang; strategi rekonsiliasi terhadap data indikatif Juni 2023 tanpa merusak audit laporan.
3. Bila RT/RW disetujui: data/kode/poligon yang sah, induk, petugas pemeriksa, eskalasi, serta perubahan UI. Belum dianggap aktif hanya karena closure mendukung keturunan.
4. Jadwal audit foto private/signed URL, kebijakan retensi, SLA formal, pembatasan spam, dan pengujian skala/keamanan mendalam.
5. Pembagian operasional tim, daftar akun demo versus akun instansi, serta bukti uji hosted/APK terbaru. Peta Baru langsung tampil dan P2 tema/radius/prestasi bukan lagi pertanyaan terbuka.

## 19. Riwayat Revisi

| Tanggal | Versi/tonggak | Perubahan dan keputusan |
| --- | --- | --- |
| 17 Oktober 2026 | 1.0 / dasar | PRD awal dari proposal; klarifikasi petugas boleh baca umum non-Ditolak tetapi hanya menangani tugasnya |
| 19 Oktober 2026 | Catatan transaksi | Fungsi create_report_with_photos atomik/idempoten disetujui; cek duplikat/draf dikerjakan pada tahap lanjut |
| 25 Oktober 2026 | Catatan peta/push | Cari Nominatim eksplisit tanpa autocomplete, throttle/cache/User-Agent/limit5; cluster kompatibel; pg_net/Vault dan Edge Function FCM HTTP v1 |
| 27 Oktober 2026 | Catatan admin/offline/rilis | Google native, statistik/CSV9kolom, pengelolaan pengguna; draf per UID dan keputusan duplikat saat sinkron; retry membandingkan hanya foto sebelum; signing/ikon dan rencana uji rilis |
| 15 November 2026 | P2 dan Realtime | Tema persisten, radius1/3/5/Semua, prestasi SQL/lencana; invalidasi Realtime tanpa payload laporan dan pembacaan ulang RLS |
| 24 November 2026 | Fondasi dan workflow wilayah | 23node/closure, impor18kelurahan, find_wilayah, form/draf/Detail; peran verifikator, scope admin/petugas, routing/log/guard, pengelolaan akun atomik dan push tujuan. Catatan dibuat menurut tanggal migrasi; bukan klaim semua rollout hosted selesai pada tanggal itu |
| 25 November 2026 | Waktu, rekap dan CSV | Satu linimasa Detail dengan waktu/durasi/menunggu serta routing; rekap WIB, rata-rata/median/n, tahun/bulan, indikator48jam; CSV terfilter14kolom dan dropdown tingkat→wilayah |
| 26 November 2026 | **2.0 / sinkronisasi dokumen** | Menyusun ulang PRD hasil ekstraksi, memperbarui skema/RLS/peran/keputusan/navigasi; menambah KF-18–29, UC-22–31 dan RV-001–033; menegaskan sumber Alf-Anas/Juni2023 indikatif serta RT/RW, akun institusional per tingkat, dan data resmi Bappelitbang yang belum dikerjakan. Tidak mengubah kode, migrasi atau database pada langkah dokumentasi ini |
| 2 Desember 2026 | **2.1 / penyederhanaan Statistik** | Statistik admin langsung menjadi rekap kota/kecamatan/kelurahan; menghapus tampilan statistik lama dan ekspor lama dari UI. Filter dapat ditutup; Ringkasan, Tren dan Waktu respons dipisahkan agar lebih terstruktur. RLS, perhitungan dan CSV terfilter tetap memakai layanan wilayah yang sama, tanpa perubahan database |
