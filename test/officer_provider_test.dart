import 'dart:async';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/providers/officer_provider.dart';
import 'package:ecospot/services/image_service.dart';
import 'package:ecospot/services/officer_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'officer_service_test.dart' show evidence;
import 'report_read_provider_test.dart' show historyReport;

class FakeOfficerService implements OfficerService {
  List<Report> items = [
    historyReport('task', ReportStatus.diverifikasi, assignedTo: 'officer'),
  ];
  int writes = 0;
  int reads = 0;
  OfficerFailure? failure;
  Completer<Report>? pending;
  ReportPhoto? received;
  @override
  Future<List<Report>> loadAssignedReports() async {
    reads++;
    return items;
  }

  Future<Report> change(String id, ReportStatus status) async {
    writes++;
    if (pending != null) return pending!.future;
    if (failure != null) throw failure!;
    final updated = historyReport(id, status, assignedTo: 'officer');
    items = [updated];
    return updated;
  }

  @override
  Future<Report> startTask(String reportId) =>
      change(reportId, ReportStatus.diproses);
  @override
  Future<Report> completeTask({
    required String reportId,
    required String officerId,
    required ReportPhoto photo,
    required void Function(String) onProgress,
  }) {
    received = photo;
    onProgress('Mengunggah foto bukti…');
    return change(reportId, ReportStatus.selesai);
  }
}

class FakeEvidenceImages extends ImageService {
  bool fail = false;
  @override
  Future<List<ReportPhoto>> pick(PhotoSource source, int remaining) async {
    if (fail) throw const ImageFailure('Izin foto belum tersedia.');
    return [evidence];
  }
}

void main() {
  test('only assigned tasks appear and status filters preserve data', () async {
    final service = FakeOfficerService()
      ..items.add(
        historyReport('other', ReportStatus.diproses, assignedTo: 'other'),
      );
    final state = OfficerProvider(service, 'officer');
    addTearDown(state.dispose);
    await state.refresh();
    expect(state.reports, hasLength(1));
    state.selectFilter(ReportStatus.selesai);
    expect(state.visible, isEmpty);
    state.selectFilter(null);
    expect(state.visible.single.id, 'task');
  });
  test(
    'start uses authoritative result and updates map cache callback',
    () async {
      Report? changed;
      final state = OfficerProvider(
        FakeOfficerService(),
        'officer',
        onReportChanged: (r) => changed = r,
      );
      addTearDown(state.dispose);
      await state.refresh();
      await state.start('task');
      expect(state.find('task')!.status, ReportStatus.diproses);
      expect(changed!.status, ReportStatus.diproses);
    },
  );
  test('double taps cannot start duplicate requests and disposal ignores late result', () async {
    final service = FakeOfficerService()..pending = Completer();
    final state = OfficerProvider(service, 'officer');
    final first = state.start('task');
    await state.start('task');
    expect(service.writes, 1);
    state.dispose();
    service.pending!.complete(
      historyReport('task', ReportStatus.diproses, assignedTo: 'officer'),
    );
    expect(await first, isNull);
  });
  test('failed completion retains same evidence for retry and refreshes without resending write', () async {
    final service = FakeOfficerService()
      ..failure = const OfficerFailure('Foto gagal diunggah.');
    final tasks = OfficerProvider(service, 'officer');
    final state = TaskEvidenceProvider(FakeEvidenceImages());
    addTearDown(tasks.dispose);
    addTearDown(state.dispose);
    await state.pick(PhotoSource.gallery);
    expect(await state.submit(tasks, 'task'), isNull);
    expect(service.writes, 1);
    expect(service.reads, 1);
    expect(state.photo, same(evidence));
    expect(state.canReplace, isFalse);
    service.failure = null;
    expect((await state.submit(tasks, 'task'))!.status, ReportStatus.selesai);
    expect(service.received, same(evidence));
    expect(service.writes, 2);
  });
  test(
    'missing photo and denied picker stop completion with friendly message',
    () async {
      final service = FakeOfficerService();
      final tasks = OfficerProvider(service, 'officer');
      final images = FakeEvidenceImages()..fail = true;
      final state = TaskEvidenceProvider(images);
      addTearDown(tasks.dispose);
      addTearDown(state.dispose);
      await state.submit(tasks, 'task');
      expect(state.error, contains('Tambahkan foto bukti'));
      expect(service.writes, 0);
      await state.pick(PhotoSource.camera);
      expect(state.error, 'Izin foto belum tersedia.');
      expect(state.photo, isNull);
      expect(state.canReplace, isTrue);
    },
  );
}
