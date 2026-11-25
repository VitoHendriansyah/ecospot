# Realtime minimal EcoSpot

## Setup manual Supabase

1. Buka `supabase/migrations/20261115000002_realtime.sql`, salin seluruh isi ke SQL Editor proyek EcoSpot, lalu Run.
2. Migrasi menambah tabel internal `realtime_revision`, trigger aman dan anggota publication `supabase_realtime`. Tidak perlu mengulang migrasi lama, menambah secret, atau deploy Edge Function.
3. Pastikan Realtime aktif pada proyek. Periksa Database → Publications → supabase_realtime; empat tabel berikut harus aktif: reports, status_logs, comments, realtime_revision. Migrasi sudah mengaturnya tanpa menghapus anggota publication lain.
4. Verifikasi lewat SQL read-only di bawah. Hasilnya harus memuat keempat tabel tersebut. Kemudian pasang build terbaru.

```sql
select schemaname, tablename
from pg_publication_tables
where pubname = 'supabase_realtime'
  and schemaname = 'public'
order by tablename;
```

Pengerjaan lokal ini **belum menerapkan migrasi ke Supabase hosted**.
SQL Editor tidak mewakili JWT Warga/Petugas; uji hak baca nyata memakai akun aplikasi.

## Cara kerja

- Peta, antrean admin dan tugas petugas: reports INSERT/UPDATE, serta revisi aman.
- Detail laporan/tugas: reports UPDATE menurut id, status_logs INSERT dan comments INSERT/UPDATE menurut report_id yang sedang dibuka. Penghapusan komentar memicu revisi aman, tanpa berlangganan payload DELETE.
- Semua event hanya menandai data perlu dibaca ulang. Payload tidak disimpan sebagai data UI. Pembacaan REST/RPC yang sudah ada tetap memakai JWT dan RLS. Radius/status/jenis tetap dipertahankan.
- Burst event digabung dengan jeda250ms. Jika ada pembacaan/tindakan/foto bukti yang sedang berjalan, pembacaan berikutnya menunggu, bukan membatalkan atau mengulang mutasi.
- Pada join dan reconnect, snapshot dibaca ulang untuk memulihkan event yang terlewat. Retry koneksi menggunakan backoff1/2/4/8/16/30detik; setelah koneksi stabil penghitung direset.
- Langganan dibuang saat pindah tab, halaman ditutup/ditutupi PageRoute lain, aplikasi tidak aktif, akses Detail hilang, atau identitas pengguna berubah. Callback lama diabaikan. JWT dan token refresh mengikuti SupabaseClient yang sama dengan REST, tanpa service_role di aplikasi.
- Tombol muat ulang manual tetap ada. Banner ramah ditampilkan saat koneksi langsung terputus. Tidak ada jaminan pengiriman event ketika aplikasi mati; snapshot dipulihkan ketika dibuka kembali.
- Pembaruan Detail di latar belakang mempertahankan input komentar. Bukti petugas tidak diganti/dihapus dan pembacaan menunggu picker/pengiriman bukti selesai.

## RLS dan penanda internal

Postgres Changes dapat tidak mengirim UPDATE yang membuat baris tidak lagi lolos
RLS. Misalnya, warga lain tidak menerima baris baru saat laporan ditolak. Filter
assigned_to juga dapat melewatkan pelepasan penugasan. Karena itu ada sinyal
singleton `realtime_revision(id boolean, revision bigint)` yang disetujui pengguna.
Sinyal naik setelah INSERT reports/perubahan status/assigned_to, serta penghapusan
komentar. Tidak ada ID laporan, identitas pelapor, status, alasan, lokasi atau foto.

Authenticated hanya mendapat SELECT pada sinyal; INSERT/UPDATE/DELETE dan fungsi
trigger tidak dapat dipanggil klien. Penanda ditulis trigger security definer dengan
search_path kosong. RLS enam tabel bisnis tetap. Setelah menerima sinyal, warga
lain membaca ulang peta melalui RLS sehingga titik Ditolak hilang tanpa menerima
detail penolakannya. Detail tanpa akses dibersihkan dan langganannya dihentikan.

