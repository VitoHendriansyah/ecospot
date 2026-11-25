import 'package:ecospot/main.dart';
import 'package:ecospot/models/admin_report.dart';
import 'package:ecospot/models/comment.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_detail.dart';
import 'package:ecospot/models/status_log.dart';
import 'package:ecospot/providers/report_provider.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/officer_provider.dart';
import 'package:ecospot/core/router/app_route_observer.dart';
import 'package:ecospot/screens/officer/tasks_screen.dart';
import 'package:ecospot/services/image_service.dart';
import 'package:ecospot/services/report_read_service.dart';
import 'package:ecospot/screens/map/map_screen.dart';
import 'package:ecospot/services/realtime_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'admin_provider_test.dart' show FakeAdminService;
import 'auth_provider_test.dart' show FakeAuthService;
import 'officer_provider_test.dart' show FakeOfficerService;
import 'officer_screen_test.dart' show OfficerReadService, WidgetEvidenceImages;
import 'map_screen_test.dart' show MemoryTileProvider;
import 'phase7_provider_test.dart' show FakeInteractions;
import 'phase8_provider_test.dart' show CountingReports, filterReports;
import 'realtime_controller_test.dart' show FakeRealtime;
import 'report_read_provider_test.dart' show FakeReadService, historyReport;
import 'report_read_screen_test.dart' show scrollBottom;

Future<void> joined(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
}

void emitRevision(FakeRealtime live) {
  for (final channel in List.of(live.subscriptions.where((s) => s.active))) {
    channel.change();
  }
}

