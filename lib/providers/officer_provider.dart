import 'package:flutter/foundation.dart';

import '../models/report.dart';
import '../models/report_submission.dart';
import '../services/image_service.dart';
import '../services/officer_service.dart';

class OfficerProvider extends ChangeNotifier {
  OfficerProvider(this._service, this.officerId, {this.onReportChanged});
  final OfficerService _service;
  final String officerId;
  final void Function(Report)? onReportChanged;
  List<Report> reports = const [];
  ReportStatus? filter;
  String? error;
  bool isLoading = false;
  bool isActing = false;
  bool _disposed = false;
  bool get isBusy => isLoading || isActing;
  List<Report> get visible =>
      reports.where((r) => filter == null || r.status == filter).toList();
  Report? find(String id) => reports.where((r) => r.id == id).firstOrNull;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void selectFilter(ReportStatus? value) {
    filter = value;
    _notify();
  }

  void _setReports(List<Report> items) {
    reports = List.unmodifiable(
      items.where(
        (r) =>
            r.assignedTo == officerId &&
            [
              ReportStatus.diverifikasi,
              ReportStatus.diproses,
              ReportStatus.selesai,
            ].contains(r.status),
      ),
    );
  }

  Future<void> refresh() async {
    if (isBusy || _disposed) return;
    isLoading = true;
    error = null;
    _notify();
    try {
      final items = await _service.loadAssignedReports();
      if (!_disposed) _setReports(items);
    } catch (failure) {
      if (!_disposed) {
        reports = const [];
        error = _message(failure);
      }
    } finally {
      isLoading = false;
      _notify();
    }
  }

  Future<Report?> start(String id) => _perform(() => _service.startTask(id));
  Future<Report?> complete(
    String id,
    ReportPhoto photo,
    void Function(String) progress,
  ) => _perform(
    () => _service.completeTask(
      reportId: id,
      officerId: officerId,
      photo: photo,
      onProgress: progress,
    ),
  );
  Future<Report?> _perform(Future<Report> Function() action) async {
    if (isBusy || _disposed) return null;
    isActing = true;
    error = null;
    _notify();
    try {
      final updated = await action();
      if (_disposed) return null;
      _setReports([
        for (final r in reports)
          if (r.id != updated.id) r,
        updated,
      ]);
      onReportChanged?.call(updated);
      return updated;
    } catch (failure) {
      if (_disposed) return null;
      error = _message(failure);
      // Reconcile uncertain writes with a read; never replay a mutation automatically.
      try {
        final items = await _service.loadAssignedReports();
        if (!_disposed) _setReports(items);
      } catch (_) {
        /* Keep the actionable error and selected evidence. */
      }
      return null;
    } finally {
      isActing = false;
      _notify();
    }
  }

  String _message(Object failure) => failure is OfficerFailure
      ? failure.message
      : 'Tugas belum dapat dimuat atau diubah. Periksa koneksi lalu muat ulang.';
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class TaskEvidenceProvider extends ChangeNotifier {
  TaskEvidenceProvider(this._images);
  final ImageService _images;
  ReportPhoto? photo;
  bool isPicking = false;
  bool isSending = false;
  bool _attempted = false;
  bool _disposed = false;
  String? error;
  String progress = '';
  bool get locked => isPicking || isSending;
  bool get canReplace => !locked && !_attempted;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> pick(PhotoSource source) async {
    if (!canReplace || _disposed) return;
    isPicking = true;
    error = null;
    _notify();
    try {
      final selected = await _images.pick(source, 1);
      if (!_disposed && selected.isNotEmpty) photo = selected.first;
    } catch (failure) {
      if (!_disposed) {
        error = failure is ImageFailure
            ? failure.message
            : 'Foto bukti belum dapat dibuka. Coba lagi.';
      }
    } finally {
      isPicking = false;
      _notify();
    }
  }

  Future<Report?> submit(OfficerProvider tasks, String id) async {
    if (locked || tasks.isBusy || _disposed) return null;
    if (photo == null) {
      error = 'Tambahkan foto bukti sebelum menyelesaikan tugas.';
      _notify();
      return null;
    }
    // Keep the same ID and bytes when retrying a possibly committed upload/insert.
    _attempted = true;
    isSending = true;
    error = null;
    progress = 'Menyiapkan foto bukti…';
    _notify();
    try {
      return await tasks.complete(id, photo!, (value) {
        progress = value;
        _notify();
      });
    } finally {
      isSending = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
