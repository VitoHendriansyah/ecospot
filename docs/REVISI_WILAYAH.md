# Rancangan Revisi EcoSpot Berbasis Wilayah

Tanggal: 24 November 2026. Status: **rancangan untuk persetujuan; belum diimplementasikan**.

> Pembaruan 25 November 2026: dashboard rekap wilayah dan analitik waktu respons sudah dibuat sebagai kode/migrasi sesuai permintaan lanjutan. Definisi periode WIB, kelompok laporan menurut waktu pembuatan, sumber log durasi, dan langkah pemasangan ada di [panduan rekap wilayah](REKAP_WILAYAH.md). Catatan rancangan lama di bawah tetap menjadi riwayat keputusan; pengujian hosted/APK dicatat terpisah dari tes lokal.

> Pembaruan implementasi 24 November 2026: fondasi wilayah serta peran verifikator/routing sudah dibuat sebagai kode dan migrasi. Penerapan ke Supabase dan uji APK mengikuti [panduan verifikator/routing](VERIFIKATOR_DAN_ROUTING.md). Permintaan terbaru mengubah aturan awal: **verifikator tidak dapat membaca laporan kelurahan lain**, termasuk di peta/API. Admin dibatasi cakupannya; warga/petugas mempertahankan baca laporan umum non-Ditolak. Admin dapat mengatur peran dan cakupan akun dalam kewenangannya, termasuk admin lain, tetapi tidak dirinya sendiri. Fallback push berhenti pada admin kecamatan; tidak otomatis ke admin kota. Bagian rancangan di bawah dipertahankan sebagai riwayat keputusan dan harus dibaca dengan pembaruan ini.

Dokumen ini dibaca bersama [PRD](PRD.md) dan [Rangkuman Revisi Voice](Rangkuman_Revisi_Voice_20261123.md). Keputusan eksplisit pengguna pada 24 November 2026 menjadi acuan revisi ini ketika berbeda dengan PRD lama atau pertanyaan dalam rangkuman voice. PRD dan rangkuman asli tidak diubah pada langkah ini. Nama tabel/fungsi baru di bawah adalah usulan, bukan objek database yang sudah dibuat. Tidak ada SQL yang perlu dijalankan sebelum rancangan disetujui.

## 1. Cakupan dan keputusan tetap

- Alur: warga melapor → wilayah dikenali/dipilih → verifikator kelurahan memeriksa → admin menugaskan petugas → petugas menangani → warga memantau.
- Hierarki yang dikerjakan sekarang: **kota > kecamatan > kelurahan**. RT/RW belum dibuat. Rancangan relasi leluhur dan pemeriksaan cakupan tidak bergantung pada jumlah tingkat.
- Peran: warga, verifikator, admin, petugas. Verifikator mempunyai satu cakupan kelurahan. Admin mempunyai satu cakupan kota atau kecamatan; boleh menjadi cadangan verifikasi dalam cakupannya dan tetap memegang penugasan petugas.
- `profiles.wilayah_id` menyimpan cakupan akun; `reports.wilayah_id` menyimpan wilayah terkecil yang diketahui pada saat itu. Setelah diteruskan, wilayah terkecil yang dapat dipercaya sementara dapat berupa kecamatan.
- Laporan **Baru tetap tampil pada peta umum**. Status, warna marker, dukungan, duplikat 50 m, draf, foto bukti, dan alur penanganan lain dipertahankan.
- Ditolak tetap hanya dapat dibaca pelapor dan admin yang berwenang dalam cakupan laporan; verifikator dan petugas tidak mendapat pengecualian baca Ditolak.
- Identifikasi wilayah menggunakan data lokal dan PostGIS, **bukan Nominatim**. Pencarian alamat Nominatim yang sudah ada di Peta tetap berjalan terpisah; hasilnya bukan bukti identitas wilayah.
- Cukup satu verifikasi. Kota/kecamatan tidak menjadi tahapan persetujuan tambahan bagi laporan yang sudah diverifikasi.

## 2. Sumber data dan pemeriksaan awal

### 2.1 Berkas masukan

| Berkas | Pemakaian |
| --- | --- |
| `data/wilayah/wilayah_kelurahan_tanjungpinang.csv` | Kode Kemendagri, kecamatan induk, nama sumber dan nama baku kelurahan |
| `data/wilayah/batas_kelurahan_tanjungpinang.geojson` | Poligon/MultiPolygon kelurahan; koordinat longitude, latitude, EPSG:4326 |

Pemeriksaan struktur lokal pada penyusunan rancangan: CSV berisi 18 baris dengan 18 kode unik; GeoJSON berisi 18 fitur dengan 18 kode unik; tidak ada perbedaan himpunan kode antarkedua berkas. GeoJSON mempunyai 14 Polygon dan 4 MultiPolygon. Ini pemeriksaan berkas, **bukan klaim bahwa validasi topologi PostGIS atau pengujian aplikasi telah lulus**. GeoJSON tidak mempunyai anggota `crs`; EPSG:4326 mengikuti spesifikasi data yang diberikan dan harus diperiksa lagi saat impor.

| Kecamatan dari CSV | Jumlah kelurahan | Awalan kode kelurahan |
| --- | --- | --- |
| Tanjungpinang Barat | 4 | `21.72.01` |
| Tanjungpinang Timur | 5 | `21.72.02` |
| Tanjungpinang Kota | 4 | `21.72.03` |
| Bukit Bestari | 5 | `21.72.04` |

Contoh penting: **Kelurahan Tanjungpinang Timur, `21.72.04.1001`, masuk Kecamatan Bukit Bestari**, bukan Kecamatan Tanjungpinang Timur. Semua join/import memakai `kode_kemendagri` bertipe teks, tidak memakai kemiripan nama. Nama baku berasal dari kolom `kelurahan_baku`; nama sumber tetap dicatat sebagai metadata impor bila diperlukan. Kode kecamatan dan kota diturunkan dari awalan kode yang tersedia (`21.72.xx` dan `21.72`), kemudian diverifikasi terhadap hubungan induk CSV. Tidak membuat kelurahan atau mengisi kode yang tidak ada dalam data.

### 2.2 Atribusi dan keterbatasan

Catatan asal data yang diberikan: repositori **Alf-Anas/batas-administrasi-indonesia**, data **Juni 2023**. Batas ini **bersifat indikatif**, bukan batas resmi yang disahkan pemerintah dan bukan dasar sengketa administratif. Kesegaran, lisensi, serta ketentuan atribusi repositori perlu dicatat dan diperiksa sebelum distribusi data. Pemeriksaan berkas lokal di atas tidak berarti isi repositori jarak jauh telah diaudit.

Simpan provenance pada manifest impor: asal repositori, periode data, nama berkas, SHA-256, SRID, waktu impor, jumlah fitur, dan catatan perbaikan geometri. Jangan mengganti poligon diam-diam jika ditemukan cacat. Tampilkan keterangan batas indikatif pada pemilihan wilayah.

## 3. Skema wilayah generik

### 3.1 Tabel utama `wilayah`

