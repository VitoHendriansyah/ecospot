import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/create_report_provider.dart';
import 'package:ecospot/providers/report_detail_provider.dart';
import 'package:ecospot/screens/report/create_report_screen.dart';
import 'package:ecospot/screens/report/detail_screen.dart';
import 'package:ecospot/services/image_service.dart';
import 'package:ecospot/services/report_interaction_service.dart';
import 'package:ecospot/services/report_read_service.dart';
import 'package:ecospot/widgets/nearby_reports_dialog.dart';
import 'package:ecospot/widgets/report_interactions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'auth_provider_test.dart' show FakeAuthService;
import 'create_report_provider_test.dart' show FakeLocations, FakeSubmission;
import 'create_report_screen_test.dart' show WidgetImages, finalScrollToSend;
import 'map_screen_test.dart' show MemoryTileProvider;
import 'phase7_provider_test.dart' show FakeInteractions;
import 'report_read_provider_test.dart' show FakeReadService, historyReport;

void main() {
  Future<void> detail(WidgetTester tester, FakeInteractions service) async {
    await tester.binding.setSurfaceSize(const Size(440, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final reads = FakeReadService()
      ..reports = [historyReport('report', ReportStatus.baru)];
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ReportReadService>.value(value: reads),
          Provider<ReportInteractionService>.value(value: service),
          ChangeNotifierProvider(
            create: (_) => ReportDetailProvider(reads, 'report')..load(),
          ),
        ],
        child: const MaterialApp(
          home: ReportDetailScreen(
            viewerId: 'warga',
            viewerRole: UserRole.warga,
            tileProviderFactory: MemoryTileProvider.new,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(ReportInteractions));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'detail shows server count and second support message without increment',
    (tester) async {
      final service = FakeInteractions();
      await detail(tester, service);
      expect(find.text('Dukungan: 2'), findsOneWidget);
      await tester.ensureVisible(find.text('Saya juga melihat ini'));
      await tester.tap(find.text('Saya juga melihat ini'));
      await tester.pumpAndSettle();
      expect(find.text('Dukungan: 3'), findsOneWidget);
      await tester.tap(find.text('Saya juga melihat ini'));
      await tester.pumpAndSettle();
      expect(find.text('Anda sudah mendukung laporan ini.'), findsOneWidget);
      expect(service.supportCalls, 1);
    },
  );
  testWidgets(
    'comment over 500 rejected; valid comment displays author and clears field',
    (tester) async {
      final service = FakeInteractions();
      await detail(tester, service);
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'x' * 501);
      await tester.ensureVisible(find.text('Kirim komentar'));
      await tester.tap(find.text('Kirim komentar'));
      await tester.pumpAndSettle();
      expect(service.commentAttempts, isEmpty);
      expect(
        find.text('Komentar wajib diisi, maksimal 500 karakter.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(
        find.byType(TextField),
        'Sampah bertambah sejak pagi.',
      );
      await tester.ensureVisible(find.text('Kirim komentar'));
      await tester.tap(find.text('Kirim komentar'));
      await tester.pumpAndSettle();
      expect(find.text('Warga uji'), findsOneWidget);
      expect(find.text('Sampah bertambah sejak pagi.'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
    },
  );
  testWidgets(
    'comment upload failure preserves entered text and dedicated error notice',
    (tester) async {
      final service = FakeInteractions();
      await detail(tester, service);
      service.failure = const InteractionFailure(
        'Komentar belum terkirim. Periksa internet.',
      );
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(
        find.byType(TextField),
        'Komentar tersimpan di form',
      );
      await tester.ensureVisible(find.text('Kirim komentar'));
      await tester.tap(find.text('Kirim komentar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Komentar belum terkirim. Periksa internet.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Komentar tersimpan di form',
      );
      expect(find.text('Coba kirim komentar lagi'), findsOneWidget);
    },
  );
  testWidgets('duplicate dialog supports selecting another nearby report', (
    tester,
  ) async {
    final first = historyReport('first', ReportStatus.baru);
    final second = historyReport('second', ReportStatus.diverifikasi);
    DuplicateChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                choice = await showDialog<DuplicateChoice>(
                  context: context,
                  builder: (_) => NearbyReportsDialog(reports: [first, second]),
                );
              },
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Deskripsi second'));
    await tester.tap(find.text('Dukung laporan itu'));
    await tester.pumpAndSettle();
    expect(choice!.reportId, 'second');
  });

  for (final supportInstead in [true, false]) {
    testWidgets(
      'real create form ${supportInstead ? 'supports existing without creating' : 'still submits after duplicate warning'}',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(440, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final authService = FakeAuthService(id: 'warga');
        final auth = AuthProvider(authService);
        await auth.initialize();
        addTearDown(auth.dispose);
        addTearDown(authService.events.close);
        final interactions = FakeInteractions();
        interactions.nearby = [interactions.report];
        final sends = FakeSubmission();
        final state = CreateReportProvider(
          authorId: 'warga',
          service: sends,
          images: WidgetImages(),
          locations: FakeLocations(),
          interactions: interactions,
        );
        await state.addPhotos(PhotoSource.gallery);
        state.selectPosition(const LatLng(.92, 104.45));
        state.wasteType = WasteType.plastik;
        state.volume = WasteVolume.sedang;
        addTearDown(state.dispose);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: auth),
              ChangeNotifierProvider.value(value: state),
            ],
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: FilledButton(
                    onPressed: () => Navigator.push<Report>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CreateReportScreen(
                          tileProviderFactory: MemoryTileProvider.new,
                        ),
                      ),
                    ),
                    child: const Text('Buka form'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Buka form'));
        await tester.pumpAndSettle();
        finalScrollToSend(tester);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kirim laporan'));
        // The submission remains locked with a loading indicator behind the
        // decision dialog; settle only its entrance animation.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('Ada laporan di dekat sini'), findsOneWidget);
        expect(sends.requests, isEmpty);
        await tester.tap(
          find.text(supportInstead ? 'Dukung laporan itu' : 'Tetap kirim'),
        );
        await tester.pumpAndSettle();
        expect(interactions.supportCalls, supportInstead ? 1 : 0);
        expect(sends.requests, hasLength(supportInstead ? 0 : 1));
        expect(find.byType(CreateReportScreen), findsNothing);
      },
    );
  }
}
