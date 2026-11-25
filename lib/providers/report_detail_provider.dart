import 'package:flutter/foundation.dart';

import '../models/report_detail.dart';
import '../services/report_read_service.dart';
import '../services/report_service.dart';

class ReportDetailProvider extends ChangeNotifier {
  ReportDetailProvider(this._service, this._reportId);
  final ReportReadService _service;
  final String _reportId;
  String get reportId => _reportId;
  ReportDetail? detail;
  bool isLoading = false;
  bool _refreshing = false;
  bool get isBusy => isLoading || _refreshing;
  String? error;
  bool _disposed = false;

  Future<void> load({bool background = false}) async {
    if (isBusy || _disposed) return;
    _refreshing = background;
    isLoading = !background;
    // Clear stale detail: refreshed permissions or status must be respected.
    if (!background) detail = null;
    error = null;
    notifyListeners();
    try {
      final result = await _service.loadReportDetail(_reportId);
      if (!_disposed) detail = result;
    } catch (failure) {
      if (_disposed) return;
      if (failure is! ReportFailure || !failure.isNetworkFailure) detail = null;
      error = failure is ReportFailure
          ? failure.message
          : 'Detail laporan belum dapat dimuat. Silakan coba lagi.';
    } finally {
      isLoading = false;
      _refreshing = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class ReportPhotoProvider extends ChangeNotifier {
  ReportPhotoProvider(this._service, this._url);
  final ReportReadService _service;
  final String _url;
  Uint8List? bytes;
  bool isLoading = false;
  String? error;
  bool _disposed = false;

  Future<void> load() async {
    if (isLoading || _disposed) return;
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final result = await _service.loadReportPhoto(_url);
      if (!_disposed) bytes = result;
    } catch (failure) {
      if (_disposed) return;
      error = failure is ReportFailure
          ? failure.message
          : 'Foto belum dapat dimuat. Silakan coba lagi.';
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