| Kolom | Rancangan dan batasan |
| --- | --- |
| `id` | UUID primary key, stabil antarimpor |
| `nama` | Teks wajib; bukan kunci pencocokan |
| `level` | Teks/FK ke konfigurasi level; `kota`, `kecamatan`, `kelurahan` saat ini |
| `parent_id` | FK ke `wilayah.id`; kota akar mempunyai NULL |
| `kode_kemendagri` | Teks unique untuk kode yang tersedia; jangan memakai angka floating point |
| `geometri` | `geometry(MultiPolygon,4326)`; indeks GiST; NULL hanya selama staging/impor, bukan untuk data aktif saat ini |

Tabel konfigurasi `wilayah_levels` menyimpan kunci level, jenis induk yang diizinkan, apakah dapat dipilih sebagai tujuan laporan, dan kebijakan eskalasi. Konfigurasi awal: kecamatan berinduk kota, kelurahan berinduk kecamatan; tujuan pembuatan laporan kelurahan; eskalasi kelurahan ke kecamatan. Memakai konfigurasi bertabel, bukan enum PostgreSQL untuk level, agar penambahan RW/RT tidak memerlukan penggantian tipe atau RLS.

Validasi server: bukan induk dirinya sendiri, tidak membentuk siklus, jenis induk sesuai konfigurasi, kode unik, dan semua node berada di pohon kota yang valid. Perubahan induk dibatasi ke proses pemeliharaan terpercaya, tidak tersedia sebagai edit bebas dalam aplikasi.

Normalisasi Polygon menjadi MultiPolygon melalui `ST_Multi`. Periksa `ST_IsValid`, SRID, geometri kosong, tipe, rentang koordinat dan luas tidak nol. `ST_MakeValid` hanya setelah inspeksi dan pencatatan; ambil komponen poligon dan pastikan tidak ada bagian yang hilang. Periksa overlap/gap antarkelurahan sebelum aktivasi. Gunakan `ST_Union`/agregasinya untuk membentuk geometri kecamatan dari kelurahan berkode induk sama, lalu geometri kota dari seluruh kelurahan kota. Jangan mengganti dengan bounding box atau convex hull yang akan mengisi laut/gap secara keliru. Union tetap dapat menghasilkan MultiPolygon dengan pulau-pulau terpisah.

### 3.2 Pilihan relasi cakupan: tabel closure

Usulan tabel pendamping **`wilayah_closure(ancestor_id, descendant_id, depth)`**:

- Primary key `(ancestor_id, descendant_id)`; FK keduanya ke `wilayah`; `depth >= 0`.
- Setiap node mempunyai baris diri sendiri dengan `depth = 0`.
- Baris lain menyimpan seluruh pasangan leluhur–keturunan, bukan hanya induk langsung.
- Indeks PK mendukung pencarian keturunan suatu cakupan; indeks `(descendant_id, ancestor_id)` mendukung pencarian leluhur laporan.
- Closure dibentuk dan diperbarui secara atomik bersama perubahan pohon. Penambahan anak menyalin semua leluhur induknya lalu menambah baris diri. Reparenting wajib mengunci pohon/cabang, menolak siklus, dan membangun ulang pasangan terdampak sebelum commit.

Pemeriksaan konseptual “A di dalam cakupan B”:

```sql
exists (
  select 1 from public.wilayah_closure c
  where c.ancestor_id = B and c.descendant_id = A
)
```

Ini rancangan predicate, **bukan migrasi siap dijalankan**. A atau B NULL menghasilkan tidak berwenang, bukan akses global.

Alasan memilih closure dibanding path/ltree: tidak membutuhkan ekstensi tambahan, pemeriksaan RLS berupa lookup indeks, dan level/nama tidak ditanam dalam policy. Biaya tambahan adalah pemeliharaan relasi saat impor/reparenting, yang jarang dibanding pembacaan laporan. Dengan data sekarang diperkirakan ada 23 node (1 kota, 4 kecamatan, 18 kelurahan) dan 63 pasangan closure termasuk diri; jumlah ini harus diverifikasi saat impor. Ini estimasi struktur, bukan hasil query database.

Ketika RT/RW ditambahkan nanti: tambah konfigurasi level dan parent yang benar, tambah data node/geometri/closure, sesuaikan pilihan tujuan pada UI. Cakupan verifikator tetap akar kelurahan sehingga mencakup keturunannya. Predicate RLS tetap sama. Kewenangan verifikator khusus RT/RW, bila kelak diinginkan, merupakan keputusan baru; tidak otomatis diberikan sekarang.

### 3.3 Perubahan tabel yang sudah ada

| Objek | Rencana perubahan |
| --- | --- |
| `user_role` | Tambah nilai `verifikator`; warga tetap default registrasi |
| `profiles.wilayah_id` | FK nullable selama transisi; wajib valid untuk akun operasional aktif |
| `reports.wilayah_id` | FK; NULL hanya untuk laporan lama yang belum dipetakan selama transisi |
| `reports.wilayah_sumber` | Penanda server: `otomatis`, `manual`, `diteruskan`, `koreksi_admin`, `migrasi`; berguna menjelaskan ketidakpastian lokasi |
| `reports.routing_version` | Integer server-managed, awal 0; untuk idempotensi dan menolak tindakan pada data wilayah yang sudah berubah |
| `report_routing_logs` | Log append-only perpindahan/eskalasi wilayah; rancangan bagian 6 |

Indeks laporan: `(wilayah_id,status,created_at desc)`, indeks FK `profiles(wilayah_id,peran)`, serta indeks log `(report_id,created_at,id)`. Indeks GiST `reports.lokasi` lama tetap. Ukur rencana query dengan `EXPLAIN (ANALYZE, BUFFERS)` pada data uji, jangan mengasumsikan GiST selalu dipilih untuk tabel kecil.

Arti cakupan akun: warga dapat memiliki wilayah domisili opsional tetapi tidak dibatasi untuk melapor hanya di domisilinya. Verifikator wajib satu kelurahan; admin wajib satu kota/kecamatan. Usulan petugas mempunyai cakupan layanan kota/kecamatan/kelurahan dan hanya dapat ditugaskan untuk keturunannya; pilihan level petugas perlu persetujuan sebelum implementasi. `wilayah_id` profil bukan izin bagi warga untuk mengubah peran atau cakupannya sendiri.

## 4. Penentuan wilayah laporan

### 4.1 RPC `find_wilayah(lat,lng)`

Fungsi read-only memvalidasi angka finite, latitude -90..90, longitude -180..180, membentuk `ST_SetSRID(ST_MakePoint(lng,lat),4326)`, lalu mencari kelurahan dengan **`ST_Covers(geometri,titik)`** dan indeks GiST. Dapat memakai prafilter bounding box `geometri && titik`, kemudian pemeriksaan tepat `ST_Covers`. Pembalikan lat/lng harus dites.

Keluaran berupa daftar kandidat dengan ID/kode/nama serta induk kecamatan/kota. Saat ini pencarian hanya pada level kelurahan yang dikonfigurasi sebagai tujuan; jangan memilih kota hanya karena kota juga menutupi titik tersebut. `ST_Covers` menyertakan batas poligon, sehingga titik tepat di perbatasan/overlap bisa cocok dengan lebih dari satu kelurahan. Kembalikan semua kandidat dan minta pilihan, jangan memilih berdasarkan urutan hasil acak.

