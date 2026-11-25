import 'package:flutter/foundation.dart';

import '../models/admin_report.dart';
import '../models/profile.dart';
import '../models/report.dart';
import '../services/admin_service.dart';
import '../services/scoped_workflow_service.dart';

class AdminProvider extends ChangeNotifier {
  AdminProvider(this._service, {this.onReportChanged});
  final AdminService _service;
  final void Function(Report)? onReportChanged;
  List<AdminReport> reports = const [];
  bool isLoading = false;
  String? actingReportId;
  bool get isActing => actingReportId != null;
  bool get isBusy => isLoading || isActing;
  String? error;
  String? message;
  bool _disposed = false;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _setReports(List<AdminReport> result) {
    final active =
        result
            .where(
              (item) =>
                  item.report.status == ReportStatus.baru ||
                  item.report.status == ReportStatus.diverifikasi ||
                  item.report.status == ReportStatus.ditolak,
            )
            .toList()
          ..sort((a, b) {
            final time = (a.report.createdAt ?? DateTime(1970)).compareTo(
              b.report.createdAt ?? DateTime(1970),
            );
            return time != 0 ? time : a.report.id.compareTo(b.report.id);
          });
    reports = List.unmodifiable(active);
  }

  void clearFeedback() {
    if (isBusy || _disposed) return;
    error = null;
    message = null;
    _notify();
  }

  Future<void> refresh() async {
    if (isBusy || _disposed) return;
    isLoading = true;
    error = null;
    message = null;
    _notify();
    try {
      final result = await _service.loadAdminReports();
      if (!_disposed) _setReports(result);
    } catch (failure) {
      if (!_disposed) {
        reports = const [];
        error = _failureMessage(failure);
      }
    } finally {
      isLoading = false;
      _notify();
    }
  }

  Future<Report?> verify(Report report) => _perform(
    report,
    () => _service.verifyReport(report.id),
    'Laporan berhasil diverifikasi.',
  );

  Future<Report?> reject(Report report, String reason) async {
    if (isBusy || _disposed) return null;
    if (reason.trim().isEmpty) {
      error = 'Alasan penolakan wajib diisi.';
      _notify();
      return null;
    }
    return _perform(
      report,
      () => _service.rejectReport(report.id, reason.trim()),
      'Laporan berhasil ditolak.',
    );
  }

  Future<Report?> assign(Report report, Profile officer) async {
    if (officer.role != UserRole.petugas) {
      error = 'Pilih pengguna dengan peran Petugas.';
      _notify();
      return null;
    }
    return _perform(
      report,
      () => _service.assignOfficer(report, officer.id),
      'Petugas ditugaskan. Status tetap Diverifikasi.',
      officerName: officer.name,
    );
  }

  Future<Report?> _perform(
    Report report,
    Future<Report> Function() action,
    String success, {
    String? officerName,
  }) async {
    if (isBusy || _disposed) return null;
    actingReportId = report.id;
    error = null;
    message = null;
    _notify();
    try {
      final updated = await action();
      if (_disposed) return null;
      final previous = reports
          .where((item) => item.report.id == report.id)
          .firstOrNull;
      _setReports([
        for (final item in reports)
          if (item.report.id != updated.id) item,
        AdminReport(
          report: updated,
          photo: previous?.photo,
          officerName: officerName ?? previous?.officerName,
        ),
      ]);
      onReportChanged?.call(updated);
      message = success;
      return updated;
    } catch (failure) {
      if (_disposed) return null;
      error = _failureMessage(failure);
      // Never resend a write automatically: its response could have been lost.
      try {
        final latest = await _service.loadAdminReports();
        if (!_disposed) _setReports(latest);
      } catch (_) {
        if (!_disposed) {
          error = '${error!} Daftar terbaru juga belum dapat dimuat.';
        }
      }
      return null;
    } finally {
      actingReportId = null;
      _notify();
    }
  }

  String _failureMessage(Object failure) => failure is AdminFailure
      ? failure.message
      : 'Tindakan belum dapat diselesaikan. Muat ulang dan periksa status laporan.';

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class OfficerAssignmentProvider extends ChangeNotifier {
  OfficerAssignmentProvider(
    this._service,
    this.currentOfficerId, {
    this.report,
  });
  final Report? report;
  final AdminService _service;
  final String? currentOfficerId;
  List<Profile> officers = const [];
  String? selectedId;
  String? error;
  bool isLoading = false;
  bool _disposed = false;
  Profile? get selected =>
      officers.where((p) => p.id == selectedId).firstOrNull;

  Future<void> load() async {
    if (isLoading || _disposed) return;
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final service = _service;
      final result = service is ScopedWorkflowService && report != null
          ? await (service as ScopedWorkflowService).loadEligibleOfficers(
              report!,
            )
          : await _service.loadOfficers();
      if (_disposed) return;
      officers = List.unmodifiable(
        result.where((p) => p.role == UserRole.petugas),
      );
      final desired = selectedId ?? currentOfficerId;
      selectedId = officers.any((p) => p.id == desired) ? desired : null;
    } catch (failure) {
      if (!_disposed) {
        error = failure is AdminFailure
            ? failure.message
            : 'Daftar petugas belum dapat dimuat. Silakan coba lagi.';
      }
    } finally {
      isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  void select(String? id) {
    if (isLoading || _disposed) return;
    selectedId = id;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
