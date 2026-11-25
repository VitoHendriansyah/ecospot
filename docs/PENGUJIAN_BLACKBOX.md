# Pengujian black-box EcoSpot

Dokumen rencana dan lembar pencatatan **pengujian manual pada APK release**. Dokumen ini tidak menyatakan kasus sudah dijalankan atau lulus.

## Acuan dan penomoran

- BB-001 sampai BB-022 mempertahankan urutan dan tujuan 22 kasus proposal Tabel 19 (PDF halaman64-65; halaman tercetak57-58).
- BB-023 sampai BB-046 adalah tambahan untuk batas, kegagalan jaringan, hak akses, data admin/petugas, radius dan validasi.
- TG-001 sampai TG-008 untuk tema; PL-001 sampai PL-016 untuk poin/lencana P2 yang sudah disepakati.
- Acuan perincian: [PRD](PRD.md), [mode gelap](MODE_GELAP.md), [prestasi pelapor](PRESTASI_PELAPOR.md), dan [radius](FILTER_RADIUS.md). Pencarian memakai Cari/Enter; penugasan melalui tab Penugasan; ekspor Android melalui lembar berbagi.
- **Perbedaan aturan akses:** BB-029 merekam kriteria tambahan pengguna bahwa membuka laporan bukan tugas harus ditolak. Ini bertentangan dengan klarifikasi PRD17Oktober yang mengizinkan baca laporan umum non-Ditolak tetapi melarang perubahan oleh petugas yang tidak ditugaskan. Konflik ditulis di Catatan dan perlu disepakati sebelum menilai kelulusan; dokumen tidak mengubah kode/RLS. BB-030 menguji larangan perubahan yang sudah disepakati.

## Lingkungan uji

Isi sendiri untuk setiap putaran pengujian; gandakan tabel jika berganti perangkat/build. Seluruh nilai di bawah sengaja kosong.

| Komponen | Isian penguji |
| --- | --- |
| Merek/model perangkat | |
| Versi Android / API | |
| Versi aplikasi / build number | |
| Nama dan lokasi APK release yang dipasang | |
| SHA-256 APK release | |
| Tanggal pengujian | |
| Nama penguji | |
| Jaringan yang dipakai | |
| Proyek/lingkungan Supabase uji | |
| Migrasi/configuration yang digunakan | |
| Perangkat/sesi kedua untuk admin/petugas/push | |
| Aplikasi tujuan berbagi CSV | |

## Cara mengisi hasil

1. Pasang APK **release yang benar-benar akan dinilai/dibagikan**. Isi identitas lingkungan dan catat ID data uji sebelum mencoba.
2. Hanya pengujian manual pemilik/penguji pada APK release ini yang boleh menjadi sumber Hasil aktual. Jangan menyalin hasil tes otomatis, hasil audit, screenshot rancangan, atau konfirmasi build sebelumnya.
3. Hasil aktual, Status, Tanggal uji, dan Penguji pada seluruh baris kasus sengaja **kosong**, bukan tanda lulus/gagal. Setelah melakukan kasus, tulis apa yang benar-benar terjadi lalu isi Status dengan Sesuai atau Tidak sesuai. Jika belum diuji, biarkan empat kolom tersebut kosong.
4. Catatan berisi sumber, prasyarat, atau langkah pembanding; bukan hasil. Tambahkan ID bukti/screenshot/log yang sudah disamarkan setelah pengujian. Jangan mencantumkan sandi, JWT, token FCM, atau secret.
5. Untuk baris dengan beberapa variasi, isi hasil tiap variasi atau gandakan baris dengan akhiran a/b/c; jangan menyimpulkan seluruh kasus dari satu variasi.
6. Beberapa persyaratan penolakan database tidak dapat dibuktikan hanya dari tombol APK. Jalankan request API **secara manual** sebagai pelengkap sesi APK release, memakai JWT akun uji yang sama dan public/publishable key. Catat respons serta perubahan data yang benar-benar terjadi. Jangan memakai service_role atau SQL Editor sebagai pengganti hak Warga/Petugas. Inspeksi read-only oleh pemilik boleh menjadi bukti pendamping, bukan sumber klaim penolakan RLS.
7. Untuk poin, catat baseline dan muat ulang/buka ulang kartu Profil setelah perubahan data. Tidak mengasumsikan kartu Prestasi selalu diperbarui otomatis oleh Realtime.

## Data uji dan prasyarat

| Kode | Persiapan |
| --- | --- |
| W0 | Warga baru tanpa laporan untuk baseline nol |
| W1 / W2 | Dua Warga berbeda; saling mendukung/mengomentari tanpa memakai identitas yang sama |
| A1 | Admin penguji; jangan menurunkan satu-satunya admin |
| P1 / P2 | Dua Petugas berbeda untuk membandingkan penugasan dan hak perubahan |
| L1 | Laporan W1 untuk alur Baru -> Diverifikasi -> Diproses -> Selesai |
| L2 | Laporan Baru terpisah milik W1 untuk Ditolak |
| L3 | Laporan W2 yang ditugaskan P2, untuk diuji oleh P1 |
| Fixture batas jarak | Koordinat terukur49/51m dan batas1/3/5km; tidak memakai perkiraan GPS; tidak ada pembanding lain yang mengganggu |
| Fixture statistik/poin | Dataset terisolasi atau baseline lengkap; nama akun/ID dan jumlah/status/dukungan dicatat sebelum uji |
| Foto dan teks | Foto kamera/galeri; teks300/301 dan500/501 karakter; gambar bukti sebelum/sesudah |
| Layanan | Migrasi yang diperlukan sudah diterapkan; Firebase/FCM dan OAuth release dikonfigurasi; izin notifikasi tersedia |

