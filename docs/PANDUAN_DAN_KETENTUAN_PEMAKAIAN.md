# EcoSpot - panduan, ketentuan pemakaian, dan pengujian

Versi 0.1.1 (build 2) | Android 8.0 ke atas | Paket rilis 15 November 2026

## 1. Memasang dan memperbarui aplikasi

Nama aplikasi tetap **EcoSpot**, nama berkas **EcoSpot.apk**, dan ID Android tetap **com.ecospot.ecospot**. Berkas baru berada dalam folder rilis tersendiri. APK/panduan lama tetap disimpan; salinan build sebelum pembaruan juga diarsipkan.

**Persiapan:** HP Android minimal 8.0 (API 26), ruang penyimpanan cukup, serta internet untuk login, memuat peta, dan mengirim data. Aktifkan GPS bila ingin memakai lokasi perangkat. Kamera/galeri dan notifikasi digunakan sesuai fitur yang dipilih.

1. Terima EcoSpot.apk dari pemilik proyek atau buka berkas dari paket EcoSpot.zip yang sudah diekstrak.
2. Buka APK. Jika Android meminta izin memasang dari pengelola berkas/aplikasi pengirim, izinkan untuk sumber tersebut lalu pilih Instal/Perbarui.
3. Jika EcoSpot release lama sudah terpasang dengan tanda tangan proyek yang sama, pasang sebagai **pembaruan**. Tidak perlu uninstall atau hapus data.
4. Buka EcoSpot, masuk dengan email atau Google. Akun baru dibuat sebagai Warga. Admin mengatur peran Petugas/Admin melalui Kelola Pengguna.
5. Periksa Profil dan peran. Berikan izin lokasi/notifikasi saat diperlukan. Pengaturan izin juga tersedia di Pengaturan Android.

**Jika pembaruan ditolak:** jangan langsung uninstall. Debug dan release mungkin memiliki tanda tangan berbeda. Hubungi pemilik proyek dan amankan draf terlebih dahulu. Jangan menonaktifkan perlindungan Android untuk memaksa pemasangan yang tidak dipercaya.

Pemasangan pembaruan biasa tidak mereset akun/laporan server. Uninstall atau Hapus data dapat menghilangkan sesi, preferensi tema, dan draf/foto lokal. Menyimpan APK versi lama hanya mencadangkan berkas pemasang, bukan database atau draf. Karena ID Android tetap, versi lama dan baru tidak berjalan berdampingan sebagai dua aplikasi. Memasang ulang versi lebih lama juga bisa ditolak Android.

**Isi paket:** EcoSpot.apk; panduan PDF ini dan sumber Markdown; YANG_PERLU_DITES.md; PENGUJIAN_BLACKBOX.md; CHECKLIST_REALTIME.md; INFO_RILIS.md; SHA256SUMS.txt. Tidak disertakan akun/sandi penguji, keystore, secret, atau konfigurasi pengembang.

## 2. Panduan Warga: peta, laporan, dan prestasi

**Peta:** marker merah = Baru, biru = Diverifikasi, oranye = Diproses, hijau = Selesai. Kelompok marker berangka dapat diketuk untuk melihat area lebih dekat. Ketuk marker untuk ringkasan, lalu buka Detail. Laporan Ditolak tidak ditampilkan di peta umum.

**Cari dan filter:** ketik alamat lalu tekan Cari/Enter dan pilih salah satu hasil. Mengetik saja tidak menjalankan pencarian. Filter dapat menggabungkan status, jenis sampah, dan radius Semua/1/3/5 km. Radius memakai hasil pencarian yang dipilih, atau GPS valid jika tidak ada hasil pilihan. Hapus pilihan pencarian untuk kembali ke GPS. Menggeser peta tidak mengubah pusat radius. Tanpa pusat valid, pilihan radius dinonaktifkan dengan penjelasan.

**Membuat laporan:**

1. Tekan tombol melayang berlogo di kanan bawah Peta.
2. Ambil/pilih 1-3 foto. Gunakan foto kondisi sebenarnya.
3. Periksa titik GPS; ketuk/geser pin pada mini-map bila perlu. Lokasi wajib ditentukan.
4. Pilih jenis sampah dan volume; isi deskripsi opsional maksimal 300 karakter.
5. Tekan Kirim sekali dan tunggu. Foto dikompres sebelum diunggah.
6. Jika ada laporan aktif dalam 50 meter, pilih Dukung laporan itu atau Tetap kirim. Jangan membuat ulang hanya karena proses sedang berjalan.

