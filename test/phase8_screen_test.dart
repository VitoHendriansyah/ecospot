import 'dart:async';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/providers/address_search_provider.dart';
import 'package:ecospot/providers/map_provider.dart';
import 'package:ecospot/providers/report_provider.dart';
import 'package:ecospot/screens/map/map_screen.dart';
import 'package:ecospot/services/location_service.dart';
import 'package:ecospot/services/nominatim_service.dart';
import 'package:ecospot/widgets/status_marker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'map_provider_test.dart' show StubLocationPlatform, exampleReport;
import 'map_screen_test.dart' show MemoryTileProvider;
import 'phase8_provider_test.dart'
    show FakeNominatim, CountingReports, filterReports;

Future<void> showMap(
  WidgetTester tester,
  CountingReports reports,
  FakeNominatim search,
) async {
  await tester.binding.setSurfaceSize(const Size(500, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  addTearDown(search.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ReportProvider(reports)),
        ChangeNotifierProvider(create: (_) => AddressSearchProvider(search)),
        ChangeNotifierProvider(
          create: (_) => MapProvider(
            LocationService(platform: StubLocationPlatform()..enabled = false),
          ),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: MapScreen(tileProviderFactory: MemoryTileProvider.new),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'filters rebuild cluster from cached matching reports without reloading or moving camera',
    (tester) async {
      final reports = CountingReports()..data = filterReports();
      await showMap(tester, reports, FakeNominatim());
      final before = MapCamera.of(tester.element(find.byType(TileLayer)))
          .center;
      expect(find.text('4 dari 4 laporan'), findsOneWidget);
      await tester.tap(find.byTooltip('Filter laporan'));
      await tester.pumpAndSettle();
      expect(find.text('Ditolak'), findsNothing);
      await tester.tap(find.widgetWithText(FilterChip, 'Selesai'));
      await tester.tap(find.widgetWithText(FilterChip, 'Organik'));
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();
      expect(find.text('1 dari 4 laporan'), findsOneWidget);
      expect(
        tester.widget<StatusMarker>(find.byType(StatusMarker)).report.status,
        ReportStatus.selesai,
      );
      expect(reports.calls, 1);
      expect(
        MapCamera.of(tester.element(find.byType(TileLayer))).center,
        before,
      );
      await tester.tap(find.byTooltip('Filter laporan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset filter'));
      await tester.pumpAndSettle();
      expect(find.text('4 dari 4 laporan'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(reports.calls, 1);
    },
  );
  testWidgets(
    'empty filter gives friendly message and disables fit without hiding attribution',
    (tester) async {
      await showMap(
        tester,
        CountingReports()..data = filterReports(),
        FakeNominatim(),
      );
      await tester.tap(find.byTooltip('Filter laporan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Selesai'));
      await tester.tap(find.widgetWithText(FilterChip, 'Plastik'));
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();
      expect(
        find.text('Tidak ada laporan yang sesuai filter.'),
        findsOneWidget,
      );
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton &&
                    widget.tooltip == 'Lihat semua laporan',
              ),
            )
            .onPressed,
        isNull,
      );
    },
  );
  testWidgets(
    'typing sends nothing, Cari disables during fetch and result selection moves map only',
    (tester) async {
      final search = FakeNominatim()..pending = Completer();
      final reports = CountingReports()
        ..data = [exampleReport(ReportStatus.baru)];
      await showMap(tester, reports, search);
      await tester.enterText(find.byType(TextField), 'Tanjungpinang');
      await tester.pump(const Duration(seconds: 2));
      expect(search.calls, 0);
      await tester.tap(find.widgetWithText(FilledButton, 'Cari'));
      await tester.pump();
      expect(search.calls, 1);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Cari'))
            .onPressed,
        isNull,
      );
      search.pending!.complete(search.result);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kota Tanjungpinang'));
      await tester.pumpAndSettle();
      expect(
        MapCamera.of(tester.element(find.byType(TileLayer))).center,
        const LatLng(.92, 104.45),
      );
      expect(MapCamera.of(tester.element(find.byType(TileLayer))).zoom, 16);
      expect(find.byTooltip('Lokasi hasil pencarian'), findsOneWidget);
      expect(
        tester
            .widget<MarkerClusterLayerWidget>(
              find.byType(MarkerClusterLayerWidget),
            )
            .options
            .markers,
        hasLength(1),
      );
      expect(search.calls, 1);
      expect(reports.calls, 1);
      await tester.tap(find.byTooltip('Hapus pencarian'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Lokasi hasil pencarian'), findsNothing);
    },
  );
  testWidgets(
    'Enter submits search and empty or error results leave report markers available',
    (tester) async {
      final search = FakeNominatim()..result = [];
      await showMap(
        tester,
        CountingReports()..data = [exampleReport(ReportStatus.baru)],
        search,
      );
      await tester.enterText(find.byType(TextField), 'Tidak ada');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(search.calls, 1);
      expect(find.textContaining('Alamat tidak ditemukan'), findsOneWidget);
      expect(find.byType(StatusMarker), findsOneWidget);
      search.failure = const NominatimFailure('Koneksi pencarian terganggu.');
      await tester.tap(find.widgetWithText(FilledButton, 'Cari'));
      await tester.pumpAndSettle();
      expect(find.text('Koneksi pencarian terganggu.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Cari'))
            .onPressed,
        isNotNull,
      );
    },
  );
}