Gunakan akun/data uji milik penguji. Dataset boleh disiapkan terpisah, tetapi jalur utama BB-010/016/018/019 tetap melalui aplikasi dengan tiga akun. Dukungan batas20 membutuhkan pengguna lain yang berbeda, bukan pengulangan tombol dari satu akun. Jangan menghapus data demo atau draf penting untuk menyiapkan kasus tanpa cadangan.

## A. Kasus proposal Tabel 19 (22 kasus)

| ID | Fitur | Skenario | Data uji | Hasil diharapkan | Hasil aktual | Status | Catatan | Tanggal uji | Penguji |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| BB-001 | Registrasi | Daftar dengan data valid | Nama Warga Uji; email baru; sandi minimal 8 karakter | Akun dibuat sebagai Warga dan masuk ke Peta; nama profil sesuai. |  |  | Proposal Tabel 19 nomor 1; siapkan email yang belum terdaftar. |  |  |
| BB-002 | Registrasi | Daftar memakai email yang sudah terdaftar | Email akun W1 yang sudah ada; nama dan sandi valid | Pesan email sudah terdaftar tampil; tidak membuat akun/profil ganda. |  |  | Proposal nomor 2; gunakan email biasa, bukan hanya akun Google. |  |  |
| BB-003 | Login email | Masuk dengan email dan sandi benar pada tiga peran | W1, A1, P1 dengan sandi masing-masing | Warga masuk Peta, Admin ke dashboard, Petugas ke Tugas; nama/peran sesuai. |  |  | Proposal nomor 3; lakukan terpisah untuk setiap peran dan catat bukti tiap peran. |  |  |
| BB-004 | Login email | Masuk menggunakan sandi salah | Email W1 valid; sandi sengaja salah | Pesan email atau sandi tidak sesuai; tetap di Login tanpa sesi baru. |  |  | Proposal nomor 4. |  |  |
| BB-005 | Login Google | Pilih akun Google untuk masuk | Akun Google penguji; konfigurasi SHA-1 release dan provider aktif | Pilihan akun dapat diselesaikan; masuk aplikasi dengan peran profiles; akun baru menjadi Warga. |  |  | Proposal nomor 5; uji di APK release bertanda tangan proyek. |  |  |
| BB-006 | Peta dan GPS | Buka peta dengan izin lokasi diberikan | GPS aktif; izin lokasi diizinkan; data laporan campuran | Peta terpusat pada lokasi perangkat setelah lokasi diperoleh; marker sesuai koordinat dan warna status. |  |  | Proposal nomor 6; tekan Lokasi saya bila izin belum pernah diminta. |  |  |
| BB-007 | Peta dan GPS | Tolak izin lokasi | Izin belum diberikan; pilih Tolak; GPS boleh aktif | Peta tetap terbuka di pusat Tanjungpinang dengan penjelasan; pencarian/manual tetap tersedia. |  |  | Proposal nomor 7; jangan menghapus data aplikasi yang masih menyimpan draf penting. |  |  |
| BB-008 | Cari alamat | Ketik nama tempat, tekan Cari/Enter, pilih hasil | Kueri Tanjungpinang atau alamat yang dikenali Nominatim | Daftar maksimal 5 hasil tampil; memilih hasil memusatkan peta ke koordinat pilihan. |  |  | Proposal nomor 8; Cari/Enter dan memilih hasil mengikuti klarifikasi PRD, tanpa autocomplete. |  |  |
| BB-009 | Filter peta | Pilih status Diproses | Laporan Baru, Diverifikasi, Diproses, Selesai; radius Semua; semua jenis | Hanya marker Diproses berwarna oranye tampil; status lain tersaring. |  |  | Proposal nomor 9; istilah Proses pada proposal berarti Diproses. |  |  |
| BB-010 | Buat laporan | Kirim semua isian lengkap | W1; 1 foto; lokasi valid tanpa laporan aktif dalam 50 m; jenis Plastik; volume Sedang; deskripsi | Satu laporan dan foto tersimpan; status Baru; kembali ke peta dengan marker merah. |  |  | Proposal nomor 10; catat ID laporan sebagai L1 untuk pengujian lanjutan. |  |  |
| BB-011 | Buat laporan | Kirim tanpa foto | W1; 0 foto; lokasi/jenis/volume valid | Validasi menolak pengiriman dengan pesan foto wajib; tidak ada laporan baru tersimpan. |  |  | Proposal nomor 11. |  |  |
| BB-012 | Cek duplikat | Kirim di dekat laporan aktif | Satu laporan aktif berjarak sekitar 30 m; form lengkap | Dialog laporan dekat tampil; Dukung laporan itu menambah dukungan tanpa laporan baru; Tetap kirim membuat laporan baru. |  |  | Proposal nomor 12; uji dua pilihan dalam percobaan terpisah. |  |  |
| BB-013 | Draf offline | Kirim tanpa internet lalu sambungkan kembali | W1; form lengkap; tidak ada duplikat; Wi-Fi/data mati; kemudian online | Pengiriman gagal jaringan tersimpan sebagai draf Menunggu kirim di Riwayat; draf bertahan saat buka ulang; online mengirim satu kali dan menghapus draf setelah sukses. |  |  | Proposal nomor 13; matikan kedua sumber internet; sinkronisasi saat aplikasi aktif/dibuka. |  |  |
| BB-014 | Dukungan | Tekan Saya juga melihat ini dua kali | W2 pada laporan L1 milik W1; catat support_count awal | Penekanan pertama menambah satu dukungan; kedua menampilkan pesan sudah mendukung; jumlah tidak bertambah lagi. |  |  | Proposal nomor 14; pilih akun yang belum pernah mendukung L1. |  |  |
| BB-015 | Komentar | Kirim komentar valid | W2; L1; teks Lokasi terlihat dari jalan utama | Komentar tersimpan dan tampil di Detail dengan nama/waktu yang sesuai; tidak ganda. |  |  | Proposal nomor 15; baca kembali melalui sesi W1. |  |  |
| BB-016 | Verifikasi | Admin memverifikasi laporan Baru | A1; L1 Baru milik W1; notifikasi W1 aktif | Status menjadi Diverifikasi; status_logs mencatat perubahan; pelapor menerima notifikasi. |  |  | Proposal nomor 16; A1 dan W1 pada sesi berbeda. |  |  |
| BB-017 | Tolak laporan | Admin menolak dengan alasan | A1; L2 Baru milik W1; alasan Foto tidak menunjukkan sampah | Status Ditolak; alasan tersimpan dan terlihat oleh pelapor/admin; perubahan tercatat pada linimasa. |  |  | Proposal nomor 17; jangan memakai L1 yang sudah Diverifikasi. |  |  |
| BB-018 | Penugasan | Admin memilih petugas untuk laporan Diverifikasi | A1; L1 Diverifikasi; petugas P1 | assigned_to menjadi P1; laporan muncul di Tugas P1; status tetap Diverifikasi. |  |  | Proposal nomor 18; gunakan tab Penugasan, sesuai alur aplikasi. |  |  |
| BB-019 | Status dan foto bukti | Petugas memulai dan menyelesaikan tugas | P1; L1 ditugaskan kepadanya; satu foto bukti sesudah | Mulai Tangani mengubah ke Diproses; Selesaikan dengan bukti mengubah ke Selesai; foto sebelum/sesudah dan linimasa dapat dilihat. |  |  | Proposal nomor 19; jalankan setelah BB-018, dengan W1/A1/P1 berbeda akun. |  |  |
| BB-020 | Hak akses admin | Warga mencoba mengakses fitur admin | W1; halaman/permintaan admin tanpa hak Admin | Fitur admin tidak tersedia untuk Warga; operasi admin tidak dapat dilakukan. |  |  | Proposal nomor 20; pemeriksaan API pelengkap memakai JWT W1, bukan service_role. |  |  |
| BB-021 | Ekspor CSV | Admin mengekspor data laporan | A1; data campuran termasuk belum ditugaskan dan Ditolak | CSV dapat dibagikan/disimpan dan dibuka; kolom id,tanggal,jenis,volume,status,lat,lng,pelapor,petugas sesuai data; petugas kosong jika belum ditugaskan. |  |  | Proposal nomor 21; pilih aplikasi tujuan/simpan dari lembar berbagi Android, bukan mengasumsikan otomatis masuk Downloads. |  |  |
| BB-022 | Notifikasi status | Ubah status saat aplikasi pelapor berada di latar belakang/tertutup normal | W1 login di Android dengan izin notifikasi aktif; A1/P1 mengubah status laporan W1 | Push diterima pelapor; mengetuk membuka Detail laporan yang benar sesuai hak akses. |  |  | Proposal nomor 22; ulangi untuk Home dan tertutup normal, bukan Force stop; catat dua percobaan. |  |  |