Jika nol kandidat, kembalikan daftar kosong: tampilkan “Wilayah belum ditemukan. Pilih kelurahan secara manual.” Ini termasuk titik di laut atau gap data. Pilihan manual kota → kecamatan → kelurahan berasal dari tabel wilayah; lokasi dan foto tetap wajib. Pilihan manual tidak mengubah koordinat atau berpura-pura bahwa titik berada di dalam poligon. Simpan sumber manual dan beri peringatan bagi verifikator; tidak melakukan reverse geocoding Nominatim.

### 4.2 Saat mengirim

Server menghitung ulang kandidat pada transaksi pembuatan laporan. Untuk pilihan otomatis, ID harus termasuk kandidat. Pilihan manual dari kandidat ambigu atau ketika tidak ada kandidat dibolehkan dengan konfirmasi eksplisit di form dan dicatat sebagai manual. Jika satu kandidat ada tetapi pengguna memilih kelurahan berbeda, minta alasan koreksi dan tandai manual untuk pemeriksaan; jangan menerima ID wilayah tanpa validasi jenis/induk.

GPS bukan bukti batas administratif yang pasti. Usulan verifikasi wilayah manual di luar poligon memerlukan konfirmasi pemeriksa dan catatan ketidaksesuaian, karena sumber batas indikatif; detail aturan pengecualian ini perlu disepakati. Status tidak otomatis menjadi Ditolak hanya karena ST_Covers tidak menemukan kandidat.

Draft menyimpan pilihan wilayah dan sumbernya, tetapi sinkronisasi memvalidasi lagi terhadap data server. Draf lama tanpa wilayah mencoba `find_wilayah`; hasil kosong/ambigu ditahan di Riwayat untuk pilihan pengguna, tidak dihapus. Duplikat 50 m tetap memakai RPC lama dan bukan dibatasi nama kelurahan; laporan dekat di seberang batas masih dapat menjadi kandidat duplikat.

## 5. Pembagian kewenangan dan alur operasional

### 5.1 Antrean dan cadangan

1. Laporan Baru dengan kelurahan masuk antrean verifikator yang `profiles.wilayah_id` adalah kelurahan tersebut. Jika lebih dari satu verifikator, semua menerima antrean; aksi pertama yang sah memenangkan transaksi.
2. Jika kelurahan tidak memiliki akun verifikator yang ditugaskan, arahkan pemberitahuan ke admin kecamatan induknya. Tidak mempunyai token FCM bukan berarti tidak mempunyai verifikator; antrean tetap dapat dibuka.
3. Admin kecamatan/kota tetap dapat memverifikasi laporan dalam cakupannya sebagai cadangan, meskipun verifikator tersedia. Tidak perlu mengambil peran verifikator atau mengubah cakupan akun.
4. Jika admin kecamatan belum ada, usulan fallback operasional ke admin kota; bila keduanya belum ada, laporan tetap Baru dan tertahan di antrean penyiapan, tidak hilang. Fallback kota ini perlu disetujui sebagai kebijakan tambahan.
5. Laporan Diverifikasi ditugaskan **oleh admin** dalam cakupannya ke petugas yang cakupan layanannya mencakup laporan. Verifikator tidak bisa menugaskan petugas.

Istilah “verifikator tersedia” berarti profil berperan verifikator dengan cakupan valid; bukan online saat ini. Tidak menambah presence atau tenggat otomatis. Pergantian akun/cakupan verifikator membuat antrean dibaca ulang; laporan bukan disalin ke pemilik permanen. Registrasi pengguna tetap sebagai warga.

### 5.2 Aksi verifikator

| Aksi | Syarat dan hasil |
| --- | --- |
| Verifikasi | Laporan Baru berada dalam cakupan kelurahannya; pemeriksaan lokasi dan isi selesai → Diverifikasi; isi `verified_by`, `verified_at` lewat server |
| Tolak | Laporan Baru dalam cakupannya; alasan tidak kosong → Ditolak; pelapor diberi tahu; verifikator kehilangan akses baca Ditolak setelah transaksi |
| Teruskan “bukan wilayah saya” | Alasan wajib; Baru; wilayah asal di bawah cakupan kelurahannya → naik ke kecamatan induk cakupan itu; status tetap Baru; tulis routing log dan beri tahu admin kecamatan |

Gunakan respons aksi penolakan yang hanya menyatakan sukses/ID, bukan bergantung pada `UPDATE ... RETURNING` baris Ditolak yang kini tidak lagi dapat dibaca verifikator. UI menutup detail/menyegarkan antrean dengan pesan sukses. Hak baca lama dari foto/log/komentar juga harus ikut hilang.

### 5.3 Aksi admin dan pencegahan putaran

Admin kecamatan dapat memindahkan laporan Baru yang sudah berada di kecamatannya ke kelurahan anak yang benar (alasan wajib), atau memverifikasi/menolak sendiri. Admin kota dapat melakukan koreksi antarkecamatan di kotanya. Admin kecamatan **tidak** dapat memindahkan laporan ke kecamatan lain; eskalasi antarkecamatan memerlukan admin kota dengan cakupan leluhur bersama. Tidak memperluas cakupan admin secara otomatis.

Usulan batas konkret untuk disetujui:

- Satu kelurahan hanya boleh melakukan penerusan sekali untuk laporan yang sama, dibuktikan oleh unique constraint log penerusan `(report_id,from_wilayah_id)` pada aksi terkait.
- Maksimal **3 penerusan verifikator dan 3 pemindahan admin per laporan**. Batas adalah konfigurasi server, bukan angka dari klien. Tidak direset saat akun, kecamatan atau wilayah tujuan berganti.
- Admin tidak mengirim laporan kembali ke kelurahan yang sudah meneruskannya. Jika pilihan kelurahan habis atau batas tercapai, hentikan rute baru dan tampilkan “Perlu keputusan admin”; admin yang mencakup laporan tetap dapat memverifikasi/menolak sendiri setelah memeriksa lokasi.
- Verifikasi mandiri oleh admin pada tingkat kecamatan diperbolehkan; laporan boleh tetap berwilayah kecamatan bila kelurahan belum dapat dipastikan. Rekap menyatakan ketidakpastian tersebut.
- Koreksi setelah Diverifikasi/Diproses/Selesai tidak termasuk alur ini. Jangan diam-diam mengubah wilayah tugas berjalan atau mengembalikan status ke Baru.

Setiap aksi mengunci baris laporan `FOR UPDATE`, memeriksa `expected_routing_version` dan status terkini, serta menaikkan versi server dalam transaksi yang sama dengan log. Cegah double tap, balapan admin/verifikator, dan pengulangan request. ID aksi dari klien dapat dipakai untuk idempotensi dengan unique `(actor_id,request_id)`; retry identik mengembalikan hasil sebelumnya, ID sama dengan payload berbeda ditolak. Timestamp dan identitas aktor selalu berasal dari server/sesi.

## 6. Log perpindahan dan pengaruh trigger

### 6.1 Pilihan: tabel baru `report_routing_logs`

Usulan kolom: `id`, `report_id`, `aksi` (`teruskan`, `pindah`, `backfill`), `from_wilayah_id` nullable untuk backfill, `to_wilayah_id`, `actor_id`, `alasan`, `request_id`, `routing_version`, `created_at`. Simpan label/kode asal-tujuan sebagai snapshot server bila nama administratif dapat berubah; jangan menerima teks snapshot dari klien. Aktor backfill layanan dicatat sebagai proses migrasi yang dapat diaudit, bukan disamarkan sebagai warga.

