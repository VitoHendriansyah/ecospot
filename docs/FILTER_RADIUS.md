# Filter radius peta

Peta → Filter laporan menyediakan Semua (default),1,3,5km. Pusat radius adalah
titik hasil pencarian yang **sudah dipilih**, atau lokasi GPS perangkat jika
tidak ada pilihan pencarian. Hapus pencarian untuk kembali memakai GPS.
Mengetik kueri saja, menggeser peta, atau pusat fallback Tanjungpinang tidak
menjadi lokasi pengguna/pusat radius baru.

Tanpa GPS yang berhasil diperoleh dan tanpa hasil pencarian terpilih,1/3/5km
dinonaktifkan dengan penjelasan. Semua serta status/jenis tetap tersedia.
Jika pusat hilang ketika radius masih aktif, hasil radius dikosongkan dengan
penjelasan sampai pusat kembali tersedia atau pengguna memilih Semua.

Status/jenis tetap menggunakan cache dan digabung AND dengan hasil radius.
Memilih Semua hanya melepas batas radius; tidak menghapus status/jenis.
Reset filter menghapus ketiganya. Loading/error radius terpisah dari peta;
retry tersedia, respons pusat/radius lama tidak boleh menimpa pilihan terbaru,
dan respons setelah provider/sesi dibuang diabaikan. Laporan baru/perubahan
status memicu pembacaan ulang radius bila aktif.

## Migrasi Supabase

1. Buka `supabase/migrations/20261115000001_map_radius.sql`.
2. Salin seluruh isi ke SQL Editor proyek EcoSpot → New query → Run.
3. Hasil normal Success / No rows returned. Jalankan migrasi ini sebelum memakai radius pada build terbaru. Migrasi belum diterapkan ke hosted oleh pengerjaan lokal ini.

Migrasi hanya menambah overload `nearby_reports(lat,lng,radius_m,include_completed)`
tanpa nilai default parameter keempat. Peta mengirim true dan1000/3000/5000 meter.
Fungsi tetap security invoker/RLS, menolak koordinat/radius tidak valid, mengurutkan
jarak lalu ID untuk pagination, dan tidak pernah mengembalikan Ditolak, termasuk
untuk admin/pelapor. EXECUTE hanya authenticated, bukan PUBLIC/anon.

**Cek duplikat tidak berubah:** tetap memanggil fungsi tiga parameter,50m,
mengecualikan Selesai/Ditolak. Tidak mengubah isi fungsi lama, RLS tabel, skema
laporan, atau aturan dukungan. Tidak perlu secret maupun deploy Edge Function.

## Checklist manual

1. Tanpa izin lokasi/GPS: radius1/3/5km redup dan penjelasan tampil; filter status/jenis dan peta tetap bekerja.
2. Beri izin dan tekan Lokasi saya sampai GPS berhasil; pilih1km. Periksa titik di sekitar lokasi Anda.
3. Cari alamat, tekan Cari/Enter lalu pilih hasil; radius aktif mengikuti titik pencarian. Hapus pencarian: kembali ke GPS jika tersedia.
4. Coba3km dan5km; laporan di luar jarak tidak tampil. Jarak dihitung PostGIS dari koordinat, bukan dari zoom/kamera.
5. Gabungkan radius dengan Selesai+jenis tertentu: marker hijau yang memenuhi radius tetap tampil. Ditolak selalu tidak tampil.
6. Pilih Semua: status/jenis tetap berlaku. Reset filter: seluruh laporan non-Ditolak tampil kembali.
7. Matikan internet, ganti radius: tampil loading/error yang ramah, tanpa menampilkan titik di luar radius. Hidupkan internet dan Coba lagi.
8. Ganti pusat/radius dengan cepat: hasil akhir harus sesuai pilihan terakhir. Cek juga mode gelap dan atribusi OSM.
9. Buat laporan di dekat laporan aktif (<50m): dialog duplikat lama tetap muncul. Laporan Selesai tidak memicu duplikat.

Tes lokal mencakup batas999/1001,2999/3001,4999/5001m, duplikat49/51m,
status Selesai/Ditolak untuk tiga peran, input invalid, anon, pagination RPC,
kombinasi filter, pusat GPS/pencarian, tidak ada lokasi, error/retry, dan respons
terlambat. Pengujian hosted/perangkat fisik tetap perlu dilakukan pada build baru.

Verifikasi lokal 15 November 2026: flutter analyze bersih; seluruh293 tes Flutter,
111 pemeriksaan SQL/RLS/PostGIS lokal, dan16 tes handler push lulus. Tes transport
pg_net/Vault/FCM memakai fixture/mock; tidak memanggil layanan hosted.
