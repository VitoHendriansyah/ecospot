import 'dart:async';

import 'package:ecospot/main.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_detail.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/officer_provider.dart';
import 'package:ecospot/providers/report_provider.dart';
import 'package:ecospot/screens/officer/task_detail_screen.dart';
import 'package:ecospot/screens/officer/tasks_screen.dart';
import 'package:ecospot/services/image_service.dart';
import 'package:ecospot/services/officer_service.dart';
import 'package:ecospot/services/auth_service.dart';
import 'package:ecospot/services/report_read_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'auth_provider_test.dart' show FakeAuthService;
import 'map_screen_test.dart' show MemoryTileProvider;
import 'map_provider_test.dart' show StubReportService;
import 'officer_provider_test.dart' show FakeOfficerService;
import 'report_read_provider_test.dart' show FakeReadService, historyReport;

class OfficerReadService extends FakeReadService {
  OfficerReadService(this.tasks);
  final FakeOfficerService tasks;
  @override
  Future<ReportDetail> loadReportDetail(String reportId) {
    reports = tasks.items;
    return super.loadReportDetail(reportId);
  }
}

class WidgetEvidenceImages extends ImageService {
  @override
  Future<List<ReportPhoto>> pick(PhotoSource source, int remaining) async => [
    ReportPhoto(id: 'proof', bytes: TileProvider.transparentImage),
  ];
}

Future<OfficerProvider> pumpTasks(
  WidgetTester tester,
  FakeOfficerService service, {
  UserRole role = UserRole.petugas,
}) async {
  await tester.binding.setSurfaceSize(const Size(420, 960));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final authService = FakeAuthService(id: 'officer', role: role);
  final auth = AuthProvider(authService);
  await auth.initialize();
  addTearDown(auth.dispose);
  addTearDown(authService.events.close);
  final tasks = OfficerProvider(service, 'officer');
  addTearDown(tasks.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: tasks),
        Provider<ReportReadService>(create: (_) => OfficerReadService(service)),
        Provider<ImageService>(create: (_) => WidgetEvidenceImages()),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: TasksScreen(tileProviderFactory: MemoryTileProvider.new),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tasks;
}