void main() {
  testWidgets(
    'live detail waits for evidence picker and preserves selected proof',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final backend = FakeAuthService(id: 'officer', role: UserRole.petugas);
      final auth = AuthProvider(backend);
      await auth.initialize();
      addTearDown(auth.dispose);
      addTearDown(backend.events.close);
      final tasks = FakeOfficerService()
        ..items = [
          historyReport('task', ReportStatus.diproses, assignedTo: 'officer'),
        ];
      final read = OfficerReadService(tasks);
      final live = FakeRealtime();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: auth),
            Provider<RealtimeService>.value(value: live),
            ChangeNotifierProvider(
              create: (_) => OfficerProvider(tasks, 'officer'),
            ),
            Provider<ReportReadService>.value(value: read),
            Provider<ImageService>(create: (_) => WidgetEvidenceImages()),
          ],
          child: MaterialApp(
            navigatorObservers: [appRouteObserver],
            home: const Scaffold(
              body: TasksScreen(tileProviderFactory: MemoryTileProvider.new),
            ),
          ),
        ),
      );
      await joined(tester);
      await tester.tap(find.text('Lihat detail'));
      await joined(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Galeri'));
      await joined(tester);
      final evidence = tester
          .element(find.text('Selesaikan'))
          .read<TaskEvidenceProvider>();
      final proof = evidence.photo;
      expect(proof, isNotNull);
      evidence.isPicking = true;
      final previousReads = read.detailCalls;
      emitRevision(live);
      await tester.pump(const Duration(milliseconds: 350));
      expect(read.detailCalls, previousReads);
      evidence.isPicking = false;
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(read.detailCalls, greaterThan(previousReads));
      expect(evidence.photo, same(proof));
      expect(tasks.writes, 0);
      expect(live.active, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'map signal rereads RLS snapshot and removes previously visible rejection without losing filters',
    (tester) async {
      final auth = FakeAuthService(id: 'warga');
      addTearDown(auth.events.close);
      final live = FakeRealtime();
      final reports = CountingReports()..data = filterReports();
      await tester.pumpWidget(
        EcoSpotApp(
          authService: auth,
          reportService: reports,
          realtimeService: live,
        ),
      );
      await joined(tester);
      expect(live.active, 2);
      final provider = tester
          .element(find.byType(MapScreen))
          .read<ReportProvider>();
      provider.setFilters(statuses: {ReportStatus.baru}, wasteTypes: {});
      expect(provider.filteredReports.single.id, 'new');
      // An unrelated account receives only the safe revision, not rejected row data.
      reports.data = [
        filterReports()[1],
        filterReports()[2],
        filterReports()[3],
      ];
      final oldReads = reports.calls;
      emitRevision(live);
      await joined(tester);
      expect(reports.calls, greaterThan(oldReads));
      expect(provider.filteredReports, isEmpty);
      expect(provider.selectedStatuses, {ReportStatus.baru});
      expect(
        provider.reports.any((r) => r.status == ReportStatus.ditolak),
        isFalse,
      );
      expect(find.byTooltip('Muat ulang laporan'), findsOneWidget);
      await tester.tap(find.text('Profil'));
      await joined(tester);
      expect(live.active, 1);
    },
  );

  testWidgets(
    'admin new reports and officer assignment removal reconcile automatically',
    (tester) async {
      final live = FakeRealtime();
      final admin = FakeAdminService();
      final adminAuth = FakeAuthService(id: 'admin', role: UserRole.admin);
      addTearDown(adminAuth.events.close);
      await tester.pumpWidget(
        EcoSpotApp(
          authService: adminAuth,
          adminService: admin,
          realtimeService: live,
        ),
      );
      await joined(tester);
      admin.items = [
        AdminReport(report: historyReport('live-new', ReportStatus.baru)),
      ];
      emitRevision(live);
      await joined(tester);
      expect(find.text('Deskripsi live-new'), findsOneWidget);
      expect(find.text('Deskripsi new'), findsNothing);
      final officerAuth = FakeAuthService(
        id: 'officer',
        role: UserRole.petugas,
      );
      addTearDown(officerAuth.events.close);
      final officer = FakeOfficerService();
      await tester.pumpWidget(
        EcoSpotApp(
          key: const ValueKey('officer-app'),
          authService: officerAuth,
          officerService: officer,
          realtimeService: live,
        ),
      );
      await joined(tester);
      expect(live.active, 2);
      officer.items = [
        historyReport(
          'live-assigned',
          ReportStatus.diverifikasi,
          assignedTo: 'officer',
        ),
      ];
      emitRevision(live);
      await joined(tester);
      expect(find.text('Deskripsi live-assigned'), findsOneWidget);
      officer.items = [
        historyReport(
          'live-assigned',
          ReportStatus.diverifikasi,
          assignedTo: 'other',
        ),
      ];
      emitRevision(live);
      await joined(tester);
      expect(find.text('Deskripsi live-assigned'), findsNothing);
      expect(find.byTooltip('Muat ulang tugas'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 40));
      expect(live.active, 0);
    },
  );

  testWidgets(
    'detail updates actual logs/comments, preserves unsent text and closes on lost access',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final live = FakeRealtime();
      final auth = FakeAuthService(id: 'admin', role: UserRole.admin);
      addTearDown(auth.events.close);
      final read = FakeReadService();
      final interactions = FakeInteractions();
      await tester.pumpWidget(
        EcoSpotApp(
          authService: auth,
          adminService: FakeAdminService(),
          reportReadService: read,
          interactionService: interactions,
          realtimeService: live,
        ),
      );
      await joined(tester);
      final listSubscription = live.last;
      await tester.tap(find.text('Lihat detail dan linimasa'));
      await joined(tester);
      expect(listSubscription.active, isFalse);
      expect(live.active, 1);
      expect(live.last.request.scope, LiveScope.detail);
      expect(live.last.request.reportId, 'new');
      await scrollBottom(tester);
      await tester.enterText(find.byType(TextField), 'Teks saya belum dikirim');
      final oldCommentReads = interactions.loadCalls;
      interactions.comments = [
        ReportComment(
          id: 'live-comment',
          reportId: 'new',
          authorId: 'other',
          text: 'Komentar dari warga lain',
          createdAt: DateTime.utc(2026, 11, 15),
        ),
      ];
      read.detail = ReportDetail(
        report: historyReport('new', ReportStatus.diverifikasi),
        photos: [],
        logs: [
          StatusLog(
            id: 'live-status-log',
            reportId: 'new',
            status: ReportStatus.diverifikasi,
            createdAt: DateTime.utc(2026, 11, 15),
            note: 'Status baru dari server',
          ),
        ],
      );
      emitRevision(live);
      await joined(tester);
      expect(interactions.loadCalls, greaterThan(oldCommentReads));
      expect(find.text('Komentar dari warga lain'), findsOneWidget);
      expect(find.text('Teks saya belum dikirim'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('status-log-live-status-log')),
        findsOneWidget,
      );
      expect(interactions.commentAttempts, isEmpty);
      interactions.comments = [];
      emitRevision(live);
      await joined(tester);
      expect(find.text('Komentar dari warga lain'), findsNothing);
      expect(find.text('Teks saya belum dikirim'), findsOneWidget);
      read.failDetail = true;
      emitRevision(live);
      await joined(tester);
      expect(
        find.text('Laporan tidak ditemukan atau Anda tidak memiliki akses.'),
        findsOneWidget,
      );
      expect(find.text('Teks saya belum dikirim'), findsNothing);
      expect(live.active, 0);
      expect(find.byTooltip('Muat ulang detail'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
