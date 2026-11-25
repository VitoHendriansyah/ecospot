import 'package:ecospot/core/utils/report_date.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_progress.dart';
import 'package:ecospot/models/routing_log.dart';
import 'package:ecospot/models/status_log.dart';
import 'package:ecospot/widgets/report_progress_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

StatusLog progressLog(ReportStatus status, String time, {String? id}) =>
    StatusLog(
      id: id ?? status.name,
      reportId: 'report',
      status: status,
      createdAt: DateTime.parse(time),
    );

List<StatusLog> progressLogs() => [
  progressLog(ReportStatus.selesai, '2026-11-25T10:30:00Z'),
  progressLog(ReportStatus.baru, '2026-11-24T08:00:00Z'),
  progressLog(ReportStatus.diproses, '2026-11-25T10:00:00Z'),
  progressLog(ReportStatus.diverifikasi, '2026-11-25T08:00:00Z'),
];

RoutingLog progressRoute(String action, String time) => RoutingLog(
  id: action,
  action: action,
  from: action == 'teruskan' ? 'Kelurahan A' : 'Kecamatan A',
  to: action == 'teruskan' ? 'Kecamatan A' : 'Kelurahan B',
  reason: 'Koreksi wilayah',
  createdAt: DateTime.parse(time),
);

void main() {
  test('stored stages sort by actual timestamp and elapsed time is between adjacent stages', () {
    final progress = ReportProgress(
      logs: [
        ...progressLogs(),
        progressLog(
          ReportStatus.diverifikasi,
          '2026-11-25T09:00:00Z',
          id: 'duplicate',
        ),
      ],
    );
    expect(progress.stages.map((s) => s.label), [
      'Dilaporkan',
      'Diverifikasi',
      'Mulai diproses',
      'Selesai',
    ]);
    expect(progress.stages.map((s) => s.elapsed), [
      null,
      'Diverifikasi 1 hari setelah dilaporkan',
      'Mulai diproses 2 jam setelah diverifikasi',
      'Selesai 30 menit setelah mulai diproses',
    ]);
    expect(
      progress.timeFor(ReportStatus.diverifikasi),
      DateTime.utc(2026, 11, 25, 8),
    );
    expect(
      progress.elapsedFor(
        progress.logs.firstWhere((log) => log.id == 'duplicate'),
      ),
      'Diverifikasi 1 hari 1 jam setelah dilaporkan',
    );
  });

  test('missing events never come from report columns or present status', () {
    final entry = ReportHistoryEntry.fromJson({
      'id': 'report',
      'lokasi': {
        'type': 'Point',
        'coordinates': [104.45, 0.91],
      },
      'jenis_sampah': 'plastik',
      'volume': 'kecil',
      'support_count': 0,
      'status': 'selesai',
      'created_at': '2026-11-20T00:00:00Z',
      'verified_at': '2026-11-21T00:00:00Z',
      'resolved_at': '2026-11-22T00:00:00Z',
      'status_logs': [],
      'report_routing_logs': [],
    });
    expect(entry.report.status, ReportStatus.selesai);
    expect(entry.progress.stages.every((s) => s.at == null), isTrue);
    expect(entry.progress.stages.every((s) => s.elapsed == null), isTrue);
  });

  test('gaps and invalid chronological pairs do not invent or show negative durations', () {
    final missing = ReportProgress(
      logs: [progressLog(ReportStatus.diproses, '2026-11-25T10:00:00Z')],
    );
    expect(missing.stages[1].at, isNull);
    expect(missing.stages[2].elapsed, 'Durasi belum tersedia');
    final reversed = ReportProgress(
      logs: [
        progressLog(ReportStatus.baru, '2026-11-25T10:00:00Z'),
        progressLog(ReportStatus.diverifikasi, '2026-11-25T09:00:00Z'),
      ],
    );
    expect(reversed.stages[1].elapsed, 'Durasi belum tersedia');
  });

  test('equal transaction timestamps and timezone offsets are handled as real instants', () {
    final same = ReportProgress(
      logs: [
        progressLog(ReportStatus.diverifikasi, '2026-11-25T17:00:00+07:00'),
        progressLog(ReportStatus.baru, '2026-11-25T10:00:00Z'),
      ],
    );
    expect(
      same.stages[1].elapsed,
      'Diverifikasi kurang dari 1 menit setelah dilaporkan',
    );
    final offset = ReportProgress(
      logs: [
        progressLog(ReportStatus.baru, '2026-11-25T16:00:00+07:00'),
        progressLog(ReportStatus.diverifikasi, '2026-11-25T10:00:00Z'),
      ],
    );
    expect(offset.stages[1].elapsed, 'Diverifikasi 1 jam setelah dilaporkan');
  });

  test('short duration labels preserve useful second units at boundaries', () {
    expect(formatReportDuration(Duration.zero), 'kurang dari 1 menit');
    expect(
      formatReportDuration(const Duration(seconds: 59)),
      'kurang dari 1 menit',
    );
    expect(formatReportDuration(const Duration(minutes: 59)), '59 menit');
    expect(formatReportDuration(const Duration(minutes: 60)), '1 jam');
    expect(formatReportDuration(const Duration(minutes: 90)), '1 jam 30 menit');
    expect(formatReportDuration(const Duration(hours: 26)), '1 hari 2 jam');
    expect(formatReportDuration(const Duration(minutes: -1)), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'all dates, elapsed time and routing fit a narrow $brightness screen',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 1100));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final progress = ReportProgress(
          logs: progressLogs(),
          routingLogs: [
            progressRoute('pindah', '2026-11-24T10:00:00Z'),
            progressRoute('teruskan', '2026-11-24T09:00:00Z'),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              colorSchemeSeed: Colors.green,
              brightness: brightness,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: MediaQuery(
                    data: const MediaQueryData(
                      textScaler: TextScaler.linear(1.5),
                    ),
                    child: ReportProgressSummary(progress: progress),
                  ),
                ),
              ),
            ),
          ),
        );
        for (final stage in progress.stages) {
          expect(
            find.text('${stage.label}: ${formatReportDate(stage.at!)}'),
            findsOneWidget,
          );
        }
        expect(
          find.text('Diverifikasi 1 hari setelah dilaporkan'),
          findsOneWidget,
        );
        final forwarded = find.text(
          'Diteruskan: ${formatReportDate(progress.routingLogs.first.createdAt)}',
        );
        final moved = find.text(
          'Dipindahkan: ${formatReportDate(progress.routingLogs.last.createdAt)}',
        );
        expect(
          tester.getTopLeft(forwarded).dy,
          lessThan(tester.getTopLeft(moved).dy),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'pending and rejected reports show no fabricated verified stage',
    (tester) async {
      final progress = ReportProgress(
        logs: [
          progressLog(ReportStatus.baru, '2026-11-24T08:00:00Z'),
          progressLog(ReportStatus.ditolak, '2026-11-24T09:00:00Z'),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ReportProgressSummary(progress: progress)),
        ),
      );
      for (final label in ['Diverifikasi', 'Mulai diproses', 'Selesai']) {
        expect(find.text('$label: menunggu'), findsOneWidget);
      }
      expect(find.textContaining('Alur penanganan berhenti.'), findsOneWidget);
      expect(find.textContaining('setelah'), findsNothing);
    },
  );

  testWidgets('restricted summary does not expose timestamps or routing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportProgressSummary(
            progress: ReportProgress(
              logs: progressLogs(),
              routingLogs: [progressRoute('teruskan', '2026-11-24T09:00:00Z')],
            ),
            canRead: false,
          ),
        ),
      ),
    );
    expect(find.textContaining('hak akses'), findsOneWidget);
    expect(find.textContaining('2026'), findsNothing);
    expect(find.textContaining('Kelurahan A'), findsNothing);
  });
}