Tidak mengaktifkan REPLICA IDENTITY FULL dan tidak memakai payload DELETE (batasan
RLS/filter DELETE berbeda). Perubahan yang berhak diterima tetap diperiksa backend.
RLS comments mengikuti PRD yang mengizinkan pengguna login membaca komentar;
tampilan aplikasi tetap menuntut akses reports lewat pembacaan detail dahulu.

Referensi primer: [Postgres Changes](https://supabase.com/docs/guides/realtime/postgres-changes),
[batasan UPDATE saat RLS berubah](https://supabase.com/kb/troubleshooting/realtime-postgres-changes-troubleshooting).

## Kesesuaian proposal

Tujuan fungsi tetap sesuai uraian Supabase REST/Realtime dalam proposal. Enam tabel
bisnis tidak diganti. Tabel ketujuh adalah infrastruktur sinkronisasi internal yang
telah disetujui pengguna. Agar dokumen dan kode sama persis, catat tambahan ini pada
rancangan database/ERD proposal. PRD sudah diperbarui; Word/PDF belum diubah di sini.

## Checklist dua sesi/perangkat

1. Buka Peta sebagai Warga di HP; buat laporan lewat sesi lain. Marker muncul otomatis, tanpa menekan refresh.
2. Admin memverifikasi/memulai alur: warna marker dan Detail/linimasa berubah otomatis. Coba saat radius/status/jenis aktif.
3. Tolak laporan milik orang lain: titik hilang dari peta HP warga yang bukan pelapor. Alasan/foto/detail Ditolak tetap tidak dapat dibaca akun itu; pelapor/admin tetap dapat melihat sesuai RLS.
4. Buka Detail tertentu; kirim komentar dari sesi lain. Komentar masuk tanpa menyegarkan. Komentar pada laporan lain tidak menjadi isi Detail ini. Hapus komentar dari backend sesuai izin: daftar diperbarui lewat sinyal.
5. Ketik komentar tanpa mengirim, lalu ubah status/kirim komentar dari sesi lain. Teks yang diketik harus tetap ada.
6. Admin membuka antrean; buat laporan dari warga. Antrean diperbarui. Verifikasi/tolak/penugasan manual tetap bekerja.
7. Petugas membuka Tugas; admin memberi/mengganti/melepas penugasan. Daftar hanya berisi assigned_to petugas tersebut dan diperbarui otomatis.
8. Pilih foto bukti, lalu lakukan perubahan di sesi lain; foto tetap terpilih. Jangan sampai callback mengirim ulang aksi atau menghapus bukti.
9. Matikan Wi-Fi dan data seluler. Banner koneksi muncul. Ubah data di sesi lain, hidupkan jaringan: setelah tersambung data terbaru dibaca ulang. Tombol refresh manual tetap bisa dipakai.
10. Pindah ke Profil, tutup Detail, buka halaman lain, lakukan logout/ganti akun, dan buka-tutup halaman berulang. Tidak ada pembaruan ke layar lama/akun sebelumnya dan tidak ada langganan yang terus bertambah.

Tes lokal memverifikasi rencana langganan, debounce, busy queue, retry, navigasi,
lifecycle, input/bukti, rekonsiliasi layar, RLS/trigger dan katalog publication.
WebSocket/transport Supabase hosted tetap memerlukan checklist perangkat di atas.

Verifikasi lokal 15 November 2026: flutter analyze bersih; seluruh304 tes Flutter,
120 pemeriksaan SQL/RLS/PostGIS/publication lokal, dan16 tes handler push lulus.
Tes Realtime memakai adapter fake untuk event/koneksi; katalog publication dan
trigger/RLS diuji di PostgreSQL lokal. Tidak mengirim push atau mengubah hosted.