Alasan memilih tabel terpisah: penerusan/pemindahan bukan perubahan status. `status_logs` tetap sumber status dan perhitungan waktu/status prestasi, sehingga tidak menciptakan status Baru palsu berulang. Linimasa Detail menggabungkan dua sumber dengan label aksi dan urutan `(created_at,id)`; entri perpindahan menampilkan asal, tujuan, alasan dan pelaku. Definisi urutan lintas tabel saat timestamp sama perlu dibuat deterministik, misalnya tipe peristiwa lalu ID.

Log ditulis server dalam transaksi yang sama dengan perubahan laporan. Tidak ada hak insert/update/delete log untuk klien. Tidak boleh ada perubahan wilayah yang lolos tanpa log. Untuk backfill berskala besar, notifikasi per laporan ditekan lewat jalur pemeliharaan yang eksplisit dan teraudit, bukan mematikan semua trigger secara umum.

### 6.2 `enforce_status_transition` dan RPC tindakan

Kode saat ini hanya mengizinkan admin memverifikasi/menolak dan menolak update petugas selain status tugasnya. Fungsi perlu direvisi nanti dengan ketentuan:

- Grafik status tetap `baru → diverifikasi → diproses → selesai`, dengan cabang `baru → ditolak`. Ditolak terminal; tidak menambah transisi balik.
- Verifikasi/tolak sah bagi verifikator dalam kelurahannya atau admin yang mencakup **wilayah lama dan baru**. Tolak wajib alasan; verifikasi mengisi timestamp dan aktor otomatis.
- Perubahan `wilayah_id`, sumber dan versi hanya lewat aksi perpindahan/pembuatan/backfill yang tervalidasi. Permintaan menggabungkan perpindahan dan perubahan status sekaligus ditolak; keputusan dilakukan sebagai aksi terpisah agar audit jelas.
- Penerusan/pemindahan memerlukan status lama Baru dan baru tetap Baru, belum ada penugasan, alasan sah dan batas putaran terpenuhi; tidak mengisi `verified_at`/`resolved_at`.
- Petugas tidak dapat mengubah wilayah, pemilik, verifikator, alasan penolakan atau penugasan. Hanya petugas yang ditugaskan boleh Diproses/Selesai, dengan bukti sesudah sebelum Selesai.
- Penugasan tetap hanya saat Diverifikasi, tidak mengubah status; cek admin pada sumber laporan dan kelayakan cakupan petugas.
- Bypass counter `support_count` yang sudah ada harus tetap hanya menerima perubahan counter/timestamp dari trigger dukungan. Jangan memperlebar bypass berbasis `pg_trigger_depth()` agar perubahan wilayah ikut lolos.

Usulan RPC atomik untuk `verify_report`, `reject_report`, `forward_report`, `move_report_wilayah`, `assign_report_officer`, serta pengelolaan peran/cakupan. Fungsi tindakan `SECURITY DEFINER`, bila digunakan, harus memiliki `search_path` aman, owner terkontrol, objek fully qualified, validasi `auth.uid()` tidak NULL, cek aktor dari profiles terkini, cek sumber/tujuan, lock dan whitelist field. RLS tidak otomatis melindungi owner yang bypass RLS; seluruh izin wajib diperiksa eksplisit dalam RPC. Cabut grant update umum yang memungkinkan jalur alternatif; jangan memakai flag sesi/set_config yang dapat dipalsukan klien sebagai izin.

`log_status_change` tetap menulis hanya saat insert awal atau status benar-benar berubah. Tambah trigger/jalur log perpindahan yang tidak menduplikasi status log. `create_report_with_photos` perlu menerima/memvalidasi wilayah dan menyertakannya dalam kontrak idempotensi. Retry laporan yang sudah dipindah admin harus membandingkan payload penciptaan semula, bukan menolak karena wilayah terkini berbeda; pertahankan snapshot/hash permintaan awal yang immutable. Retry tetap tidak membuat foto/laporan baru dan tidak mereset wilayah hasil koreksi.

## 7. Rancangan RLS dan hak kolom

### 7.1 Helper dan prinsip umum

- Helper `is_within_scope(target_id,scope_id)` memakai closure. Helper kewenangan aktor memperoleh UID/peran/cakupan dari sesi dan tabel profiles terkini, bukan argumen user ID dari klien atau metadata JWT yang dapat kedaluwarsa.
- Hindari rekursi profiles: helper kecil `SECURITY DEFINER`, `STABLE`, search_path terikat, return boolean/data minimal milik sendiri; bukan endpoint pembaca token atau profil sembarang. NULL scope/UID ditolak untuk operasi istimewa.
- RLS laporan non-Ditolak tetap baca umum bagi pengguna login, sesuai PRD. **Bisa membaca peta bukan berarti boleh memverifikasi atau memperoleh rekap operasional lintas cakupan.** Pembatasan dashboard hanya di query UI tidak cukup; RPC rekap dan tindakan memeriksa cakupan server.
- Hapus/ganti policy permisif lama, jangan sekadar menambah policy baru: policy permisif digabung OR. Audit grant, fungsi lama dan Storage sekaligus.
- Row policy tidak membatasi kolom. Lindungi `peran`, `wilayah_id`, ID dan token melalui column privilege, trigger dan RPC khusus. Semua tabel baru mengaktifkan RLS; anon tidak diberi akses.

### 7.2 Matriks laporan menurut peran

| Peran | Baca laporan | Tulis/tindakan |
| --- | --- | --- |
| Warga | Non-Ditolak umum; Ditolak hanya milik sendiri; Riwayat milik sendiri | Buat milik sendiri dengan wilayah tujuan valid; tidak memverifikasi, memindah, menugaskan atau mengubah peran/cakupan |
| Verifikator | Non-Ditolak umum; antrean operasional hanya cakupan kelurahannya; Ditolak hanya jika kebetulan pelapor sendiri | Verifikasi/tolak/teruskan Baru dalam cakupan; tidak menugaskan dan tidak mengubah kolom lain |
| Admin | Non-Ditolak umum; Ditolak bila pelapor sendiri atau laporan berada dalam cakupannya | Verifikasi/tolak cadangan, pindah Baru dan penugasan dalam cakupan; sumber dan tujuan harus tercakup |
| Petugas | Non-Ditolak umum sesuai klarifikasi PRD; Ditolak hanya bila pelapor sendiri | Status dan bukti sesudah hanya tugasnya; daftar tugas hanya `assigned_to = auth.uid()`; tidak mengubah wilayah |

Hak pelapor atas laporan miliknya tetap berlaku bila peran akun kemudian berubah. Hak baca umum petugas tidak diganti menjadi “semua laporan bukan tugas tidak dapat dibuka”; yang ditolak adalah tindakan terhadap tugas orang lain.

### 7.3 Matriks per tabel/objek

