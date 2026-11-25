import 'package:ecospot/models/report.dart';
import 'package:ecospot/providers/address_search_provider.dart';
import 'package:ecospot/providers/map_provider.dart';
import 'package:ecospot/providers/report_provider.dart';
import 'package:ecospot/screens/map/map_screen.dart';
import 'package:ecospot/services/location_service.dart';
import 'package:ecospot/core/theme/app_theme.dart';
import 'package:ecospot/widgets/status_marker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'map_provider_test.dart' show StubLocationPlatform;
import 'map_screen_test.dart' show MemoryTileProvider;
import 'phase8_provider_test.dart' show FakeNominatim, filterReports;
import 'map_radius_provider_test.dart' show RadiusReports;

Future<void> radiusMap(
  WidgetTester tester,
  RadiusReports service, {
  bool gps = false,
  Brightness brightness = Brightness.light,
}) async {
  await tester.binding.setSurfaceSize(const Size(500, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final nominatim = FakeNominatim();
  addTearDown(nominatim.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ReportProvider(service)),
        ChangeNotifierProvider(
          create: (_) => MapProvider(
            LocationService(platform: StubLocationPlatform()..enabled = gps),
          ),
        ),
        ChangeNotifierProvider(create: (_) => AddressSearchProvider(nominatim)),
      ],
      child: MaterialApp(
        theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
        home: Scaffold(
          body: MapScreen(tileProviderFactory: MemoryTileProvider.new),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> openFilters(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Filter laporan'));
  await tester.pumpAndSettle();
}

Future<void> applyFilters(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Terapkan'));
  await tester.tap(find.text('Terapkan'));
  await tester.pumpAndSettle();
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'radius disabled on fallback, enabled by search, combined filters survive center loss in $brightness',
      (tester) async {
        final service = RadiusReports()..nearby = [filterReports()[3]];
        await radiusMap(tester, service, brightness: brightness);
        await openFilters(tester);
        for (final label in ['1 km', '3 km', '5 km']) {
          expect(
            tester
                .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
                .onSelected,
            isNull,
          );
        }
        expect(find.textContaining('Aktifkan lokasi'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilterChip, 'Selesai'));
        await tester.tap(find.widgetWithText(FilterChip, 'Organik'));
        await applyFilters(tester);
        expect(service.calls, isEmpty);
        expect(
          tester.widget<StatusMarker>(find.byType(StatusMarker)).report.status,
          ReportStatus.selesai,
        );
        await tester.enterText(find.byType(TextField), 'Tanjungpinang');
        await tester.tap(find.text('Cari'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kota Tanjungpinang'));
        await tester.pumpAndSettle();
        await openFilters(tester);
        final chip = find.widgetWithText(ChoiceChip, '3 km');
        expect(tester.widget<ChoiceChip>(chip).onSelected, isNotNull);
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await applyFilters(tester);
        expect(service.calls.single.meters, 3000);
        expect(service.calls.single.center.latitude, .92);
        expect(find.text('Radius 3 km dari hasil pencarian'), findsOneWidget);
        expect(
          tester.widget<StatusMarker>(find.byType(StatusMarker)).report.status,
          ReportStatus.selesai,
        );
        await tester.tap(find.byTooltip('Hapus pencarian'));
        await tester.pumpAndSettle();
        expect(find.byType(StatusMarker), findsNothing);
        expect(find.textContaining('Aktifkan lokasi'), findsWidgets);
        await openFilters(tester);
        final all = find.widgetWithText(ChoiceChip, 'Semua');
        await tester.ensureVisible(all);
        await tester.tap(all);
        await applyFilters(tester);
        expect(
          tester.widget<StatusMarker>(find.byType(StatusMarker)).report.status,
          ReportStatus.selesai,
        );
        expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
        expect(service.globalCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'GPS is used until search selection, clearing search returns to GPS',
    (tester) async {
      final service = RadiusReports()..nearby = [filterReports()[0]];
      await radiusMap(tester, service, gps: true);
      final map = tester.element(find.byType(MapScreen)).read<MapProvider>();
      await openFilters(tester);
      final chip = find.widgetWithText(ChoiceChip, '1 km');
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await applyFilters(tester);
      expect(service.calls.single.center, map.location.position);
      await tester.enterText(find.byType(TextField), 'Tanjungpinang');
      await tester.tap(find.text('Cari'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kota Tanjungpinang'));
      await tester.pumpAndSettle();
      expect(service.calls.length, 2);
      expect(service.calls.last.center.latitude, .92);
      await tester.tap(find.byTooltip('Hapus pencarian'));
      await tester.pumpAndSettle();
      expect(service.calls.length, 3);
      expect(service.calls.last.center, map.location.position);
      expect(find.text('Radius 1 km dari lokasi saya'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
