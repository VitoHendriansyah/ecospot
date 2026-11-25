import 'package:flutter/foundation.dart';

import '../models/comment.dart';
import '../models/report.dart';
import '../models/report_submission.dart';
import '../services/report_interaction_service.dart';

class ReportInteractionProvider extends ChangeNotifier {
  ReportInteractionProvider(this._service, this.reportId, this.viewerId);
  final ReportInteractionService _service;
  final String reportId;
  final String viewerId;
  Report? report;
  List<ReportComment> comments = const [];
  bool hasSupported = false;
  bool isLoading = false;
  bool isSupporting = false;
  bool isCommenting = false;
  bool _disposed = false;
  bool get isBusy => isLoading || isSupporting || isCommenting;
  String? error;
  String? message;
  String draft = '';
  String? _commentId;
  String? _commentText;
  bool get hasPendingComment => _commentId != null;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  String _failure(Object failure) => failure is InteractionFailure
      ? failure.message
      : 'Interaksi belum berhasil. Periksa koneksi, lalu coba lagi.';

  Future<void> load() async {
    if (isBusy || _disposed) return;
    isLoading = true;
    error = null;
    _notify();
    try {
      final result = await _service.loadInteractions(reportId);
      if (_disposed) return;
      report = result.report;
      hasSupported = result.hasSupported;
      _setComments(result.comments);
    } catch (failure) {
      if (!_disposed) error = _failure(failure);
    } finally {
      isLoading = false;
      _notify();
    }
  }

  void _setComments(List<ReportComment> items) {
    comments = List.unmodifiable(
      [...items]..sort((a, b) {
        final time = b.createdAt.compareTo(a.createdAt);
        return time == 0 ? b.id.compareTo(a.id) : time;
      }),
    );
  }

  Future<void> support() async {
    if (isBusy || _disposed) return;
    error = null;
    message = null;
    if (hasSupported) {
      message = 'Anda sudah mendukung laporan ini.';
      _notify();
      return;
    }
    isSupporting = true;
    _notify();
    try {
      final result = await _service.supportReport(reportId);
      if (_disposed) return;
      report = result.report;
      hasSupported = true;
      message = result.message;
    } catch (failure) {
      if (!_disposed) error = _failure(failure);
    } finally {
      isSupporting = false;
      _notify();
    }
  }

  Future<bool> sendComment() async {
    if (isBusy || _disposed) return false;
    error = null;
    message = null;
    final body = _commentText ?? draft.trim();
    if (body.isEmpty || body.runes.length > 500) {
      error = 'Komentar wajib diisi, maksimal 500 karakter.';
      _notify();
      return false;
    }
    _commentId ??= newReportId();
    _commentText ??= body;
    isCommenting = true;
    _notify();
    try {
      final saved = await _service.addComment(
        id: _commentId!,
        reportId: reportId,
        authorId: viewerId,
        text: _commentText!,
      );
      if (_disposed) return false;
      _setComments([
        saved,
        for (final item in comments)
          if (item.id != saved.id) item,
      ]);
      _commentId = null;
      _commentText = null;
      draft = '';
      message = 'Komentar berhasil dikirim.';
      return true;
    } catch (failure) {
      if (!_disposed) error = _failure(failure);
      return false;
    } finally {
      isCommenting = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
