import 'package:ecospot/core/theme/app_theme.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/providers/address_search_provider.dart';
import 'package:ecospot/providers/admin_provider.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/create_report_provider.dart';
import 'package:ecospot/providers/draft_provider.dart';
import 'package:ecospot/providers/map_provider.dart';
import 'package:ecospot/providers/officer_provider.dart';
import 'package:ecospot/providers/report_history_provider.dart';
import 'package:ecospot/providers/report_provider.dart';
import 'package:ecospot/screens/admin/dashboard_screen.dart';
import 'package:ecospot/screens/auth/login_screen.dart';
import 'package:ecospot/screens/auth/register_screen.dart';
import 'package:ecospot/screens/map/map_screen.dart';
import 'package:ecospot/screens/officer/tasks_screen.dart';
import 'package:ecospot/screens/report/create_report_screen.dart';
import 'package:ecospot/screens/report/drafts_screen.dart';
import 'package:ecospot/screens/report/history_screen.dart';
import 'package:ecospot/services/admin_overview_service.dart';
import 'package:ecospot/services/admin_service.dart';
import 'package:ecospot/services/image_service.dart';
import 'package:ecospot/services/location_service.dart';
import 'package:ecospot/services/region_recap_service.dart';
import 'package:ecospot/services/report_read_service.dart';
import 'package:ecospot/services/report_submission_service.dart';
import 'package:ecospot/widgets/status_marker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'admin_provider_test.dart' show FakeAdminService;
import 'auth_provider_test.dart' show FakeAuthService;
import 'create_report_provider_test.dart' show FakeLocations, FakeSubmission;
import 'create_report_screen_test.dart' show WidgetImages;
import 'draft_provider_test.dart' show MemoryDraftStore, FakeNetwork;
import 'map_provider_test.dart'
    show StubLocationPlatform, StubReportService, exampleReport;
import 'map_screen_test.dart' show MemoryTileProvider;
import 'officer_provider_test.dart' show FakeOfficerService;
import 'officer_screen_test.dart' show OfficerReadService, WidgetEvidenceImages;
import 'phase11_provider_test.dart' show FakeOverview;
import 'phase8_provider_test.dart' show FakeNominatim;
import 'report_read_provider_test.dart' show FakeReadService;
import 'region_recap_screen_test.dart' show FakeRegionRecapService;

Future<void> darkScreen(
  WidgetTester tester,
  Widget child, {
  UserRole role = UserRole.warga,
  List<SingleChildWidget> providers = const [],
}) async {
  await tester.binding.setSurfaceSize(const Size(420, 960));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final backend = FakeAuthService(
    id: role == UserRole.petugas ? 'officer' : role.name,
    role: role,
  );
  final auth = AuthProvider(backend);
  await auth.initialize();
  addTearDown(auth.dispose);
  addTearDown(backend.events.close);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ...providers,
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(
    Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
    Brightness.dark,
  );
  expect(tester.takeException(), isNull);
}

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