## B. Kasus tambahan (24 kasus)

| ID | Fitur | Skenario | Data uji | Hasil diharapkan | Hasil aktual | Status | Catatan | Tanggal uji | Penguji |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| BB-023 | Batas duplikat 49 m | Kirim tepat di dalam batas 50 m | Satu laporan aktif pada jarak 49 m dari pin; tidak ada laporan aktif lain | Dialog duplikat tampil sebelum pengiriman. |  |  | Jarak disiapkan dari koordinat terukur/PostGIS, bukan perkiraan jari/GPS; laporan Selesai/Ditolak tidak menjadi pembanding. |  |  |
| BB-024 | Batas duplikat 51 m | Kirim tepat di luar batas 50 m | Satu laporan aktif pada jarak 51 m dari pin; tidak ada laporan aktif lain dalam 50 m | Tidak muncul dialog duplikat dari laporan tersebut; pengiriman dapat dilanjutkan. |  |  | Gunakan fixture terpisah dari BB-023 agar titik 49 m tidak mengganggu. |  |  |
| BB-025 | GPS mati pada form | Buka Buat laporan saat GPS mati lalu pilih lokasi manual | W1; GPS mati; foto/jenis/volume valid; pilih titik pada mini-map | Pesan GPS/lokasi tampil dengan pilihan pengaturan/manual; setelah pin dipilih lokasi valid dan laporan dapat dikirim. |  |  | Uji juga percobaan Kirim sebelum pin dipilih: harus ditolak karena lokasi belum valid. |  |  |
| BB-026 | Unggah bukti gagal | Putuskan jaringan setelah memilih foto sesudah lalu Selesaikan | P1; tugas Diproses; foto bukti dipilih; Wi-Fi/data mati | Kegagalan ditampilkan; status tetap Diproses, tidak ada log Selesai; foto tetap untuk retry selama halaman terbuka; setelah online dapat dicoba kembali. |  |  | Pastikan semua jaringan mati; periksa status dari sesi lain; jangan menutup proses untuk klaim persistensi foto bukti. |  |  |
| BB-027 | Transisi status ilegal | Kirim perubahan Baru langsung Selesai dan Selesai kembali Diproses | Laporan uji pada dua status tersebut; JWT A1/P1 sesuai percobaan; request REST manual | Database menolak transisi di luar aturan; status lama dan linimasa tidak berubah. |  |  | Uji API manual pelengkap APK release; bukan SQL Editor/service_role. Catat respons dan keadaan sesudah, bukan hanya HTTP code. |  |  |
| BB-028 | Peran Warga | Warga mencoba mengubah profiles.peran miliknya menjadi admin | W1; PATCH profiles miliknya dengan peran admin melalui JWT W1 | Database menolak; peran tetap Warga setelah login/muat ulang; fitur admin tetap tidak tersedia. |  |  | Uji API manual diperlukan karena UI Warga tidak menyediakan ubah peran; jangan tulis JWT pada dokumen. |  |  |
| BB-029 | Akses laporan bukan tugas | Petugas membuka laporan yang ditugaskan kepada petugas lain | P1; L3 non-Ditolak milik W2, assigned_to=P2; buka dari peta/detail | Akses membuka laporan bukan tugasnya ditolak, sesuai kriteria tambahan yang diminta pada dokumen ini. |  |  | KONFLIK SPESIFIKASI: klarifikasi PRD 17 Oktober mengizinkan membaca laporan umum non-Ditolak, hanya melarang perubahan. Kriteria baris ini berbeda dari acuan yang disepakati; konfirmasikan aturan sebelum menilai kelulusan. Tidak mengubah aplikasi/RLS melalui dokumen ini. |  |  |
| BB-030 | Ubah tugas orang lain | Petugas mencoba memulai/menyelesaikan laporan assigned_to petugas lain | P1; L3 assigned_to=P2; JWT P1; status Diverifikasi/Diproses | Tidak ada aksi penanganan yang sah untuk P1; perubahan melalui API ditolak/tidak mengubah baris; status dan log tetap. |  |  | Ini pembatasan perubahan yang memang ditetapkan PRD; baca laporan umum mengikuti catatan BB-029. |  |  |
| BB-031 | Logout dan sesi/FCM | Keluar melalui Profil, lalu buka ulang aplikasi | W1 Android; sesi dan token FCM sudah terdaftar; jaringan aktif | Konfirmasi Batal membatalkan logout; konfirmasi Keluar menghapus token akun di server dan sesi lokal; buka ulang menuju Login. |  |  | Periksa token null secara privat tanpa menyalin nilainya; lakukan ketika tidak ada perangkat Android lain memakai akun sama. |  |  |
| BB-032 | Statistik admin | Bandingkan rekap dengan dataset yang diketahui, termasuk kategori nol | A1; masing-masing 1 Baru/Diverifikasi/Diproses/Selesai/Ditolak; 2 Plastik, 1 Organik, 1 Rumah tangga, 1 Lainnya | Total 5; tiap status 1; jenis sesuai 2/1/1/1; Konstruksi/Elektronik 0; total Selesai 1. |  |  | Gunakan dataset terisolasi atau sesuaikan ekspektasi dengan seluruh data awal yang dicatat; reset filter peta tidak mengubah cakupan statistik. |  |  |
| BB-033 | Kelola pengguna | Cari pengguna, ubah Warga menjadi Petugas, lalu login sebagai pengguna itu | A1; W2 bernama Warga Uji Dua; cari nama dan ID W2 | Hasil pencarian sesuai; ubah peran setelah konfirmasi tersimpan; setelah sesi diperbarui W2 mendapat halaman/hak Petugas. |  |  | Cari berdasarkan nama/ID, bukan email auth; kembalikan peran fixture setelah pengujian terkait selesai. |  |  |
| BB-034 | Perlindungan admin sendiri | Admin mencoba menurunkan perannya sendiri | A1; pilih peran Warga/Petugas untuk A1 atau coba PATCH dengan JWT A1 | Perubahan tidak diizinkan; A1 tetap Admin; pesan jelas; tidak kehilangan akses. |  |  | Jangan mengubah peran melalui SQL Editor untuk pengujian ini. |  |  |
| BB-035 | Daftar tugas petugas | Buka Tugas dan pindah filter status | P1; tugasnya pada Diverifikasi/Diproses/Selesai; tugas lain P2 dan laporan belum ditugaskan | Hanya assigned_to=P1 tampil; filter chip mendatar menampilkan status yang dipilih; tugas P2/belum ditugaskan tidak masuk. |  |  | Pastikan ketiga status punya contoh dan catat ID sebelum mulai. |  |  |
| BB-036 | Ditolak untuk admin/pelapor | Buka laporan Ditolak melalui tab admin dan Riwayat pelapor | A1 dan W1; dua laporan Ditolak milik W1 dengan waktu berbeda dan alasan | A1 melihat daftar Ditolak terbaru di atas; W1 melihat laporan miliknya di Riwayat; Detail menampilkan alasan dan linimasa. |  |  | Uji dengan dua akun terpisah; laporan Ditolak tidak tampil pada peta umum bahkan untuk admin/pelapor. |  |  |
| BB-037 | Ditolak untuk pihak lain | Coba baca laporan Ditolak, foto metadata, dan log dari akun lain | W2 bukan pelapor; P1 bukan pelapor; ID laporan Ditolak W1; JWT masing-masing untuk API | Laporan Ditolak tidak ada di peta/daftar umum; Detail tidak dapat dibaca; query reports/report_photos/status_logs tidak mengembalikan data terlarang. |  |  | Periksa RLS dengan JWT biasa, bukan service_role/SQL Editor. Tautan berkas Storage publik yang sudah diketahui bukan uji kerahasiaan file; PRD memakai bucket publik. |  |  |
| BB-038 | Alasan penolakan wajib | Admin menekan Tolak tanpa alasan lalu mengisi alasan | A1; satu laporan Baru; alasan kosong/spasi lalu teks valid | Alasan kosong ditolak tanpa perubahan status/log; setelah alasan valid barulah Ditolak dan tercatat. |  |  | Gunakan laporan baru yang berbeda dari laporan yang sudah ditolak. |  |  |
| BB-039 | Riwayat dan Detail | Buka Riwayat dan Detail pada beberapa status | W1 dengan laporan Baru/Diproses/Selesai/Ditolak; W2 dengan laporan lain; satu draf W1 | Riwayat hanya milik W1 dan terbaru di atas, draf di atas; Detail memuat foto, mini-map, jenis/volume/deskripsi, linimasa; Selesai sebelum/sesudah berdampingan; Ditolak beralasan. |  |  | Untuk linimasa lengkap gunakan laporan W1; Warga lain tidak memiliki hak log penanganan yang sama menurut RLS. |  |  |
| BB-040 | Cluster dan warna marker | Zoom keluar dan ketuk cluster lalu marker | Laporan berdekatan pada Baru/Diverifikasi/Diproses/Selesai | Cluster berangka terbentuk dan dapat dibuka; marker merah/biru/oranye/hijau; ketuk marker membuka ringkasan lalu Detail; atribusi OSM terlihat. |  |  | Bedakan cluster lebih besar dan berangka dari marker Selesai hijau; Ditolak tidak tampil. |  |  |
| BB-041 | Radius peta 1/3/5 km | Pilih setiap radius dengan titik uji di kedua sisi batas | Pusat tetap; titik pada 999/1001 m, 2999/3001 m, 4999/5001 m; status non-Ditolak | 1 km menyertakan 999 m dan mengecualikan 1001 m; 3 km menyertakan 2999 m dan mengecualikan 3001 m; 5 km menyertakan 4999 m dan mengecualikan 5001 m. |  |  | Periksa pasangan batas pada tiap radius, bukan menganggap titik 1001 m tetap di luar saat radius 3 km. Ukur jarak dari pusat yang sama. |  |  |
| BB-042 | Gabungan filter | Gabungkan radius, status Selesai, dan jenis Plastik; lalu pilih Semua dan Reset | Pusat valid; radius 1 km; data Selesai Plastik di dalam/luar radius serta status/jenis lain | Hanya irisan ketiga filter tampil; Selesai tetap didukung; Semua menghapus batas radius tetapi mempertahankan status/jenis; Reset menghapus semua filter. |  |  | Ditolak tetap tidak tampil pada semua kombinasi. |  |  |
| BB-043 | Pusat radius | Pilih hasil pencarian lalu hapus pencarian untuk kembali ke GPS | Lokasi GPS A valid; hasil pencarian B jauh dari A; radius aktif | Radius memakai B ketika hasil dipilih; setelah dihapus memakai A; menggeser kamera saja tidak mengganti pusat radius. |  |  | Catat koordinat A/B; tanpa GPS valid setelah pencarian dihapus berlaku BB-044. |  |  |
| BB-044 | Radius tanpa lokasi | Buka filter tanpa GPS valid dan tanpa hasil pencarian | Izin/GPS tidak tersedia; tidak ada hasil pencarian dipilih | Pilihan 1/3/5 km nonaktif dengan penjelasan; Semua, filter status/jenis, dan peta tetap dapat digunakan. |  |  | Lokasi bawaan Tanjungpinang tidak dianggap GPS valid. |  |  |
| BB-045 | Batas form dan media | Pilih 1 lalu 3 foto, coba tambah foto ke-4; uji deskripsi 300/301 karakter | W1; kamera/galeri; foto besar; lokasi/enum valid; dua deskripsi terukur | Maksimum 3 foto; foto diproses menjadi JPEG dengan sisi terpanjang <=1280 px; 300 karakter diterima, karakter ke-301 dicegah atau ditolak. |  |  | Periksa dimensi hasil unggahan bila menguji kompresi; jangan menganggap kualitas 80 menjamin semua berkas <=500 KB. |  |  |
| BB-046 | Batas komentar | Uji komentar kosong/spasi, 500 karakter dan 501 karakter | W1/W2; laporan dapat dibaca; string dengan panjang terukur | Kosong/spasi ditolak; 500 karakter dapat dikirim; karakter ke-501 dicegah/ditolak; tidak ada komentar ganda. |  |  | Gunakan percobaan terpisah; catat apabila input membatasi sebelum tombol Kirim. |  |  |

