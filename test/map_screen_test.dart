import 'package:ecospot/providers/map_provider.dart';
import 'package:ecospot/providers/report_provider.dart';
import 'package:ecospot/services/location_service.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/screens/map/map_screen.dart';
import 'package:ecospot/widgets/status_marker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'map_provider_test.dart'
    show StubReportService, StubLocationPlatform, exampleReport;

class MemoryTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}

Future<void> pumpMap(WidgetTester tester, StubReportService service) async {
  await tester.binding.setSurfaceSize(const Size(500, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => MapProvider(
            LocationService(platform: StubLocationPlatform()..enabled = false),
          ),
        ),
        ChangeNotifierProvider(create: (_) => ReportProvider(service)),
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
  testWidgets('OSM attribution, four status markers and no rejected marker', (
    tester,
  ) async {
    await pumpMap(tester, StubReportService());
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    await tester.tap(find.text('4'));
    await tester.pumpAndSettle();
    expect(find.byType(StatusMarker), findsNWidgets(4));
    expect(
      tester
          .widget<MarkerClusterLayerWidget>(
            find.byType(MarkerClusterLayerWidget),
          )
          .options
          .markers,
      hasLength(4),
    );
    expect(find.byKey(const ValueKey('ditolak')), findsNothing);
    final layer = tester.widget<TileLayer>(find.byType(TileLayer));
    expect(layer.urlTemplate, 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
    expect(
      layer.tileProvider.headers['User-Agent'],
      contains('com.ecospot.ecospot'),
    );
    expect(find.textContaining('GPS belum aktif'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tap marker opens report summary and missing photo is graceful', (
    tester,
  ) async {
    final service = StubReportService()
      ..data = [exampleReport(ReportStatus.baru)];
    await pumpMap(tester, service);
    await tester.tap(find.byType(StatusMarker));
    await tester.pumpAndSettle();
    expect(find.text('Ringkasan laporan'), findsOneWidget);
    expect(find.text('Plastik'), findsOneWidget);
    expect(find.text('2 dukungan'), findsOneWidget);
    expect(find.text('Belum ada foto untuk laporan ini.'), findsOneWidget);
    await tester.ensureVisible(find.text('Tutup'));
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();
    expect(find.text('Ringkasan laporan'), findsNothing);
  });

  testWidgets('empty map and refresh failure provide Indonesian feedback', (
    tester,
  ) async {
    final service = StubReportService()..data = [];
    await pumpMap(tester, service);
    expect(find.text('Belum ada laporan yang ditampilkan.'), findsOneWidget);
    service.fail = true;
    await tester.tap(find.byTooltip('Muat ulang laporan'));
    await tester.pumpAndSettle();
    expect(find.text('Laporan belum dapat dimuat.'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });
}
