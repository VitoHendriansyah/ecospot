import 'package:flutter/foundation.dart';

import '../models/reporter_stats.dart';
import '../services/reporter_stats_service.dart';

class ReporterStatsProvider extends ChangeNotifier {
  ReporterStatsProvider(this._service, this.viewerId);
  final ReporterStatsService? _service;
  final String viewerId;
  ReporterStats? stats;
  bool isLoading = false;
  String? error;
  bool _disposed = false;

  Future<void> refresh() async {
    if (_disposed || isLoading) return;
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final service = _service;
      if (service == null) {
        throw const ReporterStatsFailure(
          'Prestasi pelapor belum tersedia. Silakan coba lagi nanti.',
        );
      }
      final result = await service.loadReporterStats();
      if (_disposed) return;
      if (result.reporterId != viewerId) {
        throw const ReporterStatsFailure(
          'Sesi berubah. Buka kembali Profil untuk memuat prestasi Anda.',
        );
      }
      stats = result;
    } catch (failure) {
      if (!_disposed) {
        error = failure is ReporterStatsFailure
            ? failure.message
            : 'Prestasi belum dapat dimuat. Periksa koneksi, lalu coba lagi.';
      }
    } finally {
      isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