| Tabel/objek | SELECT | INSERT/UPDATE/DELETE |
| --- | --- | --- |
| `wilayah`, `wilayah_levels`, `wilayah_closure` | Pengguna login membaca data referensi untuk pilihan/peta; bila geometri besar, pakai RPC proyeksi ringan dan pagination | Hanya proses impor/pemeliharaan terpercaya; tidak ada tulis dari klien |
| `profiles` | Nama/peran mengikuti PRD; cakupan publik minimum yang diperlukan direktori; token hanya pemilik melalui fungsi token, tidak di SELECT umum | Pemilik hanya nama/token sendiri. Peran/cakupan melalui RPC admin terbatas; bukan update bebas |
| `reports` | Matriks bagian 7.2; Ditolak menyertakan cek cakupan admin | Insert warga milik sendiri; aksi terkontrol sebagaimana bagian 6; tidak ada delete umum |
| `report_photos` | EXISTS laporan yang dapat dibaca; tidak boleh melonggarkan Ditolak | Sebelum oleh pelapor pada pengiriman; sesudah hanya petugas yang ditugaskan dan memenuhi status tugas; tidak ada edit/hapus umum |
| `report_supports` | Ikut hak baca laporan; jumlah tetap trigger | Insert/delete milik sendiri dan laporan dapat dibaca; unique dukungan tetap |
| `comments` | Ikut hak baca laporan, termasuk saat laporan kemudian Ditolak | Insert milik sendiri pada laporan yang dapat dibaca; delete sendiri atau admin dalam cakupan pada laporan yang boleh dibaca |
| `status_logs` | Pelapor sendiri, petugas terkait pada laporan yang boleh dibaca, admin dalam cakupan, atau verifikator cakupan pada laporan non-Ditolak | Hanya trigger status; tidak ada tulis klien |
| `report_routing_logs` | Sama dengan akses linimasa status; verifikator lama kehilangan akses bila laporan sudah keluar cakupannya dan ia bukan pelapor | Hanya jalur server yang atomik; log append-only |
| `realtime_revision` | Sinyal revision tanpa payload ID/wilayah/isi tetap dapat dibaca semua login | Hanya trigger server |
| Storage `report-photos` | Bucket publik saat ini: URL foto yang sudah diketahui masih dapat dibuka tanpa RLS laporan | Upload folder UID sendiri; izin menambah metadata bukti tetap divalidasi pada `report_photos` |

**Batas privasi Storage yang harus dinyatakan:** policy `report_photos` hanya melindungi metadata, bukan URL pada bucket publik. Bila syarat “Ditolak hanya admin/pelapor” harus mencakup byte fotonya, perlu persetujuan terpisah untuk bucket private + signed URL berumur singkat serta strategi URL/foto lama. Rancangan ini tidak mengklaim RLS dapat menutup URL publik, dan tidak mengubah bucket pada langkah ini.

`reporter_stats()` tetap hanya statistik pemanggil dan aturan poin tidak berubah. Karena dukungan pada Ditolak tidak lagi bisa dibaca umum, regresi poin dilakukan sebagai pemilik laporan. `nearby_reports` kedua overload tetap `SECURITY INVOKER`, mengecualikan Ditolak, dan tidak menambahkan filter wilayah yang akan menghilangkan duplikat lintas batas.

### 7.4 Kelola pengguna dan pencegahan eskalasi

Admin tidak dapat mengubah peran/cakupan dirinya. Admin kecamatan tidak boleh memberi cakupan kota, membuat admin kota, memindahkan akun operasional dari/ke luar cakupannya, atau menaikkan hak tanpa aturan delegasi. Usulan aman awal: admin mengelola warga → petugas/verifikator dalam cakupannya; pembuatan/perubahan admin dilakukan operator terpercaya. Admin kota dapat diberi hak mengangkat admin kecamatan hanya setelah kebijakan delegasi disetujui. Perubahan profil target mengunci profil dan memeriksa cakupan lama serta baru; tidak mempercayai data form yang kedaluwarsa.

Cakupan akun yang dicabut harus langsung menghentikan tindakan server. Aplikasi memuat ulang profil/antrean saat resume dan perubahan kewenangan; jangan menunggu token JWT kedaluwarsa. Tugas aktif tidak boleh otomatis terbengkalai saat cakupan petugas dipindah: tahan perubahan cakupan yang tidak kompatibel sampai admin menyelesaikan/mengalihkan tugas secara sah.

## 8. Notifikasi dan Realtime

### 8.1 Peristiwa dan penerima

| Peristiwa | Penerima/aturan baru |
| --- | --- |
| Laporan Baru kelurahan | Verifikator tepat kelurahan; bila tidak ada, admin kecamatan; usulan fallback kota jika admin kecamatan tidak ada |
| Diteruskan ke kecamatan, tetap Baru | Admin kecamatan tujuan; bukan seluruh admin kota/kecamatan lain |
| Dipindah ke kelurahan | Verifikator tujuan, atau fallback admin kecamatan; jangan mengirim ulang notifikasi Baru ke seluruh admin |
| Diverifikasi/Ditolak/Diproses/Selesai | Pelapor seperti sekarang, dengan cek event valid |
| Ditugaskan | Petugas yang sah dan masih `assigned_to`; laporan dan cakupannya masih cocok |

`send-push/handler.ts` sekarang memilih semua admin untuk reports INSERT. Bagian ini perlu diganti dengan resolusi penerima berdasarkan closure/profil terkini. Jangan memakai jumlah token sebagai dasar fallback: profil verifikator tetap ada walau token kosong. Push best effort, kegagalannya tidak membatalkan transaksi; antrean adalah sumber kerja utama.

`dispatch_report_push` perlu mengenali event log perpindahan. Pilih satu sumber peristiwa untuk setiap aksi (routing log untuk perpindahan, status log untuk status), agar satu aksi tidak dikirim ganda melalui reports UPDATE dan log. Gunakan event ID stabil dari log/versi; validasi event lama terhadap wilayah/status/versi terkini sebelum mengirim. ID deduplikasi klien tidak menjamin exactly-once di FCM; retry pengiriman perlu kebijakan server yang terdokumentasi.

Edge Function menggunakan service secret sehingga melewati RLS: validasi tanda webhook, record log, identitas report, scope penerima dan payload minimal wajib dilakukan di server. Ketuk notifikasi selalu membaca ulang detail melalui sesi/RLS; jika hak sudah dicabut tampilkan pesan akses tidak tersedia. Jangan menampilkan isi alasan/foto sensitif di payload notifikasi.

### 8.2 Pembaruan otomatis

- Peta tetap memuat non-Ditolak lewat RLS, termasuk Baru. Perubahan wilayah tidak menghapus marker yang masih sah.
- Perluas invalidasi `realtime_revision` pada perubahan `reports.wilayah_id` dan perubahan peran/cakupan operasional profil, supaya antrean asal/tujuan diperbarui walau tidak berubah status.
- Detail berlangganan log routing selain status_logs/komentar; log routing masuk publication yang sesuai dengan RLS. Data event hanya memicu pembacaan ulang, bukan dianggap otorisasi tampilan.
- Setelah aksi, perubahan akses, reconnect dan resume, baca ulang snapshot. Hentikan channel ketika halaman/sesi ditutup. Refresh manual tetap tersedia.
- Sinyal umum tetap hanya nomor revisi; tidak memasukkan ID, kode wilayah atau alasan laporan Ditolak. Uji juga payload DELETE/old record agar data tersembunyi tidak ikut disiarkan.

