import 'dart:async';

import 'package:ecospot/main.dart';
import 'package:ecospot/models/admin_report.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_detail.dart';
import 'package:ecospot/models/status_log.dart';
import 'package:ecospot/providers/admin_provider.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/report_provider.dart';
import 'package:ecospot/screens/admin/dashboard_screen.dart';
import 'package:ecospot/services/admin_service.dart';
import 'package:ecospot/services/report_read_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'admin_provider_test.dart' show FakeAdminService;
import 'auth_provider_test.dart' show FakeAuthService;
import 'map_provider_test.dart' show StubReportService;
import 'map_screen_test.dart' show MemoryTileProvider;
import 'report_read_provider_test.dart' show FakeReadService, historyReport;
import 'report_read_screen_test.dart' show scrollBottom;

Future<void> pumpAdmin(
  WidgetTester tester,
  FakeAdminService service, {
  UserRole role = UserRole.admin,
  FakeReadService? read,
}) async {
  await tester.binding.setSurfaceSize(const Size(400, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final authService = FakeAuthService(id: role.name, role: role);
  final auth = AuthProvider(authService);
  await auth.initialize();
  addTearDown(auth.dispose);
  addTearDown(authService.events.close);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        Provider<AdminService>.value(value: service),
        Provider<ReportReadService>(create: (_) => read ?? FakeReadService()),
        ChangeNotifierProvider(create: (_) => AdminProvider(service)),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: AdminDashboardScreen(
            tileProviderFactory: MemoryTileProvider.new,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'rejected tab shows newest first and opens existing reason and timeline',
    (tester) async {
      final older = historyReport('older', ReportStatus.ditolak, day: 18);
      final newest = historyReport('newest', ReportStatus.ditolak, day: 20);
      final service = FakeAdminService()
        ..items = [
          AdminReport(report: older),
          AdminReport(report: historyReport('new', ReportStatus.baru)),
          AdminReport(report: newest),
        ];
      final read = FakeReadService()
        ..detail = ReportDetail(
          report: newest,
          photos: [],
          logs: [
            StatusLog(
              id: 'reject-admin-log',
              reportId: newest.id,
              status: ReportStatus.ditolak,
              createdAt: DateTime.utc(2026, 10, 20),
              note: 'Lokasi tidak sesuai',
              actorName: 'Admin uji',
            ),
          ],
        );
      await pumpAdmin(tester, service, read: read);
      await tester.tap(find.widgetWithText(Tab, 'Ditolak'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('admin-report-newest'))).dy,
        lessThan(
          tester
              .getTopLeft(find.byKey(const ValueKey('admin-report-older')))
              .dy,
        ),
      );
      expect(find.text('Atur petugas'), findsNothing);
      expect(find.text('Verifikasi'), findsNothing);
      expect(find.text('Tolak'), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('admin-report-newest')),
          matching: find.text('Plastik'),
        ),
      );
      await tester.pumpAndSettle();
      expect(read.detailCalls, 1);
      expect(find.text('Detail laporan'), findsOneWidget);
      expect(find.text('Alasan penolakan'), findsOneWidget);
      expect(find.text('Lokasi tidak sesuai'), findsWidgets);
      await scrollBottom(tester);
      expect(
        find.byKey(const ValueKey('status-log-reject-admin-log')),
        findsOneWidget,
      );
      expect(service.writes, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rejected tab has empty state and refreshes its list', (
    tester,
  ) async {
    final service = FakeAdminService();
    await pumpAdmin(tester, service);
    await tester.tap(find.widgetWithText(Tab, 'Ditolak'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada laporan Ditolak.'), findsOneWidget);
    service.items = [
      AdminReport(report: historyReport('rejected', ReportStatus.ditolak)),
    ];
    await tester.tap(find.byTooltip('Muat ulang antrean'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('admin-report-rejected')), findsOneWidget);
    expect(service.writes, 0);
  });

  testWidgets('verify confirms and moves report into assignment tab', (
    tester,
  ) async {
    final service = FakeAdminService();
    await pumpAdmin(tester, service);
    expect(find.textContaining('Lokasi:'), findsOneWidget);
    expect(find.text('Deskripsi new'), findsOneWidget);
    await tester.tap(find.text('Verifikasi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, verifikasi'));
    await tester.pumpAndSettle();
    expect(service.writes, 1);
    expect(find.text('Belum ada laporan Baru dalam antrean.'), findsOneWidget);
    await tester.tap(find.text('Penugasan'));
    await tester.pumpAndSettle();
    expect(find.text('Diverifikasi'), findsOneWidget);
    expect(find.text('Atur petugas'), findsOneWidget);
  });

  testWidgets(
    'rejection requires reason and keeps entered text after database refusal',
    (tester) async {
      final service = FakeAdminService()
        ..failure = const AdminFailure(
          'Perubahan status ditolak oleh database. Muat ulang laporan.',
        );
      await pumpAdmin(tester, service);
      await tester.tap(find.text('Tolak'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Tolak laporan'));
      await tester.pumpAndSettle();
      expect(find.text('Alasan penolakan wajib diisi.'), findsOneWidget);
      expect(service.writes, 0);
      await tester.enterText(
        find.byType(TextFormField),
        '  Bukan titik sampah  ',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Tolak laporan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ditolak oleh database'), findsWidgets);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField))
            .controller!
            .text,
        '  Bukan titik sampah  ',
      );
      service.failure = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Tolak laporan'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(service.reason, 'Bukan titik sampah');
      expect(
        find.text('Belum ada laporan Baru dalam antrean.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('assignment selects a Petugas and keeps status Diverifikasi', (
    tester,
  ) async {
    final service = FakeAdminService()
      ..items = [
        AdminReport(
          report: historyReport('verified', ReportStatus.diverifikasi),
        ),
      ];
    await pumpAdmin(tester, service);
    await tester.tap(find.text('Penugasan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atur petugas'));
    await tester.pumpAndSettle();
    expect(find.text('Penugasan petugas'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Simpan penugasan'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Petugas Akmal').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan penugasan'));
    await tester.pumpAndSettle();
    expect(service.items.single.report.assignedTo, 'officer');
    expect(service.items.single.report.status, ReportStatus.diverifikasi);
    expect(find.text('Ditugaskan: Petugas Akmal'), findsOneWidget);
  });

  testWidgets('empty officer list is explained and save remains disabled', (
    tester,
  ) async {
    final service = FakeAdminService()
      ..items = [
        AdminReport(
          report: historyReport('verified', ReportStatus.diverifikasi),
        ),
      ]
      ..officers = [];
    await pumpAdmin(tester, service);
    await tester.tap(find.text('Penugasan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atur petugas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Belum ada akun Petugas.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Simpan penugasan'),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('non-admin cannot load queue or see action buttons', (
    tester,
  ) async {
    final service = FakeAdminService();
    await pumpAdmin(tester, service, role: UserRole.warga);
    expect(
      find.text('Halaman ini hanya tersedia untuk admin.'),
      findsOneWidget,
    );
    expect(find.text('Verifikasi'), findsNothing);
    expect(service.reads, 0);
  });

  testWidgets(
    'mutation loading disables repeated actions and rejection controls',
    (tester) async {
      final service = FakeAdminService()..pending = Completer();
      await pumpAdmin(tester, service);
      await tester.tap(find.text('Verifikasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, verifikasi'));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Verifikasi'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Tolak'),
            )
            .onPressed,
        isNull,
      );
      expect(service.writes, 1);
      service.pending!.complete();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'real home provider scope propagates accepted admin status to map cache',
    (tester) async {
      final service = FakeAdminService();
      final authService = FakeAuthService(id: 'admin', role: UserRole.admin);
      addTearDown(authService.events.close);
      await tester.pumpWidget(
        EcoSpotApp(
          authService: authService,
          adminService: service,
          reportService: StubReportService(),
          reportReadService: FakeReadService(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verifikasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, verifikasi'));
      await tester.pumpAndSettle();
      final map = tester
          .element(find.byType(AdminDashboardScreen))
          .read<ReportProvider>();
      expect(map.reports.single.id, 'new');
      expect(map.reports.single.status, ReportStatus.diverifikasi);
      expect(tester.takeException(), isNull);
    },
  );
}
