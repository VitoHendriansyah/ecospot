import 'dart:typed_data';

import 'package:ecospot/models/region_recap.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_detail.dart';
import 'package:ecospot/screens/admin/region_recap_screen.dart';
import 'package:ecospot/screens/auth/login_screen.dart';
import 'package:ecospot/screens/map/map_screen.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/map_provider.dart';
import 'package:ecospot/providers/report_provider.dart';
import 'package:ecospot/services/guest_service.dart';
import 'package:ecospot/services/location_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'auth_provider_test.dart' show FakeAuthService;
import 'map_provider_test.dart' show StubLocationPlatform, exampleReport;
import 'map_screen_test.dart' show MemoryTileProvider;
import 'region_recap_screen_test.dart' show recapFixture;

class FakeGuestService implements GuestService {
  @override
  Future<List<Report>> loadMapReports() async => [
    exampleReport(ReportStatus.baru),
  ];
  @override
  Future<List<Report>> loadNearbyMapReports(LatLng center, int radiusMeters) =>
      loadMapReports();
  @override
  Future<Uint8List?> loadPreviewPhoto(String reportId) async => null;
  @override
  Future<GuestDetail> loadGuestDetail(String id) async => GuestDetail(
    ReportDetail(
      report: exampleReport(ReportStatus.baru),
      photos: [],
      logs: [],
    ),
    [],
  );
  @override
  Future<ReportDetail> loadReportDetail(String reportId) async =>
      (await loadGuestDetail(reportId)).detail;
  @override
  Future<Uint8List> loadReportPhoto(String url) async => Uint8List(0);
  @override
  Future<List<Report>> loadMyReports() async => [];
  @override
  Future<RegionRecap> loadRegionRecap({
    String? wilayahId,
    String? groupLevel,
    RecapPeriod period = RecapPeriod.all,
    int? year,
  }) async => recapFixture(period: period, year: year);
}

void main() {
  testWidgets('guest entry works while signed out without authenticating', (
    tester,
  ) async {
    final service = FakeAuthService();
    final auth = AuthProvider(service);
    await auth.initialize();
    addTearDown(auth.dispose);
    addTearDown(service.events.close);
    var entered = false;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: MaterialApp(
          home: LoginScreen(onRegister: () {}, onGuest: () => entered = true),
        ),
      ),
    );
    await tester.ensureVisible(find.text('Lanjut sebagai Guest'));
    await tester.tap(find.text('Lanjut sebagai Guest'));
    expect(entered, isTrue);
    expect(auth.status, AuthStatus.signedOut);
    expect(service.signInCalls, 0);
  });

  testWidgets(
    'public map report action delegates to login and summary opens guest detail',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final service = FakeGuestService();
      var asked = false;
      String? opened;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(
              create: (_) => MapProvider(
                LocationService(
                  platform: StubLocationPlatform()..enabled = false,
                ),
              ),
            ),
            ChangeNotifierProvider(create: (_) => ReportProvider(service)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MapScreen(
                tileProviderFactory: MemoryTileProvider.new,
                onGuestLogin: () => asked = true,
                onGuestDetail: (id) async {
                  opened = id;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      expect(asked, isTrue);
      await tester.tap(find.byTooltip('Lihat semua laporan'));
      await tester.pumpAndSettle();
      final marker = find.byKey(ValueKey(exampleReport(ReportStatus.baru).id));
      await tester.tap(marker);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lihat detail'));
      await tester.tap(find.text('Lihat detail'));
      await tester.pumpAndSettle();
      expect(opened, exampleReport(ReportStatus.baru).id);
    },
  );

  testWidgets('public recap omits export and administrative response metrics', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(500, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: RegionRecapScreen(service: FakeGuestService(), publicMode: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('recap-export')), findsNothing);
    await tester.ensureVisible(find.text('Waktu respons'));
    await tester.tap(find.text('Waktu respons'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('response-metric-created_completed')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('response-metric-created_verified')),
      findsNothing,
    );
    expect(find.text('Pernah diteruskan'), findsNothing);
    expect(find.textContaining('Median:'), findsNothing);
  });
}