**Riwayat dan interaksi:** Riwayat memuat laporan milik sendiri, dengan draf di atas. Detail menampilkan informasi dan linimasa yang boleh diakses; laporan Ditolak milik sendiri menampilkan alasan. Selesai menampilkan foto sebelum/sesudah. Dukungan hanya satu per akun per laporan; penekanan kedua memberi pesan. Komentar maksimal 500 karakter.

**Profil:** pilih Terang, Gelap, atau Ikuti sistem melalui Tampilan. Preferensi disimpan lokal. Kebijakan data dan Notifikasi dapat dibuka/tutup. Keluar meminta konfirmasi.

**Prestasi Pelapor (Warga):** +10 per laporan yang sudah Diverifikasi/Diproses/Selesai, tanpa penambahan berulang saat Diproses; +5 tambahan ketika Selesai; +1 per dukungan pengguna lain, maksimal 20 per laporan non-Ditolak. Dukungan sendiri tidak dihitung. Ditolak bernilai 0. Lencana kumulatif pada 1/5/15 laporan terverifikasi: Pelapor Pertama, Pelapor Aktif, Penjaga Lingkungan. Muat ulang kartu untuk membaca nilai terbaru.

## 3. Panduan Admin, Petugas, jaringan, dan notifikasi

**Admin:** buka dashboard. Tab Baru untuk memeriksa laporan; Verifikasi mengubah status menjadi Diverifikasi, sedangkan Tolak memerlukan alasan. Gunakan Penugasan untuk memilih Petugas. Penugasan tidak langsung mengubah status ke Diproses. Tab Ditolak memuat laporan ditolak terbaru untuk dibuka kembali, bukan membatalkan penolakan. Statistik menampilkan jumlah per status/jenis. Ekspor CSV membuka pilihan berbagi/simpan. Pengguna menyediakan pencarian nama/ID dan ubah peran; admin tidak dapat menurunkan dirinya sendiri.

**Petugas:** buka Tugas. Daftar hanya berisi penugasan untuk akun yang sedang login dan dapat difilter menurut status. Buka tugas, tekan Mulai Tangani untuk Diproses. Untuk Selesai, pilih foto bukti sesudah lalu kirim. Jika unggah gagal, status tidak boleh menjadi Selesai; ulangi setelah jaringan pulih. Foto yang masih dipilih bukan draf bukti yang dijamin bertahan setelah proses aplikasi dimatikan.

**Hak baca:** semua peran login boleh membaca laporan umum non-Ditolak. Petugas hanya boleh mengubah tugasnya. Laporan Ditolak hanya boleh dibaca admin dan pelapor. Daftar tugas pribadi berbeda dari peta umum.

**Saat jaringan bermasalah:** jika Kirim laporan gagal karena jaringan, tunggu pesan penyimpanan draf lalu cek Menunggu kirim pada Riwayat. Foto/draf disimpan di HP per akun. Saat online dan aplikasi aktif/dibuka kembali, sinkronisasi dicoba otomatis. Draf dihapus setelah berhasil. Jika ditemukan laporan dekat, draf menunggu pilihan Dukung/Tetap kirim dari Riwayat. Hindari menghapus draf sebelum memastikan tidak diperlukan. Form yang belum ditekan Kirim bukan autosave.

**Realtime:** Peta, Detail (status/komentar), antrean admin, dan daftar tugas membaca perubahan otomatis saat layar aktif. Bila koneksi putus, aplikasi mencoba menyambung kembali dan membaca data terbaru. Tombol muat ulang tetap tersedia. Realtime bukan pengiriman laporan ketika aplikasi force-stop, dan tidak berarti semua kartu/statistik diperbarui otomatis.

**Notifikasi:** aktifkan izin Android dan opsi Notifikasi di Profil. Pelapor menerima perubahan status, petugas menerima penugasan, admin menerima laporan baru. Saat aplikasi terbuka, pemberitahuan dapat tampil di dalam aplikasi dengan aksi Buka; di latar belakang/tertutup normal menggunakan notifikasi Android. Ketuk untuk Detail. Pengiriman membutuhkan layanan/internet dan dapat dipengaruhi pengaturan baterai/perangkat. Force stop tidak termasuk jaminan pengiriman.

## 4. Ketentuan pemakaian

Ketentuan ini merupakan panduan operasional penggunaan EcoSpot versi proyek/demo. Ketentuan tidak menambahkan fitur moderasi, penghapusan, atau jaminan layanan yang belum tersedia pada aplikasi.

