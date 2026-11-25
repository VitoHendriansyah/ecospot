# Mode gelap

Pilihan Profil → Tampilan → Tema: Terang, Gelap, Ikuti sistem (default).
Satu ThemeProvider menyimpan nilai `ecospot.theme_mode` di shared_preferences.
main menunggu pemuatan lokal sebelum runApp, sehingga frame Flutter pertama
langsung menggunakan pilihan tersimpan. Widget hanya membaca provider.
Preferensi berlaku untuk perangkat/aplikasi, bertahan saat logout dan pergantian akun.
Pilihan Ikuti sistem mengikuti perubahan kecerahan OS saat aplikasi aktif.
Jika penyimpanan gagal, tampilkan pesan ramah dan pertahankan pilihan sebelumnya.

Kedua tema memakai Material 3 dan seed hijau yang sama. Navigasi, dialog,
snackbar, kartu, field, dan teks memakai tema Material/ColorScheme. Pesan lokasi
wajib memakai warna error tema. Warna status merah/biru/oranye/hijau dan abu-abu
serta garis putih marker tetap; tile OSM tetap terang tanpa filter. Atribusi berada
pada permukaan aplikasi di luar tile. FAB SVG memakai onPrimaryContainer.

## Pemeriksaan layar

| Layar/komponen | Pemeriksaan |
| --- | --- |
| Login dan register | Field email/nama/sandi, label, ikon, tombol dan validasi memakai tema; smoke test gelap |
| Peta | Legenda, cari/hasil, filter, tombol peta, atribusi, SVG/FAB dan ringkasan diuji gelap memakai tile memori; warna status dan tepi putih diuji |
| Form laporan | Pilihan foto, input/dropdown, pesan error dan pemilih lokasi diperiksa; form/mini-map diuji gelap |
| Detail dan Riwayat | Kartu, status, foto/placeholder, alasan Ditolak, mini-map, linimasa memakai tema; navigasi Riwayat→Detail diuji gelap |
| Dukungan/komentar | Panel feedback memakai errorContainer/onErrorContainer atau primaryContainer/onPrimaryContainer; input dan tombol mengikuti tema |
| Draf | List dan pesan mengikuti tema; halaman Draf diuji gelap |
| Admin | Baru/Ditolak/Penugasan, dialog tolak/verifikasi, snackbar, penugasan, statistik/CSV dan pengguna diperiksa; alur widget diuji gelap |
| Petugas | Chip tugas dan detail/bukti diperiksa; navigasi tugas→detail diuji gelap; panel error memakai pasangan errorContainer |
| Profil | Selector yang sama di tiga peran; kebijakan/notifikasi tetap dropdown tertutup; tombol Keluar tetap di bawah dan dialog mengikuti tema; diuji pada layar kecil terang/gelap |
| Setup | Ikon/teks/kartu memakai tema; tema tersimpan diuji pada frame pertamanya |

Tes memakai fixture lokal. Tidak ada perubahan auth, data, RLS, transisi status,
atau pengiriman notifikasi. Pengujian visual perangkat fisik tetap terpisah.

## Checklist perangkat

Verifikasi otomatis 15 November 2026: flutter analyze bersih; seluruh 270 tes
Flutter lulus, 83 pemeriksaan SQL/RLS lokal lulus, dan 16 tes handler push lulus.
Kontras pasangan teks/permukaan utama diuji minimal 4.5:1 pada kedua tema.
Tidak memasang APK atau menguji visual perangkat fisik dalam perubahan ini.

1. Pasang build terbaru. Tanpa pilihan tersimpan, tema mengikuti sistem.
2. Di Profil pilih Gelap/Terang; pindah tab dan buka dialog/detail. Semua memakai pilihan yang sama.
3. Tutup proses lalu buka aplikasi: frame Flutter pertama mengikuti pilihan tersimpan.
4. Pilih Ikuti sistem; ubah tema Android saat aplikasi terbuka dan setelah ditutup.
5. Cek ketiga peran, termasuk Profil pada layar kecil: dropdown tetap dapat dibuka dan Keluar tidak tertutup navigasi.
6. Cek peta, label jalan OSM, legenda, empat warna marker, tepi putih, FAB SVG, hasil cari, filter dan bottom sheet.
7. Cek foto sebelum/sesudah, input/error, snackbar, dropdown jenis/volume, statistik dan tugas. Pastikan tidak ada teks/ikon yang sulit dibaca.

Tidak memerlukan SQL atau konfigurasi Supabase/Firebase baru. Splash Android
bawaan tetap mengikuti sumber daya native/tema sistem; pemuatan preferensi di
atas menjamin frame Flutter pertama, bukan mengubah tampilan splash native.