void main() {
  test('Material 3 foreground pairs remain readable in both themes', () {
    expect(
      [
        reportStatusColor(ReportStatus.baru),
        reportStatusColor(ReportStatus.diverifikasi),
        reportStatusColor(ReportStatus.diproses),
        reportStatusColor(ReportStatus.selesai),
      ],
      [Colors.red, Colors.blue, Colors.orange, Colors.green],
    );
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final c = theme.colorScheme;
      for (final pair in [
        [c.onSurface, c.surface],
        [c.onSurfaceVariant, c.surfaceContainerLow],
        [c.primary, c.surface],
        [c.error, c.surface],
        [c.onPrimary, c.primary],
        [c.onPrimaryContainer, c.primaryContainer],
        [c.onErrorContainer, c.errorContainer],
        [c.inversePrimary, c.inverseSurface],
      ]) {
        expect(contrast(pair[0], pair[1]), greaterThanOrEqualTo(4.5));
      }
    }
  });

  testWidgets(
    'dark login/register fields, validation and dialogs inherit readable theme',
    (tester) async {
      await darkScreen(tester, LoginScreen(onRegister: () {}));
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNWidgets(2));
      await darkScreen(tester, RegisterScreen(onLogin: () {}));
      expect(find.byType(TextFormField), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dark map search, legend, filter, FAB SVG and summary; status colors stay fixed',
    (tester) async {
      final search = FakeNominatim();
      addTearDown(search.dispose);
      final service = StubReportService()
        ..data = [exampleReport(ReportStatus.baru)];
      await darkScreen(
        tester,
        MapScreen(tileProviderFactory: MemoryTileProvider.new),
        providers: [
          ChangeNotifierProvider(
            create: (_) => MapProvider(
              LocationService(
                platform: StubLocationPlatform()..enabled = false,
              ),
            ),
          ),
          ChangeNotifierProvider(create: (_) => ReportProvider(service)),
          ChangeNotifierProvider(create: (_) => AddressSearchProvider(search)),
          Provider<ReportSubmissionService>(create: (_) => FakeSubmission()),
        ],
      );
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
      expect(
        svg.colorFilter,
        ColorFilter.mode(
          AppTheme.dark.colorScheme.onPrimaryContainer,
          BlendMode.srcIn,
        ),
      );
      final dot = tester.widget<Container>(
        find.descendant(
          of: find.byType(ReportMarkerDot),
          matching: find.byType(Container),
        ),
      );
      final decoration = dot.decoration! as BoxDecoration;
      expect(decoration.color, Colors.red);
      expect((decoration.border! as Border).top.color, Colors.white);
      await tester.enterText(find.byType(TextField), 'Tanjungpinang');
      await tester.tap(find.text('Cari'));
      await tester.pumpAndSettle();
      expect(find.text('Kota Tanjungpinang'), findsOneWidget);
      await tester.tap(find.byTooltip('Filter laporan'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(BottomSheet))).brightness,
        Brightness.dark,
      );
      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(StatusMarker));
      await tester.pumpAndSettle();
      expect(find.text('Ringkasan laporan'), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(BottomSheet))).brightness,
        Brightness.dark,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dark report form, location picker, history and existing detail',
    (tester) async {
      await darkScreen(
        tester,
        const CreateReportScreen(tileProviderFactory: MemoryTileProvider.new),
        providers: [
          ChangeNotifierProvider(
            create: (_) => CreateReportProvider(
              authorId: 'warga',
              service: FakeSubmission(),
              images: WidgetImages(),
              locations: FakeLocations()..result = const LocationResult(),
            ),
          ),
        ],
      );
      await tester.scrollUntilVisible(
        find.text('Lokasi belum dipilih.'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester.widget<Text>(find.text('Lokasi belum dipilih.')).style!.color,
        AppTheme.dark.colorScheme.error,
      );
      final read = FakeReadService();
      await darkScreen(
        tester,
        const HistoryScreen(tileProviderFactory: MemoryTileProvider.new),
        providers: [
          Provider<ReportReadService>.value(value: read),
          ChangeNotifierProvider(create: (_) => ReportHistoryProvider(read)),
        ],
      );
      await tester.tap(find.byKey(const ValueKey('rejected')));
      await tester.pumpAndSettle();
      expect(find.text('Alasan penolakan'), findsOneWidget);
      expect(
        Theme.of(tester.element(find.text('Alasan penolakan'))).brightness,
        Brightness.dark,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dark saved drafts screen', (tester) async {
    final network = FakeNetwork();
    addTearDown(network.events.close);
    await darkScreen(
      tester,
      const DraftsScreen(authorId: 'warga'),
      providers: [
        ChangeNotifierProvider(
          create: (context) => DraftProvider(
            MemoryDraftStore(),
            network,
            FakeSubmission(),
            context.read<AuthProvider>(),
          ),
        ),
      ],
    );
    expect(find.text('Draf tersimpan'), findsOneWidget);
  });

  testWidgets(
    'dark admin queue, rejection dialog, assignment, statistics and users',
    (tester) async {
      final admin = FakeAdminService();
      await darkScreen(
        tester,
        const AdminDashboardScreen(tileProviderFactory: MemoryTileProvider.new),
        role: UserRole.admin,
        providers: [
          Provider<AdminService>.value(value: admin),
          Provider<AdminOverviewService>(create: (_) => FakeOverview()),
          Provider<RegionRecapService>(create: (_) => FakeRegionRecapService()),
          Provider<ReportReadService>(create: (_) => FakeReadService()),
          ChangeNotifierProvider(create: (_) => AdminProvider(admin)),
        ],
      );
      await tester.tap(find.text('Tolak'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(AlertDialog))).brightness,
        Brightness.dark,
      );
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verifikasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, verifikasi'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.tap(find.text('Penugasan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Atur petugas'));
      await tester.pumpAndSettle();
      expect(find.text('Penugasan petugas'), findsOneWidget);
      Navigator.of(tester.element(find.text('Penugasan petugas'))).pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(Tab, 'Statistik'));
      await tester.tap(find.widgetWithText(Tab, 'Statistik'));
      await tester.pumpAndSettle();
      expect(find.text('Rekap wilayah'), findsOneWidget);
      expect(find.byTooltip('Muat ulang antrean'), findsNothing);
      expect(find.byTooltip('Muat ulang rekap'), findsOneWidget);
      await tester.ensureVisible(find.widgetWithText(Tab, 'Pengguna'));
      await tester.tap(find.widgetWithText(Tab, 'Pengguna'));
      await tester.pumpAndSettle();
      expect(find.text('Admin Uji (Anda)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dark officer tasks, chips and evidence detail', (tester) async {
    final tasks = FakeOfficerService();
    await darkScreen(
      tester,
      const TasksScreen(tileProviderFactory: MemoryTileProvider.new),
      role: UserRole.petugas,
      providers: [
        ChangeNotifierProvider(
          create: (_) => OfficerProvider(tasks, 'officer'),
        ),
        Provider<ReportReadService>(create: (_) => OfficerReadService(tasks)),
        Provider<ImageService>(create: (_) => WidgetEvidenceImages()),
      ],
    );
    expect(find.byType(ChoiceChip), findsWidgets);
    await tester.tap(find.text('Lihat detail').first);
    await tester.pumpAndSettle();
    expect(find.text('Detail laporan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