## C. Mode gelap (8 kasus)

| ID | Fitur | Skenario | Data uji | Hasil diharapkan | Hasil aktual | Status | Catatan | Tanggal uji | Penguji |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TG-001 | Tema default | Buka Profil tanpa preferensi tema yang tersimpan | Instalasi/data aplikasi uji bersih; sistem awal Terang, lalu Gelap | Pilihan awal Ikuti sistem; tema mengikuti sistem pada kedua keadaan. |  |  | Jangan menghapus data yang menyimpan draf penting; gunakan perangkat/profil uji bersih. |  |  |
| TG-002 | Pilihan eksplisit | Pilih Gelap lalu Terang saat tema sistem berlawanan | W1; sistem Terang lalu pilih Gelap; sistem Gelap lalu pilih Terang | Tema aplikasi mengikuti pilihan eksplisit, bukan sistem; isi layar tetap terbaca. |  |  | Periksa perubahan langsung tanpa perlu login ulang. |  |  |
| TG-003 | Persistensi tema | Pilih Gelap, tutup/buka proses; ulangi untuk Terang dan Ikuti sistem | Tiga pilihan diuji terpisah; cold start APK release | Pilihan tersimpan dan diterapkan pada frame Flutter pertama; tidak kembali ke pilihan sebelumnya. |  |  | Amati sejak aplikasi mulai; splash native mengikuti konfigurasi Android, bedakan dari frame Flutter. |  |  |
| TG-004 | Perubahan tema sistem | Aktifkan Ikuti sistem lalu ubah tema Android | Aplikasi terbuka dan kemudian pada latar belakang; Android Terang/Gelap | Saat aplikasi aktif/dilanjutkan, tema mengikuti Android; pilihan tersimpan tetap Ikuti sistem. |  |  | Ulangi dengan pilihan eksplisit untuk memastikan tidak ikut berubah. |  |  |
| TG-005 | Profil semua peran | Ubah tema dan buka/tutup dropdown pada tiga peran | W1, P1, A1; layar kecil; Terang dan Gelap | Bagian Tampilan tersedia pada satu layout Profil bersama; kebijakan/notifikasi dapat dibuka/tutup; Keluar tetap di bawah dan tidak tertutup navigasi. |  |  | Prestasi hanya Warga; jangan mengharapkan kartu tersebut pada Petugas/Admin. |  |  |
| TG-006 | Keterbacaan layar | Jelajahi seluruh layar dalam mode Gelap | Login, Register, Peta, Buat laporan, Riwayat/draf, Detail, Tugas/detail tugas, lima tab admin, Profil | Teks, ikon, kartu, input dan fokus dapat dibaca; tidak ada konten penting hilang/terpotong. |  |  | Centang daftar layar pada Catatan saat diuji; lakukan pemeriksaan pembanding dalam Terang. |  |  |
| TG-007 | Marker, logo dan peta | Lihat peta/mini-map serta buka ringkasan pada Terang dan Gelap | Empat status non-Ditolak, cluster, FAB SVG, atribusi OSM | Warna status tetap merah/biru/oranye/hijau, tepi putih tetap; cluster dibedakan; logo/FAB dan atribusi terbaca; label tile OSM tetap jelas. |  |  | Tile OSM boleh tetap terang; itu bukan kegagalan tema. |  |  |
| TG-008 | Dialog dan umpan balik | Buka dialog logout/duplikat/tolak, dropdown/input, snackbar sukses/error pada Gelap | W1/A1/P1 sesuai aksi; data uji valid dan invalid; keyboard terbuka | Judul/isi/tombol, pesan kesalahan, placeholder dan teks input memiliki kontras terbaca; aksi tetap dapat digunakan. |  |  | Uji juga teks yang sedang diketik saat mengganti tema; jangan isi hasil dari screenshot mockup. |  |  |