void main() {
  testWidgets(
    'real AuthGate offline resume and token network errors preserve selected evidence through retry',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final authService = FakeAuthService(
        id: 'officer',
        role: UserRole.petugas,
      );
      addTearDown(authService.events.close);
      final service = FakeOfficerService()
        ..items = [
          historyReport('task', ReportStatus.diproses, assignedTo: 'officer'),
        ];
      final reads = OfficerReadService(service);
      await tester.pumpWidget(
        EcoSpotApp(
          authService: authService,
          officerService: service,
          reportReadService: reads,
        ),
      );
      await tester.pumpAndSettle();
      final home = tester.element(find.byType(TasksScreen));
      final auth = home.read<AuthProvider>();
      unawaited(
        Navigator.of(home).push<void>(
          MaterialPageRoute(
            builder: (_) => TaskDetailPage(
              reportId: 'task',
              officerId: 'officer',
              tasks: home.read<OfficerProvider>(),
              service: reads,
              images: WidgetEvidenceImages(),
              tileProviderFactory: MemoryTileProvider.new,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Galeri'));
      await tester.pumpAndSettle();
      final selected = tester
          .element(find.widgetWithText(FilledButton, 'Selesaikan'))
          .read<TaskEvidenceProvider>()
          .photo;
      authService.profileFailure = const AuthFailure(
        'Internet tidak tersedia.',
        isTransient: true,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(auth.status, AuthStatus.ready);
      authService.events.addError(
        const AuthFailure(
          'Refresh token gagal karena jaringan.',
          isTransient: true,
        ),
      );
      await tester.pumpAndSettle();
      final currentEvidence = tester
          .element(find.widgetWithText(FilledButton, 'Selesaikan'))
          .read<TaskEvidenceProvider>();
      expect(currentEvidence.photo, same(selected));
      service.failure = const OfficerFailure('Koneksi terganggu. Coba lagi.');
      await tester.tap(find.widgetWithText(FilledButton, 'Selesaikan'));
      await tester.pumpAndSettle();
      expect(
        find.text('Sesi berubah. Masuk ulang sebagai petugas.'),
        findsNothing,
      );
      expect(currentEvidence.photo, same(selected));
      expect(service.items.single.status, ReportStatus.diproses);
      authService.profileFailure = null;
      service.failure = null;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Selesaikan'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Selesaikan'));
      await tester.pumpAndSettle();
      expect(service.received, same(selected));
      expect(find.text('Foto sesudah'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'returning from network settings does not refresh hidden tasks or disable completion',
    (tester) async {
      final service = FakeOfficerService()
        ..items = [
          historyReport('task', ReportStatus.diproses, assignedTo: 'officer'),
        ];
      await pumpTasks(tester, service);
      await tester.tap(find.text('Lihat detail'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Galeri'));
      await tester.pumpAndSettle();
      final readsBeforeResume = service.reads;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(service.reads, readsBeforeResume);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Selesaikan'),
            )
            .onPressed,
        isNotNull,
      );
      expect(find.byType(Image), findsWidgets);
    },
  );
  testWidgets(
    'offline send failure preserves detail evidence and enabled retry button',
    (tester) async {
      final service = FakeOfficerService()
        ..items = [
          historyReport('task', ReportStatus.diproses, assignedTo: 'officer'),
        ];
      await pumpTasks(tester, service);
      await tester.tap(find.text('Lihat detail'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Galeri'));
      await tester.pumpAndSettle();
      final page = tester.element(find.byType(TaskDetailPage));
      final readService = page.read<ReportReadService>() as OfficerReadService;
      final calls = readService.detailCalls;
      readService.failDetail = true;
      service.failure = const OfficerFailure(
        'Foto bukti belum berhasil diunggah. Status belum diubah.',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Selesaikan'));
      await tester.pumpAndSettle();
      expect(readService.detailCalls, calls);
      expect(find.textContaining('Status belum diubah'), findsOneWidget);
      expect(service.items.single.status, ReportStatus.diproses);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Selesaikan'),
            )
            .onPressed,
        isNotNull,
      );
      expect(service.received!.id, 'proof');
      // Reconnect on the same page and retry the exact selected evidence.
      service.failure = null;
      readService.failDetail = false;
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Selesaikan'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Selesaikan'));
      await tester.pumpAndSettle();
      expect(service.writes, 2);
      expect(service.received!.id, 'proof');
      expect(find.text('Foto sesudah'), findsOneWidget);
    },
  );
  testWidgets('real officer home scope updates map cache after start', (
    tester,
  ) async {
    final service = FakeOfficerService();
    final auth = FakeAuthService(id: 'officer', role: UserRole.petugas);
    addTearDown(auth.events.close);
    await tester.pumpWidget(
      EcoSpotApp(
        authService: auth,
        officerService: service,
        reportService: StubReportService(),
        reportReadService: OfficerReadService(service),
      ),
    );
    await tester.pumpAndSettle();
    final element = tester.element(find.byType(TasksScreen));
    await element.read<OfficerProvider>().start('task');
    await tester.pumpAndSettle();
    expect(
      element.read<ReportProvider>().reports.single.status,
      ReportStatus.diproses,
    );
  });
  testWidgets(
    'logout invalidates a pushed task route and removes its actions',
    (tester) async {
      await pumpTasks(tester, FakeOfficerService());
      await tester.tap(find.text('Lihat detail'));
      await tester.pumpAndSettle();
      await tester
          .element(find.byType(TaskDetailPage))
          .read<AuthProvider>()
          .signOut();
      await tester.pumpAndSettle();
      expect(
        find.text('Sesi berubah. Masuk ulang sebagai petugas.'),
        findsOneWidget,
      );
      expect(find.text('Mulai Tangani'), findsNothing);
      expect(find.text('Selesaikan'), findsNothing);
    },
  );
  testWidgets(
    'pending completion disables duplicate submit and evidence picker',
    (tester) async {
      final service = FakeOfficerService()
        ..items = [
          historyReport('task', ReportStatus.diproses, assignedTo: 'officer'),
        ];
      await pumpTasks(tester, service);
      await tester.tap(find.text('Lihat detail'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Galeri'));
      await tester.pumpAndSettle();
      service.pending = Completer();
      await tester.tap(find.widgetWithText(FilledButton, 'Selesaikan'));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Selesaikan'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Galeri'),
            )
            .onPressed,
        isNull,
      );
      expect(service.writes, 1);
      service.items = [
        historyReport('task', ReportStatus.selesai, assignedTo: 'officer'),
      ];
      service.pending!.complete(service.items.single);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Selesaikan'), findsNothing);
    },
  );
  testWidgets('only assigned tasks and status filter displayed', (
    tester,
  ) async {
    final service = FakeOfficerService()
      ..items.add(
        historyReport('other', ReportStatus.diproses, assignedTo: 'other'),
      );
    await pumpTasks(tester, service);
    expect(find.text('Deskripsi task'), findsOneWidget);
    expect(find.text('Deskripsi other'), findsNothing);
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Selesai'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Selesai'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada tugas pada status ini.'), findsOneWidget);
  });
  testWidgets('start requires confirmation then exposes evidence completion', (
    tester,
  ) async {
    final service = FakeOfficerService();
    await pumpTasks(tester, service);
    await tester.tap(find.text('Lihat detail'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mulai Tangani'));
    await tester.pumpAndSettle();
    expect(service.writes, 0);
    await tester.tap(find.text('Ya, mulai'));
    await tester.pumpAndSettle();
    expect(service.writes, 1);
    expect(find.widgetWithText(FilledButton, 'Selesaikan'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Selesaikan'));
    await tester.pumpAndSettle();
    expect(
      find.text('Tambahkan foto bukti sebelum menyelesaikan tugas.'),
      findsOneWidget,
    );
    expect(service.writes, 1);
  });
  testWidgets(
    'canceling start confirmation keeps task status and skips service call',
    (tester) async {
      final service = FakeOfficerService();
      final tasks = await pumpTasks(tester, service);
      await tester.tap(find.text('Lihat detail'));
      await tester.pumpAndSettle();
      expect(service.items.single.status, ReportStatus.diverifikasi);
      expect(tasks.find('task')?.status, ReportStatus.diverifikasi);
      expect(
        find.widgetWithText(FilledButton, 'Mulai Tangani'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Mulai Tangani'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Mulai tangani laporan?'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Batal'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Mulai tangani laporan?'), findsNothing);
      expect(service.writes, 0);
      expect(service.items.single.status, ReportStatus.diverifikasi);
      expect(tasks.find('task')?.status, ReportStatus.diverifikasi);
      expect(find.text('Diverifikasi'), findsWidgets);
      expect(
        find.widgetWithText(FilledButton, 'Mulai Tangani'),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Selesaikan'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'camera/gallery evidence enables completion and completed detail',
    (tester) async {
      final service = FakeOfficerService()
        ..items = [
          historyReport('task', ReportStatus.diproses, assignedTo: 'officer'),
        ];
      await pumpTasks(tester, service);
      await tester.tap(find.text('Lihat detail'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Galeri'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Selesaikan'));
      await tester.pumpAndSettle();
      expect(service.writes, 1);
      expect(find.text('Foto sebelum'), findsOneWidget);
      expect(find.text('Foto sesudah'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Selesaikan'), findsNothing);
    },
  );
  testWidgets('non officer cannot see tasks or actions', (tester) async {
    await pumpTasks(tester, FakeOfficerService(), role: UserRole.warga);
    expect(
      find.text('Daftar tugas hanya tersedia untuk petugas.'),
      findsOneWidget,
    );
    expect(find.text('Lihat detail'), findsNothing);
  });
}