## 9. Rekap wilayah dan ekspor

RPC rekap server menerima akar wilayah dan periode, memastikan akar berada dalam cakupan admin pemanggil, lalu menjumlahkan laporan berdasarkan closure. Verifikator, bila diberi rekap, hanya pada kelurahannya; hak rekap verifikator perlu diputuskan. Warga/petugas tidak memperoleh endpoint rekap admin hanya karena bisa membaca marker umum.

Rekap kota mencakup laporan tepat di kota dan semua turunannya; kecamatan mencakup laporan tepat di kecamatan dan semua kelurahan turunannya. Baris laporan dihitung sekali dengan EXISTS atau relasi closure yang unik untuk akar terpilih. Jangan menjumlahkan total induk dan total anak sebagai total baru.

Laporan yang sedang berada di tingkat kecamatan setelah diteruskan tampil sebagai **“Belum ditentukan kelurahan”** dalam rekap kecamatan/kota, tidak dibagikan ke semua kelurahan dan tidak menghilang. Laporan NULL wilayah lama tampil terpisah dalam antrean migrasi, bukan dimasukkan otomatis ke kota tertentu. Perpindahan mengubah pengelompokan saat ini; log tetap menyimpan riwayat asal. Rekap historis “wilayah pada tanggal kejadian” memerlukan definisi tambahan dan belum termasuk.

Tampilkan total, jumlah per status dan jenis, serta pemilihan kota → kecamatan → kelurahan berdasarkan hak akun. Admin kecamatan mulai dari kecamatannya, tidak bisa meminta akar kota lewat API. Ditolak termasuk rekap hanya bila berwenang membacanya. Statistik “seluruh laporan” dan “sudah diverifikasi” diberi label terpisah; jangan menganggap Baru sebagai data terverifikasi.

CSV tetap mempertahankan sembilan kolom PRD (`id,tanggal,jenis,volume,status,lat,lng,pelapor,petugas`). Usulan menambah kolom kota/kecamatan/kelurahan/kode wilayah perlu persetujuan karena mengubah format ekspor; bila belum disetujui, cakupan diterapkan pada baris CSV tanpa mengganti kolom. Pembatasan scope wajib di server baik untuk angka rekap maupun ekspor.

Analitik waktu respons pada voice dapat menyusul: dibuat→diverifikasi, diverifikasi→diproses, diproses→selesai. Belum ada SLA dua hari. Penambahan analitik waktu tidak menjadi syarat diam-diam pada implementasi wilayah ini; definisi periode dan zona waktu perlu diputuskan terlebih dahulu.

## 10. Perubahan layar dan berkas yang direncanakan

Bagian ini daftar dampak rencana; **berkas berikut belum diubah**.

| Layar/area | Perubahan yang diperlukan | Berkas yang ada / usulan baru |
| --- | --- | --- |
| Model akun dan routing | Tambah peran verifikator, cakupan; default masuk antrean verifikator; semua tetap bisa Peta/Profil | `lib/models/profile.dart`, `lib/providers/auth_provider.dart`, `lib/services/supabase_service.dart`, `lib/core/router/auth_gate.dart`, `lib/core/router/notification_app.dart` |
| Referensi wilayah | Model hierarki/kandidat, RPC lookup, cache referensi; preferensi bukan otoritas | Baru: `lib/models/wilayah.dart`, `lib/services/wilayah_service.dart`, `lib/providers/wilayah_provider.dart` |
| Form laporan | Hasil GPS/pin → find_wilayah; pilihan manual/ambigu, label indikatif; validasi ulang saat geser dan kirim | `lib/screens/report/create_report_screen.dart`, `lib/providers/create_report_provider.dart`, `lib/models/report_submission.dart`, `lib/services/report_submission_service.dart`, `lib/widgets/report_location_picker.dart` |
| Draf/Riwayat | Persist pilihan wilayah; draf lama/ambigu ditahan untuk keputusan tanpa kehilangan foto | `lib/models/draft.dart`, `lib/services/draft_database.dart`, `lib/providers/draft_provider.dart`, `lib/widgets/draft_list.dart`, `lib/screens/report/history_screen.dart`, `lib/screens/report/drafts_screen.dart` |
| Antrean verifikator | Baru dalam kelurahan; Verifikasi/Tolak/Teruskan dengan alasan wajib; tampilkan sumber manual | Baru: `lib/screens/verifier/queue_screen.dart`, `lib/providers/verifier_provider.dart`, `lib/services/verifier_service.dart` |
| Antrean admin/penugasan | Cakupan, antrean kecamatan belum berkelurahan, pemindahan ke kelurahan; daftar petugas eligible | `lib/screens/admin/dashboard_screen.dart`, `lib/screens/admin/assign_screen.dart`, `lib/providers/admin_provider.dart`, `lib/services/admin_service.dart`, `lib/services/supabase_service.dart`; dialog pindah wilayah baru |
| Detail/linimasa | Label wilayah dan sumber; gabungkan log routing; alasan Ditolak tetap jelas | `lib/models/report.dart`, `lib/models/report_detail.dart`, `lib/screens/report/detail_screen.dart`, `lib/providers/report_detail_provider.dart`, `lib/services/report_read_service.dart`, `lib/widgets/status_timeline.dart`; model routing log baru |
| Rekap/CSV | Pilihan hierarki terotorisasi, kategori belum ditentukan, ekspor scope server | `lib/screens/admin/stats_screen.dart`, `lib/models/admin_summary.dart`, `lib/providers/admin_overview_provider.dart`, `lib/services/admin_overview_service.dart`, `lib/services/report_export_service.dart` |
| Kelola pengguna | Pilih peran/cakupan valid; larang eskalasi; tunjuk verifikator | `lib/screens/admin/users_screen.dart`, layanan admin terkait |
| Profil | Tampilkan peran/cakupan operasional; dropdown, tema, logout dan prestasi warga tetap | `lib/screens/profile/profile_screen.dart` |
| Peta/tugas | Tetap marker Baru umum; model membawa wilayah; tindakan petugas tetap assigned_to | `lib/providers/map_provider.dart`, `lib/screens/map/map_screen.dart`, `lib/services/officer_service.dart`, `lib/providers/officer_provider.dart` bila kontrak respons berubah |
| Realtime/push | Invalidasi perpindahan dan perubahan scope; routing penerima; deep link cek ulang | `lib/services/realtime_service.dart`, `lib/providers/live_refresh_controller.dart`, `supabase/functions/send-push/handler.ts` dan tesnya |
| Database/tes/dokumentasi | Migrasi baru, impor referensi tervalidasi, RLS/RPC/regresi; dokumentasi manual | `supabase/migrations/` baru, `supabase/tests/`, `test/`, `docs/PRD.md` setelah persetujuan; sumber `data/wilayah/` tetap |

Jangan membuat layar Profil terpisah per peran. Tema, logout/pembersihan token, login Google, kompresi foto, FAB/logo dan marker tidak didesain ulang. Nama berkas baru bersifat usulan dan dapat disesuaikan struktur final; baca seluruh implementasi terkait sebelum mengubahnya nanti.

## 11. Migrasi bertahap dan data lama