## D. Poin dan lencana (16 kasus)

| ID | Fitur | Skenario | Data uji | Hasil diharapkan | Hasil aktual | Status | Catatan | Tanggal uji | Penguji |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| PL-001 | Poin awal | Buka Prestasi Pelapor pada akun tanpa laporan/dukungan | W0 Warga baru; tidak ada laporan miliknya | Total poin 0; terverifikasi 0; semua lencana redup; kurang 1 laporan untuk Pelapor Pertama. |  |  | Catat baseline; jangan memakai akun dengan data lama untuk ekspektasi nol. |  |  |
| PL-002 | Poin verifikasi | Bandingkan sebelum/sesudah satu laporan Baru diverifikasi | W1; satu laporan tanpa dukungan; A1 memverifikasi | Baru bernilai 0; setelah Diverifikasi total dari laporan itu 10 dan jumlah terverifikasi 1. |  |  | Muat ulang/buka ulang Prestasi setelah perubahan; tidak mengandalkan Realtime pada kartu Profil. |  |  |
| PL-003 | Poin Diproses | Petugas mulai menangani laporan yang sudah diverifikasi | Laporan dari PL-002 ditugaskan P1; tanpa dukungan | Kontribusi tetap 10, bukan 20; jumlah terverifikasi tetap 1. |  |  | Tidak ada penambahan 10 berulang pada tiap transisi. |  |  |
| PL-004 | Bonus Selesai | Petugas menyelesaikan laporan dengan foto bukti | Laporan dari PL-003; tanpa dukungan; P1 mengunggah bukti | Kontribusi menjadi 15, yaitu 10 verifikasi +5 selesai; jumlah terverifikasi tetap 1. |  |  | Muat ulang berkali-kali: poin tidak bertambah lagi hanya karena dibaca ulang. |  |  |
| PL-005 | Dukungan pengguna lain | Dukung satu laporan Baru dari akun lain lalu coba dukung lagi | Laporan W1 tanpa dukungan; W2 mendukung sekali dan menekan lagi | Kontribusi laporan Baru naik 1; dukungan kedua W2 tidak menambah poin/count lagi. |  |  | Dukungan pada Baru tetap bernilai sesuai keputusan pengguna, walau belum mendapat 10 poin verifikasi. |  |  |
| PL-006 | Dukungan sendiri | Pelapor mendukung laporan miliknya | W1 mendukung laporan W1; catat baseline | Poin tidak naik karena dukungan sendiri; support_count mengikuti fitur dukungan lama. |  |  | Jangan menyamakan support_count total dengan dukungan yang berhak menjadi poin. |  |  |
| PL-007 | Batas dukungan per laporan | Tambahkan dukungan lain melewati batas | Satu laporan Baru W1; 19, lalu 20, lalu 21 akun lain yang berbeda mendukung | Poin dukungan berturut-turut 19, 20, 20; dukungan ke-21 tidak memberi poin tambahan. |  |  | Gunakan akun berbeda/fixture terukur; jangan menekan 21 kali dari akun yang sama. |  |  |
| PL-008 | Batas terpisah tiap laporan | Bandingkan dua laporan yang masing-masing punya >20 dukungan lain | W1; dua laporan Baru; tiap laporan 21 pendukung lain | Masing-masing maksimal 20; total dukungan yang menjadi poin 40, bukan dibatasi 20 untuk seluruh akun. |  |  | Siapkan data terukur; tidak ada poin verifikasi dalam fixture Baru ini. |  |  |
| PL-009 | Poin Ditolak | Tolak laporan Baru yang sebelumnya mendapat dukungan | W1; laporan Baru dengan 3 dukungan lain dan 1 dukungan sendiri; A1 menolak beralasan | Kontribusi laporan tersebut menjadi 0; tidak menambah jumlah terverifikasi/lencana. |  |  | Sebelum ditolak kontribusi 3; gunakan alur Baru -> Ditolak, bukan transisi ilegal dari Diverifikasi. |  |  |
| PL-010 | Akumulasi beberapa laporan | Bandingkan total dengan perhitungan dataset tetap | Warga uji: Baru +2 dukungan lain; Diverifikasi +1; Diproses +0; Selesai +3; Ditolak +4 | Total 2+11+10+18+0 =41; jumlah terverifikasi 3; Pelapor Pertama diraih, Pelapor Aktif belum. |  |  | Self-support jika ada tidak masuk angka dukungan lain; isolasikan dari laporan tambahan. |  |  |
| PL-011 | Lencana pertama | Naikkan jumlah laporan terverifikasi dari 0 menjadi 1 | Warga uji dengan 0 lalu 1 laporan pada Diverifikasi/Diproses/Selesai | Pada 0 belum ada lencana; pada 1 Pelapor Pertama diraih; lencana berikutnya Pelapor Aktif, kurang 4 laporan. |  |  | Tidak menghitung jumlah status_logs sebagai jumlah laporan. |  |  |
| PL-012 | Lencana aktif | Naikkan jumlah terverifikasi dari 4 menjadi 5 | Warga uji; 4 lalu 5 laporan terverifikasi yang berbeda | Pada 4 Pelapor Aktif belum diraih, kurang 1; pada 5 diraih dan Pelapor Pertama tetap; berikutnya Penjaga Lingkungan kurang 10. |  |  | Masing-masing laporan dihitung sekali meskipun sudah Diproses/Selesai. |  |  |
| PL-013 | Lencana penjaga | Naikkan jumlah terverifikasi dari 14 menjadi 15 | Warga uji; 14 lalu 15 laporan terverifikasi yang berbeda | Pada 14 kurang 1 untuk Penjaga Lingkungan; pada 15 ketiga lencana diraih, tidak ada target lencana berikutnya. |  |  | Periksa ikon/nama, jumlah terverifikasi, dan akhir progres. |  |  |
| PL-014 | Progres ke lencana berikutnya | Baca progres pada jumlah 0,1,3,5,13,15 | Enam baseline terukur atau akun fixture terpisah | Sisa berturut-turut 1 ke Pertama, 4/2 ke Aktif, 10/2 ke Penjaga; pada 15 seluruh lencana diraih. |  |  | Jangan mengubah angka profil di klien untuk menyiapkan fixture; gunakan laporan yang diketahui. |  |  |
| PL-015 | Privasi dan peran Prestasi | Buka Profil pada dua Warga lalu Petugas/Admin | W1/W2 mempunyai total berbeda; P1 dan A1; sesi berganti | Warga hanya mendapat statistik dirinya; tidak ada data akun sebelumnya; Petugas/Admin tidak menampilkan kartu Prestasi. |  |  | Pemeriksaan RPC manual memakai JWT masing-masing bila menguji hak baca server; fungsi tidak menerima ID pengguna target. |  |  |
| PL-016 | Perhitungan di server | Coba mengirim nilai poin/lencana buatan melalui API Warga | JWT W1; PATCH kolom poin/lencana buatan atau ubah status sendiri untuk menambah nilai | Tidak ada kolom poin/lencana yang dapat ditulis klien; perubahan tidak sah ditolak dan total tetap berasal dari data reports/report_supports. |  |  | Uji API manual pendamping APK release; jangan memakai SQL Editor berhak tinggi untuk membuktikan penolakan klien. |  |  |

