import 'package:flutter/foundation.dart';

import '../models/admin_summary.dart';
import '../models/profile.dart';
import '../services/admin_service.dart';
import '../services/admin_overview_service.dart';
import '../services/report_export_service.dart';
import '../services/scoped_workflow_service.dart';

class AdminOverviewProvider extends ChangeNotifier {
  AdminOverviewProvider(this._service, this.viewerId, this._share);
  final AdminOverviewService _service;
  final CsvShareService _share;
  final String viewerId;
  AdminSummary? summary;
  List<Profile> users = const [];
  String query = '';
  String? error;
  String? message;
  bool isBusy = false;
  bool _disposed = false;
  List<Profile> get filteredUsers => users
      .where(
        (p) =>
            p.name.toLowerCase().contains(query) ||
            p.id.toLowerCase().contains(query),
      )
      .toList(growable: false);
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void search(String value) {
    query = value.trim().toLowerCase();
    _notify();
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (isBusy || _disposed) return;
    isBusy = true;
    error = null;
    message = null;
    _notify();
    try {
      await action();
    } catch (failure) {
      if (!_disposed) {
        error = failure is AdminFailure
            ? failure.message
            : 'Data admin belum dapat diproses. Silakan coba lagi.';
      }
    } finally {
      isBusy = false;
      _notify();
    }
  }

  Future<void> refreshStats() => _perform(() async {
    final result = await _service.loadSummary();
    if (!_disposed) summary = result;
  });
  Future<void> refreshUsers() => _perform(() async {
    final result = await _service.loadUsers();
    if (!_disposed) users = List.unmodifiable(result);
  });
  Future<void> export() => _perform(() async {
    // Export refreshes the complete dataset, never an old/partial queue or map filter.
    final result = await _service.loadSummary();
    if (_disposed) return;
    summary = result;
    await _share.share(
      ReportExportService.encode(result),
      'ecospot-${DateTime.now().toUtc().millisecondsSinceEpoch}.csv',
    );
  });
  Future<void> changeRole(Profile user, UserRole role) async {
    if (isBusy || _disposed) return;
    if (user.id == viewerId && role != UserRole.admin) {
      error = 'Admin tidak dapat menurunkan perannya sendiri.';
      _notify();
      return;
    }
    if (user.role == role) return;
    await _perform(() async {
      final result = await _service.changeRole(user, role);
      if (_disposed) return;
      users = List.unmodifiable([
        for (final p in users)
          if (p.id == result.id) result else p,
      ]);
      message = 'Peran ${result.name} diubah menjadi ${result.role.label}.';
    });
  }

  Future<bool> changeScopedUser(
    Profile user,
    UserRole role,
    String wilayahId,
  ) async {
    final service = _service;
    if (isBusy || _disposed || service is! ScopedWorkflowService) return false;
    if (user.id == viewerId) {
      error = 'Admin tidak dapat mengubah peran atau cakupannya sendiri.';
      _notify();
      return false;
    }
    var saved = false;
    await _perform(() async {
      final result = await (service as ScopedWorkflowService).manageScopedUser(
        user,
        role,
        wilayahId,
      );
      if (_disposed) return;
      users = List.unmodifiable([
        for (final row in users)
          if (row.id == result.id) result else row,
      ]);
      message = 'Peran dan cakupan ${result.name} diperbarui.';
      saved = true;
    });
    return saved;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
