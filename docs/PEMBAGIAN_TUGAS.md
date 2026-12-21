# Pembagian Tugas EcoSpot

| Anggota | Modul | Bagian kode |
| --- | --- | --- |
| Muhammad Rahman Afrialdi | Autentikasi dan navigasi | [AuthProvider](../lib/providers/auth_provider.dart), [AuthGate](../lib/core/router/auth_gate.dart), [LoginScreen](../lib/screens/auth/login_screen.dart) |
| Muhammad Fathir | Peta dan pembuatan laporan | [MapScreen](../lib/screens/map/map_screen.dart), [CreateReportScreen](../lib/screens/report/create_report_screen.dart), [CreateReportProvider](../lib/providers/create_report_provider.dart) |
| Vito Hendriansyah | Backend, API, dan database | [SupabaseService](../lib/services/supabase_service.dart), [migrasi PostgreSQL](../supabase/migrations), [Edge Function notifikasi](../supabase/functions/send-push) |
| Kevin Brian Rizky | Verifikasi dan penugasan | [VerifierQueueScreen](../lib/screens/verifier/queue_screen.dart), [AdminDashboardScreen](../lib/screens/admin/dashboard_screen.dart), [AdminProvider](../lib/providers/admin_provider.dart) |
| Muhammad Rizky Anargya Sofyan | Tugas petugas dan riwayat warga | [OfficerProvider](../lib/providers/officer_provider.dart), [TaskDetailPage](../lib/screens/officer/task_detail_screen.dart), [HistoryScreen](../lib/screens/report/history_screen.dart), [StatusTimeline](../lib/widgets/status_timeline.dart) |
| Adib Farhan Sihombing | Rekap wilayah, ekspor CSV, Guest Mode, dan statistik publik | [RegionRecapScreen](../lib/screens/admin/region_recap_screen.dart), [RegionRecapProvider](../lib/providers/region_recap_provider.dart), [ReportExportService](../lib/services/report_export_service.dart), [GuestHome dan GuestDetailScreen](../lib/screens/guest/guest_home.dart) |

Alur utama dimulai saat warga mengirim foto dan lokasi. Verifikator memeriksa laporan dalam cakupan kelurahannya, admin menugaskan petugas, lalu petugas menyelesaikan tugas dengan foto bukti. Warga memantau hasil melalui Riwayat dan admin melihat rekap berdasarkan wilayah serta periode.

Pengunjung Guest dapat melihat peta, detail laporan publik, dan statistik wilayah tanpa login. Pelaporan, dukungan, dan pengiriman komentar memerlukan akun.
