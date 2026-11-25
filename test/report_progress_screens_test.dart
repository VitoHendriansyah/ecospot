import 'package:ecospot/core/utils/report_date.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_detail.dart';
import 'package:ecospot/models/report_progress.dart';
import 'package:ecospot/providers/report_history_provider.dart';
import 'package:ecospot/screens/report/history_screen.dart';
import 'package:ecospot/services/report_read_service.dart';
import 'package:ecospot/services/report_service.dart';
import 'package:ecospot/widgets/report_card.dart';
import 'package:ecospot/widgets/report_progress_summary.dart';
import 'package:ecospot/widgets/status_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'map_screen_test.dart' show MemoryTileProvider;
import 'report_progress_test.dart' show progressLogs, progressRoute;
import 'report_read_provider_test.dart' show FakeReadService, historyReport;
import 'report_read_screen_test.dart' show authFor, detailPage;

class ProgressReadService extends FakeReadService
    implements ReportHistoryReadService {
  List<ReportHistoryEntry> entries = [];
  bool failProgress = false;
  int progressCalls = 0;
  @override
  Future<List<ReportHistoryEntry>> loadMyReportHistory() async {
    progressCalls++;
    if (failProgress) throw const ReportFailure('Riwayat belum dapat dimuat.');
    return entries;
  }
}

ReportHistoryEntry completedEntry() => ReportHistoryEntry(
  report: historyReport('report-id', ReportStatus.selesai),
  progress: ReportProgress(
    logs: progressLogs(),
    routingLogs: [
      progressRoute('pindah', '2026-11-24T10:00:00Z'),
      progressRoute('teruskan', '2026-11-24T09:00:00Z'),
    ],
  ),
);

void main() {
  test('provider retains paired timing data on failure and removes stale entries after success', () async {
    final entry = completedEntry();
    final service = ProgressReadService()..entries = [entry];
    final state = ReportHistoryProvider(service);
    addTearDown(state.dispose);
    await state.refresh();
    expect(service.historyCalls, 0);
    expect(
      state.progressById['report-id']!.stages.last.at,
      entry.progress.stages.last.at,
    );
    service.failProgress = true;
    await state.refresh();
    expect(state.reports.single.id, 'report-id');
    expect(state.progressById.keys, ['report-id']);
    expect(state.error, isNotNull);
    service.failProgress = false;
    service.entries = [];
    await state.refresh();
    expect(state.reports, isEmpty);
    expect(state.progressById, isEmpty);
  });

  testWidgets(
    'history shows all stored stage times, durations and dated routing before opening detail',
    (tester) async {
      final entry = completedEntry();
      final service = ProgressReadService()
        ..entries = [entry]
        ..detail = ReportDetail(
          report: entry.report,
          photos: [],
          logs: entry.progress.logs,
          routingLogs: entry.progress.routingLogs,
        );
      await authFor(
        tester,
        const Scaffold(
          body: HistoryScreen(tileProviderFactory: MemoryTileProvider.new),
        ),
        read: service,
      );
      expect(service.progressCalls, 1);
      expect(service.historyCalls, 0);
      expect(find.byType(ReportCard), findsOneWidget);
      for (final stage in entry.progress.stages) {
        expect(
          find.text('${stage.label}: ${formatReportDate(stage.at!)}'),
          findsOneWidget,
        );
      }
      expect(
        find.text('Diverifikasi 1 hari setelah dilaporkan'),
        findsOneWidget,
      );
      for (final event in entry.progress.routingLogs) {
        expect(
          find.text(
            '${event.action == 'teruskan' ? 'Diteruskan' : 'Dipindahkan'}: ${formatReportDate(event.createdAt)}',
          ),
          findsOneWidget,
        );
      }
      await tester.ensureVisible(find.text('Lihat detail'));
      await tester.tap(find.text('Lihat detail'));
      await tester.pumpAndSettle();
      expect(find.text('Detail laporan'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Linimasa status'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(ReportProgressSummary), findsNothing);
      expect(find.text('Waktu laporan'), findsNothing);
      final timeline = find.byType(StatusTimeline);
      expect(
        find.descendant(
          of: timeline,
          matching: find.text('Selesai 30 menit setelah mulai diproses'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'detail pending stages remain waiting and refresh reads newly stored events',
    (tester) async {
      final report = historyReport('report-id', ReportStatus.baru);
      final service = ProgressReadService()
        ..detail = ReportDetail(
          report: report,
          photos: [],
          logs: [
            progressLogs().firstWhere((l) => l.status == ReportStatus.baru),
          ],
        );
      await authFor(tester, detailPage(service));
      await tester.scrollUntilVisible(
        find.text('Linimasa status'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const ValueKey('status-pending-diverifikasi')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('status-pending-selesai')),
        findsOneWidget,
      );
      expect(find.text('menunggu'), findsNWidgets(3));
      service.detail = ReportDetail(
        report: report,
        photos: [],
        logs: progressLogs(),
      );
      await tester.tap(find.byTooltip('Muat ulang detail'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Linimasa status'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const ValueKey('status-pending-diverifikasi')),
        findsNothing,
      );
      expect(
        find.text('Diverifikasi 1 hari setelah dilaporkan'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