### 11.1 Urutan migrasi yang direncanakan

1. **Pra-migrasi:** cadangkan database dan Storage, catat versi APK/backend, inventaris admin/petugas/laporan, simpan hash dua berkas wilayah. Uji pada lingkungan salinan lebih dahulu.
2. **Struktur referensi:** buat tabel level, wilayah, closure, indeks dan RLS read-only; impor staging dengan kode, validasi lalu aktifkan 18 kelurahan. Bangun 4 kecamatan dan 1 kota dengan ST_Union. Jangan membuat node pengganti jika sumber gagal.
3. **Peran/kolom tambahan:** tambah enum verifikator dalam migrasi terpisah, commit sebelum menggunakannya dalam definisi berikutnya; tambah FK nullable, sumber, versi dan tabel log. Migrasi lama tidak diedit.
4. **Backfill dan pemetaan akun:** lakukan identifikasi otomatis yang tunggal, review yang ambigu, dan tetapkan cakupan akun dengan persetujuan operator. Catat before/after dan log backfill.
5. **Otorisasi/aksi:** deploy helper, RPC, perlindungan kolom, RLS baru serta trigger; cabut policy/grant/fungsi lama yang memberi admin global. Uji akses API langsung dan balapan transaksi sebelum dipakai.
6. **Aplikasi, push, Realtime dan rekap:** deploy kontrak klien yang kompatibel, penanganan draf, routing verifikator dan notifikasi wilayah. Refresh schema cache API setelah perubahan signature jika diperlukan.
7. **Penegakan akhir:** setelah semua pengecualian lama diselesaikan, wajibkan wilayah bagi pembuatan laporan baru di server; validasi constraint akun operasional. NOT NULL seluruh reports hanya bila seluruh laporan lama berhasil dipetakan; jangan memaksa data salah demi constraint.

Nama/timestamp berkas migrasi dibuat saat implementasi disetujui, tidak dibuat pada langkah dokumentasi ini. Impor geometri dapat berupa seed/import versioned terpisah dengan checksum; jangan menaruh service secret dalam SQL atau klien.

### 11.2 Laporan lama

- **Satu kecocokan kelurahan:** backfill wilayah tanpa mengubah status, tanggal, dukungan, verified_by, assignment, foto atau poin. Catat log migrasi; jangan menimbulkan gelombang push Baru.
- **Nol/lebih dari satu kecocokan:** tetap NULL dan masuk daftar “Perlu penetapan wilayah” untuk operator migrasi terpercaya. Jangan memilih kelurahan terdekat, memakai alamat bebas sebagai otoritas, atau mengarang wilayah laut.
- Laporan lama NULL yang non-Ditolak tetap tampil di Peta dan Riwayat pemilik. Tindakan berprivilege ditahan sampai pemetaan selesai; admin kecamatan tidak diberi hak global untuk mengejar data yang belum diketahui.
- Ditolak lama NULL tetap dapat dibaca pemilik; penanganan/penetapan oleh operator terpercaya sampai cakupan diketahui. Setelah ditetapkan, admin hanya cakupannya yang dapat membaca. Tidak menjadikan semua admin sebagai pengecualian NULL.
- Laporan aktif yang sudah ditugaskan harus dipetakan bersama cakupan petugasnya sebelum enforcement. Bila tidak cocok, lakukan penyelesaian administratif teraudit; jangan menghilangkan tugas dari UI tanpa penjelasan atau melemahkan RLS secara permanen.

### 11.3 Akun admin yang sudah ada

Tidak mengasumsikan seluruh admin lama adalah admin Kota Tanjungpinang. Buat daftar pemetaan `profile_id → wilayah_id` yang disetujui pemilik proyek, lalu terapkan lewat jalur operator server. Pastikan setidaknya satu admin kota yang benar selesai dipetakan sebelum enforcement untuk mencegah sistem kehilangan pengelola.

Admin/petugas yang belum mempunyai cakupan mendapat layar penyiapan/penjelasan, bukan akses istimewa tanpa batas. Warga lama tetap dapat login dan melapor setelah melengkapi wilayah laporan. Verifikator diangkat dari akun yang sudah ada melalui jalur berwenang; tidak membuka registrasi publik sebagai verifikator/admin.

### 11.4 Kompatibilitas dan pemulihan

APK lama tidak mengenal enum verifikator dan kontrak wilayah. Jangan menugaskan peran baru sebelum APK baru tersedia untuk akun itu. Overload RPC lama yang tidak menerima wilayah dapat sementara menghitung wilayah otomatis hanya jika tunggal; kasus kosong/ambigu mengembalikan pesan perlu pembaruan, bukan insert tanpa wilayah tanpa batas. Versi kontrak/strategi masa transisi diputuskan sebelum cutover.

Transaksi gagal harus rollback data+log bersama. Jika peluncuran ditunda, hentikan aktivasi fitur dan pertahankan backup serta audit; jangan menjatuhkan kolom/log secara otomatis karena ada data baru. Rollback otorisasi tidak boleh mengembalikan akses admin global yang membocorkan Ditolak. Rencana pemulihan perlu diuji pada salinan database, bukan langsung pada data demo.

## 12. Risiko dan perkiraan usaha

| Risiko | Tingkat | Mitigasi dan bukti yang dibutuhkan |
| --- | --- | --- |
| Policy/grant lama tetap memberi admin global | Tinggi | Inventaris semua policy/RPC, ganti permisif lama, tes API langsung lintas cakupan dan Ditolak |
| SECURITY DEFINER/push melewati RLS | Tinggi | UID wajib, validasi sumber/tujuan, owner/grant aman, tes pemalsuan aktor dan request |
| Foto Ditolak tetap publik | Tinggi untuk privasi foto | Jelaskan batas bucket; putuskan private/signed URL terpisah sebelum mengklaim privasi penuh |
| Batas indikatif tidak cocok lapangan, titik batas/laut | Sedang–tinggi | Validasi geometri, kandidat ganda, pilih manual, catatan pemeriksa dan sumber data |
| Laporan bolak-balik atau aksi bersamaan | Sedang–tinggi | Lock, versi/idempotensi, unique penerusan, batas server dan keputusan admin |
| Akun lama tak punya scope/APK lama gagal parse peran | Tinggi | Pemetaan terkonfirmasi, deploy berurutan, uji upgrade dan kontrak kompatibel |
| Rekap menghitung ganda/laporan kecamatan hilang | Sedang | Agregasi closure unik, kategori belum ditentukan, tes totals parent/child |
| Antrean stale saat scope berubah | Sedang | Sinyal invalidasi tanpa isi, snapshot reconnect, server selalu cek hak terbaru |
| Impor/reparent merusak closure | Sedang | Pemeliharaan atomik, tolak siklus, rekonstruksi dan audit closure setelah impor |

Estimasi awal untuk satu pengembang yang memahami proyek: sekitar **9–15 hari kerja** termasuk database/RLS 3–5 hari, integrasi layar/draf 3–4 hari, push/Realtime/rekap 1–2 hari, serta pengujian migrasi/regresi 2–4 hari. Ini estimasi, bukan janji durasi; waktu untuk keputusan kebijakan, perbaikan geometri besar, penyiapan akun dan migrasi Storage private tidak termasuk.

