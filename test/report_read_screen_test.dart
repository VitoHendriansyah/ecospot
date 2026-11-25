import 'dart:async';

import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_detail.dart';
import 'package:ecospot/models/status_log.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/report_history_provider.dart';
import 'package:ecospot/screens/report/detail_screen.dart';
import 'package:ecospot/screens/report/history_screen.dart';
import 'package:ecospot/services/report_read_service.dart';
import 'package:ecospot/widgets/report_card.dart';
import 'package:ecospot/widgets/status_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'auth_provider_test.dart' show FakeAuthService;
import 'map_screen_test.dart' show MemoryTileProvider;
import 'report_read_provider_test.dart' show FakeReadService, historyReport;

List<StatusLog> exampleLogs() => [
  StatusLog(
    id: 'stored-2',
    reportId: 'report-id',
    status: ReportStatus.diverifikasi,
    createdAt: DateTime.utc(2026, 10, 19, 11),
    note: 'Sudah diperiksa di lokasi',
    actorName: 'Admin uji',
  ),
  StatusLog(
    id: 'stored-1',
    reportId: 'report-id',
    status: ReportStatus.baru,
    createdAt: DateTime.utc(2026, 10, 19, 10),
    actorName: 'Pelapor uji',
  ),
];

Future<AuthProvider> authFor(
  WidgetTester tester,
  Widget child, {
  FakeReadService? read,
}) async {
  await tester.binding.setSurfaceSize(const Size(360, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final authService = FakeAuthService(id: 'warga');
  final auth = AuthProvider(authService);
  await auth.initialize();
  addTearDown(auth.dispose);
  addTearDown(authService.events.close);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        if (read != null) Provider<ReportReadService>.value(value: read),
        if (read != null)
          ChangeNotifierProvider(create: (_) => ReportHistoryProvider(read)),
      ],
      child: MaterialApp(home: child),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Future<void> scrollBottom(WidgetTester tester) async {
  for (var i = 0; i < 2; i++) {
    final position = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
  }
}

ReportDetailPage detailPage(FakeReadService service) => ReportDetailPage(
  reportId: 'report-id',
  viewerId: 'warga',
  viewerRole: UserRole.warga,
  service: service,
  tileProviderFactory: MemoryTileProvider.new,
);

void main() {
  testWidgets(
    'history newest first includes rejection; card opens full detail and stored logs',
    (tester) async {
      final rejected = historyReport(
        'report-id',
        ReportStatus.ditolak,
        day: 18,
      );
      final service = FakeReadService()
        ..reports = [rejected, historyReport('new', ReportStatus.baru)]
        ..detail = ReportDetail(
          report: rejected,
          photos: [],
          logs: [
            StatusLog(
              id: 'rejected-log',
              reportId: 'report-id',
              status: ReportStatus.ditolak,
              createdAt: DateTime.utc(2026, 10, 19),
              note: 'Lokasi tidak sesuai',
            ),
          ],
        );
      await authFor(
        tester,
        const Scaffold(
          body: HistoryScreen(tileProviderFactory: MemoryTileProvider.new),
        ),
        read: service,
      );
      final cards = tester
          .widgetList<ReportCard>(find.byType(ReportCard))
          .toList();
      expect(cards.map((c) => c.report.id), ['new', 'report-id']);
      await tester.tap(find.byKey(const ValueKey('report-id')));
      await tester.pumpAndSettle();
      expect(find.text('Detail laporan'), findsOneWidget);
      expect(find.text('Alasan penolakan'), findsOneWidget);
      expect(find.text('Lokasi tidak sesuai'), findsWidgets);
      await scrollBottom(tester);
      expect(
        find.byKey(const ValueKey('status-log-rejected-log')),
        findsOneWidget,
      );
      expect(find.text('Saya juga melihat ini'), findsNothing);
      expect(find.text('Komentar'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('timeline uses stored events and marks pending stages', (
    tester,
  ) async {
    final service = FakeReadService()
      ..detail = ReportDetail(
        report: historyReport('report-id', ReportStatus.diproses),
        photos: [],
        logs: exampleLogs(),
      );
    await authFor(tester, detailPage(service));
    await scrollBottom(tester);
    final timeline = find.byType(StatusTimeline);
    expect(find.byKey(const ValueKey('status-log-stored-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('status-log-stored-2')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('status-pending-diproses')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('status-pending-selesai')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: timeline, matching: find.text('Diproses')),
      findsNothing,
    );
    expect(find.text('Sudah diperiksa di lokasi'), findsOneWidget);
    expect(find.text('Oleh Admin uji'), findsOneWidget);
    expect(find.textContaining('19 Okt 2026'), findsWidgets);
    final first = tester
        .getTopLeft(find.byKey(const ValueKey('status-log-stored-1')))
        .dy;
    final second = tester
        .getTopLeft(find.byKey(const ValueKey('status-log-stored-2')))
        .dy;
    expect(first, lessThan(second));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'completed detail puts before and after photos side by side; mini-map is read-only',
    (tester) async {
      final service = FakeReadService()
        ..detail = ReportDetail(
          report: historyReport('report-id', ReportStatus.selesai),
          logs: exampleLogs(),
          photos: const [
            ReportPhotoInfo(
              id: 'before',
              url: 'https://photos.example.test/before.jpg',
              type: ReportPhotoType.sebelum,
            ),
            ReportPhotoInfo(
              id: 'after',
              url: 'https://photos.example.test/after.jpg',
              type: ReportPhotoType.sesudah,
            ),
          ],
        );
      await authFor(tester, detailPage(service));
      final before = tester.getTopLeft(find.text('Foto sebelum'));
      final after = tester.getTopLeft(find.text('Foto sesudah'));
      expect(before.dy, after.dy);
      expect(before.dx, lessThan(after.dx));
      expect(find.byType(Image), findsNWidgets(2));
      expect(service.photoCalls, 2);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      expect(
        tester
            .widget<FlutterMap>(find.byType(FlutterMap))
            .options
            .interactionOptions
            .flags,
        InteractiveFlag.none,
      );
      expect(
        tester
            .widget<TileLayer>(find.byType(TileLayer))
            .tileProvider
            .headers['User-Agent'],
        contains('com.ecospot.ecospot'),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('history empty and retry states are friendly', (tester) async {
    final service = FakeReadService()
      ..reports = []
      ..failHistory = true;
    await authFor(
      tester,
      const Scaffold(
        body: HistoryScreen(tileProviderFactory: MemoryTileProvider.new),
      ),
      read: service,
    );
    expect(find.text('Riwayat belum dapat dimuat.'), findsOneWidget);
    service.failHistory = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada laporan yang Anda kirim.'), findsOneWidget);
  });

  testWidgets('photo download failure leaves report and timeline readable', (
    tester,
  ) async {
    final service = FakeReadService()
      ..failPhoto = true
      ..detail = ReportDetail(
        report: historyReport('report-id', ReportStatus.baru),
        photos: const [
          ReportPhotoInfo(
            id: 'failed-photo',
            url: 'https://photos.example.test/missing.jpg',
            type: ReportPhotoType.sebelum,
          ),
        ],
        logs: exampleLogs(),
      );
    await authFor(tester, detailPage(service));
    expect(find.text('Foto belum dapat dimuat.'), findsOneWidget);
    expect(find.text('Muat ulang foto'), findsOneWidget);
    await scrollBottom(tester);
    expect(find.byKey(const ValueKey('status-log-stored-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('status-log-stored-2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'other users see restricted timeline message without invented history',
    (tester) async {
      final service = FakeReadService()
        ..detail = ReportDetail(
          report: historyReport(
            'report-id',
            ReportStatus.baru,
            owner: 'someone-else',
          ),
          photos: [],
          logs: [],
        );
      await authFor(tester, detailPage(service));
      await scrollBottom(tester);
      expect(find.textContaining('Linimasa hanya tersedia'), findsOneWidget);
      expect(find.text('Belum ada catatan perubahan status.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'account changes dispose a pending detail route and cannot reveal its late result',
    (tester) async {
      final service = FakeReadService()..pendingDetail = Completer();
      // Pending loading spinner intentionally never settles before sign-out.
      await tester.binding.setSurfaceSize(const Size(360, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final authService = FakeAuthService(id: 'warga');
      final auth = AuthProvider(authService);
      await auth.initialize();
      addTearDown(auth.dispose);
      addTearDown(authService.events.close);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(home: detailPage(service)),
        ),
      );
      await tester.pump();
      await auth.signOut();
      await tester.pumpAndSettle();
      service.pendingDetail!.complete(
        ReportDetail(
          report: historyReport('secret', ReportStatus.baru),
          photos: [],
          logs: exampleLogs(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Sesi berubah'), findsOneWidget);
      expect(find.byType(StatusTimeline), findsNothing);
      expect(find.text('Deskripsi secret'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
