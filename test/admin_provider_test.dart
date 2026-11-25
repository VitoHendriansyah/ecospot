import 'dart:async';

import 'package:ecospot/models/admin_report.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/providers/admin_provider.dart';
import 'package:ecospot/services/admin_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'report_read_provider_test.dart' show historyReport;

Report adminResult(
  Report report,
  ReportStatus status, {
  String? officer,
  String? reason,
}) => Report(
  id: report.id,
  position: report.position,
  wasteType: report.wasteType,
  volume: report.volume,
  status: status,
  supportCount: report.supportCount,
  createdAt: report.createdAt,
  reporterId: report.reporterId,
  assignedTo: officer ?? report.assignedTo,
  description: report.description,
  rejectionReason: reason,
);

class FakeAdminService implements AdminService {
  List<AdminReport> items = [
    AdminReport(report: historyReport('new', ReportStatus.baru)),
  ];
  List<Profile> officers = const [
    Profile(id: 'officer', name: 'Petugas Akmal', role: UserRole.petugas),
  ];
  int writes = 0;
  int reads = 0;
  String? reason;
  AdminFailure? failure;
  bool failRead = false;
  Completer<void>? pending;
  @override
  Future<List<AdminReport>> loadAdminReports() async {
    reads++;
    if (failRead) throw const AdminFailure('Daftar belum dapat dimuat.');
    return items;
  }

  @override
  Future<List<Profile>> loadOfficers() async => officers;
  Future<Report> _write(
    Report report,
    ReportStatus status, {
    String? officer,
    String? note,
  }) async {
    writes++;
    if (pending != null) await pending!.future;
    if (failure != null) throw failure!;
    final updated = adminResult(report, status, officer: officer, reason: note);
    items = [
      for (final item in items)
        if (item.report.id != report.id) item,
      AdminReport(report: updated),
    ];
    return updated;
  }

  @override
  Future<Report> verifyReport(String id) => _write(
    items.firstWhere((e) => e.report.id == id).report,
    ReportStatus.diverifikasi,
  );
  @override
  Future<Report> rejectReport(String id, String reason) {
    this.reason = reason;
    return _write(
      items.firstWhere((e) => e.report.id == id).report,
      ReportStatus.ditolak,
      note: reason,
    );
  }

  @override
  Future<Report> assignOfficer(Report report, String officerId) =>
      _write(report, ReportStatus.diverifikasi, officer: officerId);
}

void main() {
  test(
    'verify updates queue from authoritative response and emits map update',
    () async {
      final service = FakeAdminService();
      final updates = <Report>[];
      final state = AdminProvider(service, onReportChanged: updates.add);
      addTearDown(state.dispose);
      await state.refresh();
      final result = await state.verify(state.reports.single.report);
      expect(result!.status, ReportStatus.diverifikasi);
      expect(state.reports.single.report.status, ReportStatus.diverifikasi);
      expect(updates.single, result);
      expect(state.message, contains('diverifikasi'));
    },
  );
  test('blank rejection never writes; valid reason retains rejected report for admin', () async {
    final service = FakeAdminService();
    final updates = <Report>[];
    final state = AdminProvider(service, onReportChanged: updates.add);
    addTearDown(state.dispose);
    await state.refresh();
    final report = state.reports.single.report;
    expect(await state.reject(report, '   '), isNull);
    expect(service.writes, 0);
    await state.reject(report, '  Lokasi tidak sesuai  ');
    expect(service.reason, 'Lokasi tidak sesuai');
    expect(state.reports.single.report.status, ReportStatus.ditolak);
    expect(state.reports.single.report.rejectionReason, 'Lokasi tidak sesuai');
    await state.refresh();
    expect(state.reports.single.report.status, ReportStatus.ditolak);
    expect(updates.single.status, ReportStatus.ditolak);
  });
  test('duplicate actions are blocked while mutation is pending', () async {
    final service = FakeAdminService()..pending = Completer();
    final state = AdminProvider(service);
    addTearDown(state.dispose);
    await state.refresh();
    final report = state.reports.single.report;
    final first = state.verify(report);
    expect(await state.verify(report), isNull);
    expect(await state.reject(report, 'Alasan'), isNull);
    await state.refresh();
    expect(service.writes, 1);
    service.pending!.complete();
    await first;
    expect(state.isBusy, isFalse);
  });
  test('failed/uncertain mutation only rereads server state and never automatically resends', () async {
    final service = FakeAdminService()
      ..failure = const AdminFailure('Hasil belum pasti. Periksa status.');
    final state = AdminProvider(service);
    addTearDown(state.dispose);
    await state.refresh();
    expect(await state.verify(state.reports.single.report), isNull);
    expect(state.reports.single.report.status, ReportStatus.baru);
    expect(state.error, contains('belum pasti'));
    expect(service.writes, 1);
    expect(service.reads, 2);
    expect(state.isBusy, isFalse);
  });
  test(
    'late mutation result after account disposal cannot update UI/map',
    () async {
      final service = FakeAdminService()..pending = Completer();
      final updates = <Report>[];
      final state = AdminProvider(service, onReportChanged: updates.add);
      await state.refresh();
      final pending = state.verify(state.reports.single.report);
      state.dispose();
      service.pending!.complete();
      expect(await pending, isNull);
      expect(updates, isEmpty);
    },
  );
  test('assignment preserves verified status and officer selection excludes other roles', () async {
    final report = historyReport('verified', ReportStatus.diverifikasi);
    final service = FakeAdminService()
      ..items = [AdminReport(report: report)]
      ..officers = const [
        Profile(id: 'officer', name: 'Petugas Akmal', role: UserRole.petugas),
        Profile(id: 'warga', name: 'Warga', role: UserRole.warga),
      ];
    final selection = OfficerAssignmentProvider(service, null);
    final state = AdminProvider(service);
    addTearDown(selection.dispose);
    addTearDown(state.dispose);
    await selection.load();
    expect(selection.officers, hasLength(1));
    expect(selection.selected, isNull);
    selection.select('officer');
    await state.refresh();
    final result = await state.assign(report, selection.selected!);
    expect(result!.status, ReportStatus.diverifikasi);
    expect(result.assignedTo, 'officer');
    expect(state.reports.single.officerName, 'Petugas Akmal');
  });
}