1. **Laporan yang benar.** Gunakan lokasi, jenis, foto, dan deskripsi sesuai pengamatan. Hindari spam, laporan palsu, komentar menyerang, atau upaya memanipulasi dukungan/poin. Untuk demo, koordinasikan data berlabel UJI dengan pemilik proyek agar tidak tertukar dengan laporan nyata.
2. **Gunakan akun sendiri.** Jangan membagikan sandi atau memakai hak admin/petugas milik orang lain. Pembagian peran dilakukan admin. Jangan menyertakan sandi, token, atau data pribadi pada komentar maupun laporan.
3. **Foto dan lokasi.** Pastikan berhak memakai foto. Hindari wajah, dokumen, nomor identitas, informasi rumah pribadi, atau informasi sensitif yang tidak diperlukan. Foto memiliki tautan Storage publik; pembatasan akses baris laporan tidak membuat tautan foto yang sudah diketahui menjadi privat.
4. **Data layanan.** Nama/peran mengatur identitas dan akses. Laporan, koordinat, foto, dukungan, komentar, dan log dipakai untuk alur penanganan. Token perangkat digunakan untuk push. Peta/hasil pencarian memakai OpenStreetMap dan Nominatim. Internet dan layanan terkait diperlukan untuk fungsi online.
5. **Data lokal.** Draf/foto draf dan tema disimpan pada HP. Tunggu sinkronisasi sebelum mengganti perangkat, menghapus data, atau uninstall. Keluar menghapus sesi dan token notifikasi akun Android; tidak berarti semua laporan server dihapus.
6. **Akses yang sesuai.** Warga membuat/memantau laporan; admin memverifikasi/menugaskan; petugas menangani tugasnya. Laporan non-Ditolak bersifat umum bagi pengguna login. Ditolak dibatasi untuk admin/pelapor, dengan batas foto publik yang sudah dijelaskan.
7. **Keterbatasan proyek.** EcoSpot mencatat dan memantau laporan. Aplikasi tidak menjanjikan jadwal pengangkutan fisik, waktu respons dinas, atau penanganan keadaan darurat. Untuk kendala akun/data, hubungi pemilik/pengelola proyek melalui kanal yang mereka berikan.
8. **Berbagi paket.** Bagikan EcoSpot.apk/panduan dari folder rilis terbaru. Jangan membagikan keystore, key.properties, secret Supabase/Firebase, atau konfigurasi pengembang. Paket baru tidak mengubah akun/laporan server menjadi database terpisah: pengguna terhubung ke proyek yang sama.

## 5. Pengujian utama sebelum paket dibagikan lebih luas

Ini daftar pekerjaan penguji, **bukan hasil uji**. Semua hasil pada PENGUJIAN_BLACKBOX.md tetap kosong sampai pengujian manual pada APK release ini dilakukan. Catat perangkat, Android, versi 0.1.1/build 2, hash APK, tanggal, dan penguji.

1. **Pemasangan/pembaruan:** pasang EcoSpot.apk di atas release lama. Aplikasi terbuka, nama/ikon benar, akun/laporan server tetap ada; draf penting tidak hilang. Jangan uninstall untuk memaksa pembaruan.
2. **Tiga peran dan login:** login email Warga/Admin/Petugas menuju halaman sesuai; login Google berhasil pada release; sandi salah ditolak; sesi tetap setelah buka ulang.
3. **Alur utuh tiga akun:** Warga membuat L1 -> Admin Verifikasi -> Admin tugaskan P1 -> Petugas Mulai Tangani -> unggah bukti -> Selesai. Pelapor melihat linimasa dan foto sebelum/sesudah.
4. **Tolak:** buat L2 terpisah; admin tolak beralasan. Pelapor dan admin dapat membuka alasan/log; Warga lain/Petugas tidak dapat membaca laporan Ditolak; tidak tampil di peta umum.
5. **Peta dan filter:** warna/cluster/ringkasan, pencarian Cari/Enter, status + jenis + radius, pusat pencarian/GPS, Semua dan Reset; radius tanpa lokasi nonaktif.
6. **Interaksi:** dukungan dua kali hanya menambah sekali; komentar tampil pada akun lain; teks melebihi batas ditolak/dibatasi; duplikat menawarkan dua pilihan.
7. **Offline:** matikan Wi-Fi dan data sebelum Kirim; draf tetap di Riwayat setelah buka ulang; online terkirim satu kali. Draf duplikat menunggu pilihan pengguna.
8. **Bukti gagal:** pilih foto sesudah pada tugas Diproses, putus internet, tekan Selesaikan; status tetap Diproses dan retry bisa dilakukan setelah online.
9. **Push:** admin menerima laporan baru; petugas menerima penugasan; pelapor menerima perubahan status. Uji saat aplikasi terbuka, Home, dan tertutup normal; ketuk membuka Detail yang tepat.
10. **Admin:** hitungan statistik cocok dataset; CSV dapat disimpan/dibuka; cari pengguna dan ubah peran berhasil; admin tidak bisa menurunkan dirinya sendiri; Tugas hanya assigned_to sendiri.
11. **Tema/prestasi:** Terang/Gelap/Ikuti sistem tersimpan setelah buka ulang; kartu Prestasi hanya Warga dan angka/progres sesuai baseline.
12. **Realtime dua sesi:** marker, status/log/komentar, antrean dan tugas berubah tanpa refresh; putus/sambung pulih; input komentar/foto bukti tetap; pindah layar/logout tidak menerima data sesi lama.
13. **Logout:** Keluar meminta konfirmasi; Batal mempertahankan sesi; Keluar menghapus sesi/token; buka ulang kembali Login.

