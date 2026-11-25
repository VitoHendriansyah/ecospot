import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/create_report_provider.dart';
import 'package:ecospot/screens/report/create_report_screen.dart';
import 'package:ecospot/services/image_service.dart';
import 'package:ecospot/services/location_service.dart';
import 'package:ecospot/widgets/report_location_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'auth_provider_test.dart' show FakeAuthService;
import 'create_report_provider_test.dart' show FakeLocations, FakeSubmission;
import 'map_screen_test.dart' show MemoryTileProvider;

class WidgetImages extends ImageService {
  @override
  Future<List<ReportPhoto>> pick(PhotoSource source, int remaining) async => [
    ReportPhoto(id: newReportId(), bytes: TileProvider.transparentImage),
  ];
}

void finalScrollToSend(WidgetTester tester) {
  final scrollable = find
      .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
      .first;
  final position = tester.state<ScrollableState>(scrollable).position;
  position.jumpTo(position.maxScrollExtent);
}

void main() {
  testWidgets(
    'mini map tap and dragging pin change actual selected coordinates',
    (tester) async {
      LatLng? point;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => ReportLocationPicker(
                position: point,
                enabled: true,
                tileProviderFactory: MemoryTileProvider.new,
                onChanged: (value) => setState(() => point = value),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(point, isNull);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      final mapRect = tester.getRect(find.byType(FlutterMap));
      await tester.tapAt(mapRect.center + const Offset(60, 30));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      final selected = point!;
      await tester.drag(
        find.bySemanticsLabel('Pin lokasi laporan, geser untuk memindahkan'),
        const Offset(60, 0),
      );
      await tester.pumpAndSettle();
      expect(point!.longitude, greaterThan(selected.longitude));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'warga fills form, required photo/location validated, success returns Baru',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final authService = FakeAuthService(id: 'warga');
      final auth = AuthProvider(authService);
      await auth.initialize();
      final service = FakeSubmission();
      final state = CreateReportProvider(
        authorId: 'warga',
        service: service,
        images: WidgetImages(),
        locations: FakeLocations()..result = const LocationResult(),
      );
      addTearDown(auth.dispose);
      addTearDown(state.dispose);
      addTearDown(authService.events.close);
      Report? result;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider.value(value: state),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async {
                      result = await Navigator.push<Report>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const CreateReportScreen(
                            tileProviderFactory: MemoryTileProvider.new,
                          ),
                        ),
                      );
                    },
                    child: const Text('Buka form'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka form'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<WasteType>),
      );
      await tester.tap(find.byType(DropdownButtonFormField<WasteType>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plastik').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<WasteVolume>),
      );
      await tester.tap(find.byType(DropdownButtonFormField<WasteVolume>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sedang').last);
      await tester.pumpAndSettle();
      finalScrollToSend(tester);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Kirim laporan'));
      await tester.tap(find.text('Kirim laporan'));
      await tester.pumpAndSettle();
      expect(find.text('Tambahkan 1–3 foto titik sampah.'), findsOneWidget);
      expect(service.requests, isEmpty);
      await state.addPhotos(PhotoSource.camera);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ListView), findsOneWidget);
      expect(state.locked, isFalse);
      finalScrollToSend(tester);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Kirim laporan'));
      await tester.tap(find.text('Kirim laporan'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih lokasi titik sampah pada peta.'), findsOneWidget);
      state.selectPosition(const LatLng(.9187, 104.4553));
      await tester.pumpAndSettle();
      finalScrollToSend(tester);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Kirim laporan'));
      await tester.tap(find.text('Kirim laporan'));
      await tester.pumpAndSettle();
      expect(result!.status, ReportStatus.baru);
      expect(service.requests.single.wasteType, WasteType.plastik);
      expect(service.requests.single.photos, hasLength(1));
      expect(find.text('Buka form'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
