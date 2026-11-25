import 'dart:async';
import 'dart:typed_data';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_detail.dart';
import 'package:ecospot/models/status_log.dart';
import 'package:ecospot/providers/report_detail_provider.dart';
import 'package:ecospot/providers/report_history_provider.dart';
import 'package:ecospot/services/report_read_service.dart';
import 'package:ecospot/services/report_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

Report historyReport(
  String id,
  ReportStatus status, {
  int day = 19,
  String owner = 'warga',
  String? assignedTo,
}) => Report(
  id: id,
  position: const LatLng(.9187, 104.4553),
  wasteType: 'plastik',
  volume: 'sedang',
  status: status,
  supportCount: 0,
  createdAt: DateTime.utc(2026, 10, day, 10),
  reporterId: owner,
  assignedTo: assignedTo,
  description: 'Deskripsi $id',
  rejectionReason: status == ReportStatus.ditolak
      ? 'Lokasi tidak sesuai'
      : null,
);

class FakeReadService implements ReportReadService {
  List<Report> reports = [
    historyReport('new', ReportStatus.baru),
    historyReport('rejected', ReportStatus.ditolak, day: 18),
  ];
  ReportDetail? detail;
  bool failHistory = false;
  bool failDetail = false;
  bool failPhoto = false;
  int historyCalls = 0;
  int detailCalls = 0;
  int photoCalls = 0;
  Completer<List<Report>>? pendingHistory;
  Completer<ReportDetail>? pendingDetail;
  @override
  Future<List<Report>> loadMyReports() async {
    historyCalls++;
    if (pendingHistory != null) return pendingHistory!.future;
    if (failHistory) throw const ReportFailure('Riwayat belum dapat dimuat.');
    return reports;
  }

  @override
  Future<ReportDetail> loadReportDetail(String reportId) async {
    detailCalls++;
    if (pendingDetail != null) return pendingDetail!.future;
    if (failDetail) {
      throw const ReportFailure(
        'Laporan tidak ditemukan atau Anda tidak memiliki akses.',
      );
    }
    return detail ??
        ReportDetail(
          report: reports.firstWhere((r) => r.id == reportId),
          photos: const [],
          logs: [
            StatusLog(
              id: 'actual-log',
              reportId: reportId,
              status: ReportStatus.baru,
              createdAt: DateTime.utc(2026, 10, 19, 10),
              actorName: 'Pelapor uji',
            ),
          ],
        );
  }

  @override
  Future<Uint8List> loadReportPhoto(String url) async {
    photoCalls++;
    if (failPhoto) throw const ReportFailure('Foto belum dapat dimuat.');
    return TileProvider.transparentImage;
  }
}

void main() {
  test('history sorts newest first and retains rejected reports', () async {
    final service = FakeReadService()
      ..reports = [
        historyReport('old', ReportStatus.ditolak, day: 18),
        historyReport('new', ReportStatus.baru),
      ];
    final state = ReportHistoryProvider(service);
    addTearDown(state.dispose);
    await state.refresh();
    expect(state.reports.map((r) => r.id), ['new', 'old']);
    expect(state.reports.last.status, ReportStatus.ditolak);
    service.failHistory = true;
    await state.refresh();
    expect(state.reports, hasLength(2));
    expect(state.error, 'Riwayat belum dapat dimuat.');
    expect(state.isLoading, isFalse);
  });
  test('history prevents parallel fetches and ignores late response after disposal', () async {
    final service = FakeReadService()..pendingHistory = Completer();
    final state = ReportHistoryProvider(service);
    var notices = 0;
    state.addListener(() => notices++);
    final pending = state.refresh();
    await state.refresh();
    expect(service.historyCalls, 1);
    state.dispose();
    service.pendingHistory!.complete(service.reports);
    await pending;
    expect(notices, 1);
    expect(state.reports, isEmpty);
  });
  test('detail refresh clears old data if access is withdrawn, retry restores data', () async {
    final service = FakeReadService();
    final state = ReportDetailProvider(service, 'new');
    addTearDown(state.dispose);
    await state.load();
    expect(state.detail!.logs.single.id, 'actual-log');
    service.failDetail = true;
    await state.load();
    expect(state.detail, isNull);
    expect(state.error, contains('akses'));
    service.failDetail = false;
    await state.load();
    expect(state.detail, isNotNull);
    expect(state.error, isNull);
  });
  test(
    'detail provider ignores late results after route/account disposal',
    () async {
      final service = FakeReadService()..pendingDetail = Completer();
      final state = ReportDetailProvider(service, 'new');
      final pending = state.load();
      state.dispose();
      service.pendingDetail!.complete(
        ReportDetail(report: service.reports.first, photos: [], logs: []),
      );
      await pending;
      expect(state.detail, isNull);
    },
  );
  test('photo failure and retry do not affect report/timeline data', () async {
    final service = FakeReadService()..failPhoto = true;
    final state = ReportPhotoProvider(
      service,
      'https://photos.example.test/a.jpg',
    );
    addTearDown(state.dispose);
    await state.load();
    expect(state.error, 'Foto belum dapat dimuat.');
    expect(state.isLoading, isFalse);
    service.failPhoto = false;
    await state.load();
    expect(state.bytes, isNotNull);
    expect(state.error, isNull);
  });
}
