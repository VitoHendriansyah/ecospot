import 'package:ecospot/core/utils/report_date.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_progress.dart';
import 'package:ecospot/models/status_log.dart';
import 'package:ecospot/widgets/report_progress_summary.dart';
import 'package:ecospot/widgets/status_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'report_progress_test.dart'
    show progressLogs, progressLog, progressRoute;

Widget timelinePage(
  ReportProgress progress, {
  bool canRead = true,
  Brightness brightness = Brightness.light,
}) => MaterialApp(
  theme: ThemeData(colorSchemeSeed: Colors.green, brightness: brightness),
  home: Scaffold(
    body: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: StatusTimeline(
            logs: progress.logs,
            routingLogs: progress.routingLogs,
            canRead: canRead,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'one $brightness timeline contains stage dates, durations and ordered routing',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final progress = ReportProgress(
          logs: progressLogs(),
          routingLogs: [
            progressRoute('pindah', '2026-11-24T10:00:00Z'),
            progressRoute('teruskan', '2026-11-24T09:00:00Z'),
          ],
        );
        await tester.pumpWidget(timelinePage(progress, brightness: brightness));
        expect(find.byType(ReportProgressSummary), findsNothing);
        expect(find.text('Waktu laporan'), findsNothing);
        expect(find.text('menunggu'), findsNothing);
        for (final stage in progress.stages) {
          expect(find.text(stage.label), findsOneWidget);
          expect(find.text(formatReportDate(stage.at!)), findsOneWidget);
          if (stage.elapsed != null) {
            expect(find.text(stage.elapsed!), findsOneWidget);
          }
        }
        expect(find.text('Koreksi wilayah'), findsNWidgets(2));
        expect(
          find.text(formatReportDate(progress.routingLogs.first.createdAt)),
          findsOneWidget,
        );
        expect(
          find.text(formatReportDate(progress.routingLogs.last.createdAt)),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(find.text('Dilaporkan')).dy,
          lessThan(tester.getTopLeft(find.text('Diteruskan ke kecamatan')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Diteruskan ke kecamatan')).dy,
          lessThan(tester.getTopLeft(find.text('Dipindahkan ke kelurahan')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Dipindahkan ke kelurahan')).dy,
          lessThan(tester.getTopLeft(find.text('Diverifikasi')).dy),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'waiting stages carry no invented dates while notes and actors are retained',
    (tester) async {
      final when = DateTime.utc(2026, 11, 25, 8);
      final progress = ReportProgress(
        logs: [
          StatusLog(
            id: 'reported',
            reportId: 'r',
            status: ReportStatus.baru,
            createdAt: when,
            actorName: 'Pelapor uji',
            note: 'Catatan tersimpan',
          ),
        ],
      );
      await tester.pumpWidget(timelinePage(progress));
      expect(find.text('Oleh Pelapor uji'), findsOneWidget);
      expect(find.text('Catatan tersimpan'), findsOneWidget);
      expect(find.text('menunggu'), findsNWidgets(3));
      for (final status in [
        ReportStatus.diverifikasi,
        ReportStatus.diproses,
        ReportStatus.selesai,
      ]) {
        final row = find.byKey(ValueKey('status-pending-${status.name}'));
        expect(
          find.descendant(of: row, matching: find.text('menunggu')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: row, matching: find.textContaining('2026')),
          findsNothing,
        );
      }
    },
  );

  testWidgets(
    'empty logs show four waiting stages without creating stored events',
    (tester) async {
      await tester.pumpWidget(timelinePage(ReportProgress(logs: [])));
      expect(find.text('Belum ada catatan perubahan status.'), findsOneWidget);
      expect(find.text('menunggu'), findsNWidgets(4));
      expect(find.textContaining('2026'), findsNothing);
      expect(find.byKey(const ValueKey('status-log-baru')), findsNothing);
    },
  );

  testWidgets(
    'missing earlier stages stay ordered and do not generate elapsed durations',
    (tester) async {
      await tester.pumpWidget(
        timelinePage(
          ReportProgress(
            logs: [progressLog(ReportStatus.diproses, '2026-11-25T08:00:00Z')],
          ),
        ),
      );
      final reported = tester.getTopLeft(find.text('Dilaporkan')).dy;
      final verified = tester.getTopLeft(find.text('Diverifikasi')).dy;
      final processing = tester.getTopLeft(find.text('Mulai diproses')).dy;
      final done = tester.getTopLeft(find.text('Selesai')).dy;
      expect(reported, lessThan(verified));
      expect(verified, lessThan(processing));
      expect(processing, lessThan(done));
      expect(find.text('Durasi belum tersedia'), findsOneWidget);
      expect(find.textContaining('setelah'), findsNothing);
    },
  );

  testWidgets(
    'rejection keeps its date, reason and actor without marking later stages complete',
    (tester) async {
      final rejected = DateTime.utc(2026, 11, 25, 9);
      await tester.pumpWidget(
        timelinePage(
          ReportProgress(
            logs: [
              progressLog(ReportStatus.baru, '2026-11-25T08:00:00Z'),
              StatusLog(
                id: 'rejected',
                reportId: 'r',
                status: ReportStatus.ditolak,
                createdAt: rejected,
                note: 'Bukan titik sampah',
                actorName: 'Pemeriksa',
              ),
            ],
          ),
        ),
      );
      expect(find.text(formatReportDate(rejected)), findsOneWidget);
      expect(find.text('Bukan titik sampah'), findsOneWidget);
      expect(find.text('Oleh Pemeriksa'), findsOneWidget);
      expect(
        find.text('Alur penanganan berhenti karena laporan ditolak.'),
        findsOneWidget,
      );
      expect(find.text('menunggu'), findsNWidgets(3));
    },
  );

  testWidgets(
    'access restriction hides both actual history and pending stages',
    (tester) async {
      await tester.pumpWidget(
        timelinePage(
          ReportProgress(
            logs: progressLogs(),
            routingLogs: [progressRoute('teruskan', '2026-11-24T09:00:00Z')],
          ),
          canRead: false,
        ),
      );
      expect(find.textContaining('Linimasa hanya tersedia'), findsOneWidget);
      expect(find.text('menunggu'), findsNothing);
      expect(find.textContaining('2026'), findsNothing);
      expect(find.text('Koreksi wilayah'), findsNothing);
    },
  );
}