Untuk menyatakan penerimaan lengkap, jalankan semua 70 kasus pada PENGUJIAN_BLACKBOX.md, bukan hanya daftar utama ini. Beri hasil aktual berdasarkan pengamatan, bukan berdasarkan keberhasilan build atau tes otomatis.

## 6. Uji lanjutan, pencatatan, dan pelaporan kendala

**Kasus utama proposal:** BB-001 sampai BB-022. **Tambahan:** BB-023 sampai BB-046. **Tema:** TG-001 sampai TG-008. **Poin/lencana:** PL-001 sampai PL-016. Lingkungan uji dan tabel keterlacakan KF/UC sudah disediakan pada PENGUJIAN_BLACKBOX.md.

- **Batas duplikat:** 49 m harus memberi peringatan; 51 m tidak, dengan satu laporan aktif pembanding dan koordinat terukur. Laporan Selesai/Ditolak tidak dipakai duplikat aktif.
- **Radius:** uji 999/1001 m, 2999/3001 m, 4999/5001 m; gabungkan dengan status Selesai dan jenis. Pergantian pusat/radius cepat harus berakhir pada pilihan terakhir.
- **Poin:** Baru tanpa dukungan 0; Diverifikasi 10; Diproses tetap 10; Selesai 15. Dukungan pengguna lain +1, dukungan sendiri 0, batas kontribusi 20 per laporan. Ditolak 0. Periksa total beberapa laporan.
- **Lencana:** periksa 0/1, 4/5, 14/15 laporan terverifikasi; progres dan lencana lama tetap benar. Pindah akun tidak menampilkan statistik akun sebelumnya.
- **Tema:** semua layar, dialog, snackbar, input, legenda, bottom sheet, FAB SVG, atribusi dan marker terbaca dalam Gelap. Warna status/tepi putih marker tetap.
- **RLS/database:** perubahan status ilegal, Warga menaikkan perannya, dan Petugas mengubah tugas orang lain harus ditolak. Uji manual API sebagai pendamping APK menggunakan JWT akun uji; jangan gunakan service_role/SQL Editor untuk mengklaim penolakan akses.
- **Aturan petugas BB-029:** ada konflik tertulis antara permintaan penolakan baca laporan bukan tugas dan PRD yang membolehkan baca laporan umum. Sepakati kriterianya sebelum menilai kasus tersebut. Build ini tetap memakai aturan PRD: boleh baca non-Ditolak, perubahan hanya tugas sendiri.
- **Realtime:** ikuti CHECKLIST_REALTIME.md untuk 10 percobaan dua sesi, termasuk laporan menjadi Ditolak, penugasan diganti/dilepas, jaringan pulih, dan langganan berhenti saat layar ditutup.

**Jika menemukan masalah:** catat langkah dari awal, akun/peran tanpa sandi, ID laporan, versi/build, kondisi jaringan, hasil yang terlihat, hasil yang diharapkan, waktu kejadian, serta screenshot yang tidak memuat data sensitif. Jangan mengisi kasus lain sebagai lulus hanya karena satu alur berhasil.

**Status paket:** berkas pemasang release dapat disiapkan dan diverifikasi otomatis. Kelulusan pengujian manual APK ini tetap diisi sendiri oleh penguji. Tidak ada hasil manual yang diisi oleh pembuat paket.