## 13. Urutan pengerjaan dan bukti penerimaan

| Tahap | Pekerjaan | Selesai jika |
| --- | --- | --- |
| A. Persetujuan desain | Putuskan pertanyaan terbuka, scope demo, aturan putaran dan pengelolaan akun | Ada keputusan tertulis sebelum perubahan kode/SQL |
| B. Data wilayah | Staging, normalisasi, union, closure, find_wilayah | 18 kode cocok, pohon tanpa siklus, lookup tunggal/batas/laut dan parent union terbukti |
| C. Kewenangan | Peran, pemetaan akun, RLS, aksi atomik dan log | Tes lintas cakupan ditolak server; Baru tetap umum; Ditolak tidak bocor melalui metadata/log/komentar |
| D. Alur aplikasi | Form/draf wilayah, antrean verifikator, admin pindah/cadangan/penugasan, linimasa | Warga→verifikator→admin→petugas berjalan; penerusan tetap Baru dan tercatat |
| E. Notifikasi dan Realtime | Penerima wilayah, fallback, refresh asal/tujuan dan pencabutan hak | Tidak mengirim ke admin/verifikator di luar rute; reconnect tidak mempertahankan antrean basi |
| F. Rekap dan rilis | Agregasi/CSV scoped, upgrade akun/laporan/draf lama, regresi release | Total konsisten, data tidak hilang, APK release diuji dan hasil dicatat |

Kasus uji minimum yang harus dibuat saat implementasi:

1. CSV/GeoJSON 18 kode unik dan set sama; kode `21.72.04.1001` ke Bukit Bestari; tidak join nama.
2. ST_Covers untuk titik dalam poligon, tepat batas dua kelurahan, pulau terpisah, luar/laut, lat/lng tertukar dan angka tidak valid; tidak ada request Nominatim untuk penentuan wilayah.
3. Closure self/leluhur/keturunan; kelurahan lain false; NULL false; siklus ditolak. Simulasikan level tambahan di database uji untuk membuktikan predicate RLS tidak perlu diubah.
4. Warga tetap melihat Baru, hanya melihat Ditolak sendiri; pemalsuan wilayah/UID/peran ditolak. Pelapor tetap melihat alasan dan Riwayat setelah role berubah.
5. Verifikator A hanya bertindak di A, tidak di B; boleh lihat marker umum B; tidak boleh menugaskan atau membaca Ditolak milik orang lain.
6. Admin kecamatan A tidak bisa bertindak/rekap/ekspor pada B atau akar kota; admin kota hanya pada kotanya. Perubahan sumber/tujuan, API langsung dan RPC lama sama-sama diperiksa.
7. Teruskan dengan alasan kosong ditolak; alasan valid menaikkan ke kecamatan, tetap Baru, satu log routing tanpa status log palsu. Retry tidak menggandakan log/push.
8. Pindah ke kelurahan benar, lintas kecamatan oleh admin kota, balapan dua aksi, batas tiga putaran dan pengiriman kembali ke kelurahan yang pernah menolak rute.
9. Admin memverifikasi laporan yang berada tepat pada tingkat kecamatan; tidak perlu persetujuan berjenjang dan tidak menugaskan sebelum Diverifikasi.
10. Foto/log/komentar/dukungan Ditolak mengikuti hak laporan; secara terpisah dokumentasikan bukti akses URL bucket publik agar tidak menyatakan privasi penuh secara keliru.
11. Petugas hanya mengubah tugasnya, tidak dapat memindah wilayah; bukti gagal upload tidak membuat Selesai. Perubahan scope petugas dengan tugas aktif ditahan.
12. Push verifikator, fallback admin kecamatan, token kosong, akun fallback tidak ada, pindah wilayah dan event lama; sesi/role berubah sebelum notifikasi diketuk.
13. Realtime memindahkan antrean tanpa refresh manual, tetap aman ketika Ditolak, reconnect dan logout/dispose tidak bocor channel.
14. Rekap induk tidak double count; laporan tepat kecamatan masuk “Belum ditentukan kelurahan”; CSV tidak keluar scope. Poin/lencana dan duplikat lintas batas tidak berubah.
15. Upgrade laporan lama tunggal/ambigu/kosong, admin lama NULL, APK lama, draf lama/retry setelah admin memindah wilayah; foto dan ID idempoten tetap utuh.

Jalankan tes SQL/RLS menggunakan sesi tiap peran (bukan hanya service role), tes Flutter unit/widget/integrasi terkait, `flutter analyze` dan seluruh tes regresi. Uji manual pada APK release tetap diperlukan; hasil aktual/status tidak boleh diisi sebelum benar-benar diuji. Pada langkah dokumentasi ini tes aplikasi tidak dijalankan karena tidak ada implementasi yang diubah.

## 14. Pertanyaan terbuka untuk persetujuan

Keputusan inti pengguna pada bagian 1 sudah tetap. Yang masih perlu dipastikan adalah rincian berikut, bukan mengulang pertanyaan RT/RW atau apakah Baru terlihat di Peta:

1. Apakah usulan fallback **admin kota bila admin kecamatan tidak ada** disetujui? Siapa operator yang menyiapkan akun/cakupan awal?
2. Siapa pemilik akun verifikator dan berapa akun per kelurahan untuk demo? Usulan antrean bersama mendukung lebih dari satu tanpa penugasan permanen per laporan.
3. Apakah usulan maksimal **3 penerusan + 3 pemindahan**, larangan kembali ke kelurahan yang pernah meneruskan, serta keputusan akhir oleh admin sudah sesuai?
4. Cakupan layanan petugas dipilih pada kota/kecamatan/kelurahan mana, dan bagaimana menyelesaikan tugas lama yang tidak cocok setelah pemetaan?
5. Apakah pemilihan manual di luar poligon boleh diverifikasi dengan catatan pemeriksa karena data indikatif? Apa batas tanggung jawab untuk laporan yang ternyata di luar kota?
6. Apakah admin kota boleh mengangkat admin kecamatan, atau seluruh pengangkatan admin tetap melalui operator terpercaya? Peran/cakupan sendiri tetap tidak dapat diubah.
7. Apakah verifikator perlu melihat rekap kelurahannya selain antrean? Admin kota/kecamatan tetap mendapatkan rekap sesuai cakupan.
8. Apakah privasi Ditolak juga diwajibkan untuk **berkas foto**? Jika ya, migrasi bucket private/signed URL dan URL lama menjadi pekerjaan tambahan yang harus disetujui.
9. Apakah CSV tetap sembilan kolom PRD atau ditambah identitas wilayah? Apakah rekap memerlukan periode tertentu/zona waktu lokal, dan apakah analitik waktu respons dikerjakan setelah alur wilayah stabil?
10. Kapan pemutusan kompatibilitas APK lama dilakukan, siapa yang memutuskan pemetaan laporan ambigu, dan akun admin lama mana yang ditetapkan pada cakupan masing-masing?

**Batas langkah ini:** hanya menyusun `docs/REVISI_WILAYAH.md`. Tidak membuat migrasi SQL, mengimpor data ke Supabase, mengganti RLS/trigger, mengubah kode/PRD, memasang APK, atau menjalankan deployment. Implementasi menunggu persetujuan pengguna.
