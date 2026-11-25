# Poin dan lencana pelapor

## Jalankan di Supabase

1. Buka proyek EcoSpot yang sama di Supabase Dashboard → SQL Editor → New query.
2. Buka `supabase/migrations/20261115000000_reporter_stats.sql`, salin **seluruh isi file** ke query baru, lalu Run.
3. Hasil migrasi normal: Success / No rows returned. Tidak perlu mengulang migrasi lama, mengubah RLS tabel, menambah secret, atau deploy Edge Function.
4. Gunakan build aplikasi terbaru. Login Warga, buka Profil → Prestasi Pelapor. Statistik sudah menghitung data lama yang ada; tidak perlu backfill atau reset laporan.

Migrasi ini **belum dijalankan pada Supabase hosted oleh implementasi lokal**.
Jika `select * from public.reporter_stats()` dijalankan langsung dari SQL Editor
tanpa sesi JWT pengguna, hasilnya kosong: SQL Editor bukan sesi login aplikasi.
Uji statistik milik akun melalui aplikasi yang sudah login.

## Aturan dan keamanan

| Data laporan milik pelapor | Poin |
| --- | --- |
| Baru | 0 poin verifikasi; dukungan pengguna lain tetap dihitung |
| Diverifikasi atau Diproses | 10 poin, bukan10 per transisi |
| Selesai | 15 poin (10 verifikasi +5 selesai) |
| Ditolak | 0, termasuk dukungan pada laporan itu |
| Dukungan pengguna lain pada laporan non-Ditolak | +1, maksimal20 per laporan |
| Dukungan sendiri | 0 |

Jumlah dukungan yang tampil pada laporan tetap mengikuti fitur dukungan lama;
hanya perhitungan poin yang mengecualikan dukungan sendiri. Penghapusan dukungan
atau laporan akan tercermin pada statistik yang dihitung ulang.

Lencana bersifat kumulatif: Pelapor Pertama pada1, Pelapor Aktif pada5,
Penjaga Lingkungan pada15 laporan berstatus Diverifikasi/Diproses/Selesai.
Transisi status yang ada tidak mengizinkan laporan terverifikasi menjadi Ditolak.
Jumlah lencana/progres dan poin dihitung SQL, bukan diberikan oleh klien.

`reporter_stats()` adalah fungsi SQL stable/security invoker, dengan search_path
kosong dan referensi schema eksplisit. RLS reports/report_supports tetap aktif;
filter tambahan `reporter_id = auth.uid()` memastikan bahkan admin hanya menerima
agregat miliknya. Fungsi tidak menerima ID pengguna atau nilai poin, tidak
menyimpan/memperbarui data, dan tidak menambahkan kolom poin. EXECUTE hanya untuk
authenticated; PUBLIC/anon dicabut. Tanpa JWT subject tidak ada baris hasil.

## Tampilan dan pemuatan

Kartu hanya muncul untuk Warga pada layar Profil bersama. Admin dan petugas tidak
memuat statistik. Nilai dimuat ketika membuka Profil, saat aplikasi dilanjutkan,
atau melalui tombol Muat ulang prestasi. Tidak menambah Realtime.
Kartu punya loading, retry, ikon/nama lencana, indikator terkunci redup, dan teks
sisa laporan ke lencana berikutnya. Semua warna mengikuti ColorScheme.
Pengaturan tema/dropdown kebijakan/notifikasi dan tombol Keluar tidak diubah.
Error/pemuatan prestasi tidak memblokir logout atau pengaturan Profil.

## Checklist uji perangkat

1. Catat poin awal akun Warga (data lama dapat membuat nilainya bukan0).
2. Buat laporan Baru tanpa dukungan: poin verifikasi belum bertambah.
3. Dukung sendiri: jumlah dukungan boleh naik sesuai fitur lama, tetapi poin tidak bertambah.
4. Dukung dari akun lain: muat ulang Profil pelapor, poin naik1. Dukungan kedua akun yang sama tidak menambah poin.
5. Verifikasi laporan sebagai admin: poin pelapor bertambah10 dan jumlah terverifikasi bertambah1.
6. Mulai tangani sebagai petugas: tidak menambah10 lagi. Selesaikan dengan bukti: tambahan5.
7. Tolak laporan Baru lain dengan alasan: seluruh poin dari laporan Ditolak menjadi0 dan tidak menambah jumlah terverifikasi.
8. Lencana pertama/aktif/penjaga muncul pada1/5/15; lencana sebelumnya tetap diraih. Periksa teks progres dan semua lencana diraih pada15.
9. Cek batas20 dukungan **pengguna lain yang berbeda** per laporan. Dua laporan punya batas masing-masing, bukan batas per akun.
10. Coba tanpa jaringan lalu Muat ulang prestasi: pesan ramah; tombol Keluar tetap tersedia. Masuk akun berbeda: tidak ada statistik akun sebelumnya.
11. Cek Profil Warga pada mode terang/gelap dan layar kecil: scroll rapi, tombol Keluar tetap di atas navigasi. Profil admin/petugas tanpa kartu.

Tes otomatis lokal meliputi SQL/RLS, batas poin/lencana, service HTTP RPC,
kesalahan jaringan, pergantian sesi, loading/retry, peran, serta layout terang/gelap.
Uji perangkat dan migrasi hosted tetap perlu dilakukan oleh pemilik proyek.

Verifikasi 15 November 2026: flutter analyze bersih; seluruh281 tes Flutter,
104 pemeriksaan SQL/RLS lokal (PostGIS/PGlite), dan16 tes handler push lulus.
Transport pg_net/Vault dan FCM memakai fixture/mock; tidak mengirim notifikasi nyata.