## Keterlacakan KF -> UC -> ID kasus uji

Kode KF dan UC mengikuti proposal Tabel2/Tabel7, bukan kode baru yang dibuat dari nomor kasus. Rentang ID bersifat inklusif. BB-029 tetap tercatat agar konflik aturan akses tidak tersembunyi.

| KF | Kebutuhan | UC | ID kasus uji |
| --- | --- | --- | --- |
| KF-01 | Registrasi, login dan akses akun | UC-01, UC-02 | BB-001–BB-005, BB-020, BB-028, BB-031 |
| KF-02 | Form laporan, foto dan lokasi | UC-04, UC-05, UC-06 | BB-010, BB-011, BB-025, BB-045 |
| KF-03 | Peta, cluster, pencarian dan filter | UC-03, UC-12 | BB-006–BB-009, BB-040–BB-044, TG-007 |
| KF-04 | Peringatan duplikat | UC-07 | BB-012, BB-023, BB-024 |
| KF-05 | Riwayat, Detail dan linimasa | UC-08 | BB-017, BB-019, BB-036, BB-037, BB-039 |
| KF-06 | Dukungan laporan | UC-09 | BB-014, PL-005–PL-009 |
| KF-07 | Komentar | UC-10 | BB-015, BB-046 |
| KF-08 | Notifikasi perubahan status | UC-11 | BB-016, BB-022, BB-031 |
| KF-09 | Draf offline | UC-13 | BB-013 |
| KF-10 | Verifikasi dan tolak | UC-14 | BB-016, BB-017, BB-027, BB-036–BB-038 |
| KF-11 | Penugasan | UC-15 | BB-018 |
| KF-12 | Statistik admin | UC-16 | BB-032 |
| KF-13 | Ekspor CSV | UC-17 | BB-021 |
| KF-14 | Kelola pengguna | UC-18 | BB-028, BB-033, BB-034 |
| KF-15 | Daftar tugas petugas | UC-19 | BB-018, BB-029, BB-030, BB-035 |
| KF-16 | Pembaruan status penanganan | UC-20 | BB-019, BB-026, BB-027, BB-030 |
| KF-17 | Foto bukti penyelesaian | UC-21 | BB-019, BB-026 |

Mode gelap dan prestasi disebut sebagai pendukung/opsional pada proposal; tidak memiliki nomor KF atau UC khusus. Keduanya tidak diberi kode KF/UC fiktif:

| Cakupan pendukung | Keterkaitan | ID kasus uji |
| --- | --- | --- |
| Tema Terang/Gelap/Ikuti sistem | Profil bersama dan pemeriksaan lintas layar; terkait tampilan Peta UC-03/UC-12 | TG-001–TG-008 |
| Poin, jumlah terverifikasi, lencana | Data laporan/dukungan/status dari KF-05, KF-06, KF-10, KF-16; UC-08, UC-09, UC-14, UC-20 | PL-001–PL-016 |

## Batas penggunaan lembar

Dokumen ini berisi **70 kasus rencana**, tanpa hasil manual yang diisi. Lembar ini tidak menggantikan checklist Realtime dua sesi pada [REALTIME.md](REALTIME.md) atau pengukuran kinerja perangkat. Menambah dokumen ini tidak menjalankan pengujian, tidak mengubah fitur, dan tidak menerapkan migrasi Supabase.
