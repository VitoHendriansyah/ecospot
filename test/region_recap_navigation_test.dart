import 'package:ecospot/models/region_recap.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/screens/admin/region_recap_screen.dart';
import 'package:ecospot/screens/admin/stats_screen.dart';
import 'package:ecospot/services/region_recap_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ecospot/services/report_export_service.dart';

import 'phase11_provider_test.dart' show FakeShare;
import 'region_recap_screen_test.dart'
    show ExportRecapFake, recapScrollTo, recapFixture, recapKelA, recapScope;
import 'region_recap_service_test.dart' show recapResponse;
import 'auth_provider_test.dart' show FakeAuthService;

class RecapScopedAuth extends FakeAuthService {
  RecapScopedAuth() : super(id: 'admin', role: UserRole.admin);
  String scopeId = 'district-a';
  @override
  Future<Profile> loadProfile() async => Profile(
    id: 'admin',
    name: 'Admin',
    role: role,
    wilayahId: scopeId,
    wilayahLevel: 'kecamatan',
  );
}

class NavigationRecapService implements RegionRecapService {
  int calls = 0;
  @override
  Future<RegionRecap> loadRegionRecap({
    String? wilayahId,
    String? groupLevel,
    RecapPeriod period = RecapPeriod.all,
    int? year,
  }) async {
    calls++;
    return RegionRecap.fromJson(recapResponse());
  }
}

void main() {
  testWidgets(
    'scope changes hide a previously loaded pushed recap immediately',
    (tester) async {
      final backend = RecapScopedAuth();
      final auth = AuthProvider(backend);
      await auth.initialize();
      addTearDown(auth.dispose);
      addTearDown(backend.events.close);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(
            home: RegionRecapScreen(
              service: NavigationRecapService(),
              viewerId: 'admin',
              viewerScopeId: 'district-a',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Cakupan akun: Kecamatan A'), findsOneWidget);
      backend.scopeId = 'district-b';
      await auth.reloadProfile(keepCurrentProfile: true);
      await tester.pumpAndSettle();
      expect(find.textContaining('Sesi atau cakupan berubah'), findsOneWidget);
      expect(find.textContaining('Cakupan akun: Kecamatan A'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'statistics directly shows territorial recap and only filtered CSV, without a second route',
    (tester) async {
      final share = FakeShare();
      final recap = ExportRecapFake();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<RegionRecapService>.value(value: recap),
            Provider<CsvShareService>.value(value: share),
          ],
          child: const MaterialApp(home: Scaffold(body: StatsScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rekap wilayah'), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('Rekap wilayah dan waktu respons'), findsNothing);
      expect(find.text('Total selesai'), findsNothing);
      expect(find.text('Jumlah per jenis sampah'), findsNothing);
      expect(find.text('Ekspor CSV'), findsNothing);
      expect(recap.requests, hasLength(1));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      expect(navigator.canPop(), isFalse);

      await recapScrollTo(tester, find.byKey(const ValueKey('recap-export')));
      await tester.tap(find.byKey(const ValueKey('recap-export')));
      await tester.pumpAndSettle();
      expect(recap.exports, 1);
      expect(share.calls, 1);
      expect(share.bytes, isNotEmpty);

      await recapScrollTo(
        tester,
        find.byKey(const ValueKey('recap-section-trends')),
      );
      await tester.tap(find.byKey(const ValueKey('recap-section-trends')));
      await tester.pumpAndSettle();
      await recapScrollTo(tester, find.text('Perbandingan antar tahun'));
      expect(find.text('Jumlah laporan dalam periode'), findsNothing);
      expect(recap.requests, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sections and collapsed filters preserve territory, year and CSV selection',
    (tester) async {
      final service = ExportRecapFake();
      final share = FakeShare();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<RegionRecapService>.value(value: service),
            Provider<CsvShareService>.value(value: share),
          ],
          child: const MaterialApp(home: Scaffold(body: StatsScreen())),
        ),
      );
      await tester.pumpAndSettle();
      final level = tester.widget<DropdownButton<String>>(
        find.descendant(
          of: find.byKey(const ValueKey('recap-level-kecamatan')),
          matching: find.byType(DropdownButton<String>),
        ),
      );
      level.onChanged!('kelurahan');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('recap-period-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Per tahun').last);
      await tester.pumpAndSettle();
      final year = tester.widget<DropdownButton<int>>(
        find.descendant(
          of: find.byKey(const ValueKey('recap-year-2026')),
          matching: find.byType(DropdownButton<int>),
        ),
      );
      year.onChanged!(2024);
      await tester.pumpAndSettle();
      final requestCount = service.requests.length;
      await recapScrollTo(tester, find.text('Filter rekap'));
      await tester.tap(find.text('Filter rekap'));
      await tester.pumpAndSettle();
      for (final section in ['trends', 'response', 'summary']) {
        await recapScrollTo(
          tester,
          find.byKey(ValueKey('recap-section-$section')),
        );
        await tester.tap(find.byKey(ValueKey('recap-section-$section')));
        await tester.pumpAndSettle();
      }
      expect(service.requests.length, requestCount);
      await recapScrollTo(tester, find.byKey(const ValueKey('recap-export')));
      await tester.tap(find.byKey(const ValueKey('recap-export')));
      await tester.pumpAndSettle();
      expect(service.exportedSelection!.selected.id, recapKelA.id);
      expect(service.exportedSelection!.groupLevel, 'kelurahan');
      expect(service.exportedSelection!.period, RecapPeriod.year);
      expect(service.exportedSelection!.selectedYear, 2024);
      expect(share.calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'city admin can select every supported level without mixing region types',
    (tester) async {
      const city = RegionOption(
        id: 'city',
        name: 'Tanjungpinang',
        level: 'kota',
      );
      const regions = [city, recapScope, recapKelA];
      final service = ExportRecapFake()
        ..respond = (request) async {
          final selected = regions.firstWhere(
            (r) => r.id == (request.wilayahId ?? city.id),
          );
          return recapFixture(
            scope: city,
            regions: regions,
            selected: selected,
            groupLevel: request.level ?? selected.level,
          );
        };
      await tester.pumpWidget(
        Provider<RegionRecapService>.value(
          value: service,
          child: const MaterialApp(home: Scaffold(body: StatsScreen())),
        ),
      );
      await tester.pumpAndSettle();
      for (final selectedLevel in ['kota', 'kecamatan', 'kelurahan', 'kota']) {
        final level = tester.widget<DropdownButton<String>>(
          find.descendant(
            of: find.byWidgetPredicate(
              (w) =>
                  w is DropdownButtonFormField<String> &&
                  w.key.toString().contains('recap-level-'),
            ),
            matching: find.byType(DropdownButton<String>),
          ),
        );
        expect(level.items!.map((item) => item.value), [
          'kota',
          'kecamatan',
          'kelurahan',
        ]);
        level.onChanged!(selectedLevel);
        await tester.pumpAndSettle();
        final region = tester.widget<DropdownButton<String>>(
          find.descendant(
            of: find.byWidgetPredicate(
              (w) =>
                  w is DropdownButtonFormField<String> &&
                  w.key.toString().contains('recap-region-'),
            ),
            matching: find.byType(DropdownButton<String>),
          ),
        );
        expect(region.items!.map((item) => item.value), [
          regions.firstWhere((r) => r.level == selectedLevel).id,
        ]);
      }
      expect(tester.takeException(), isNull);
    },
  );
}
