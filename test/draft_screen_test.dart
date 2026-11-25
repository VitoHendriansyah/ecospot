import 'package:ecospot/main.dart';
import 'package:ecospot/models/draft.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/draft_provider.dart';
import 'package:ecospot/providers/report_history_provider.dart';
import 'package:ecospot/screens/report/history_screen.dart';
import 'package:ecospot/services/auth_service.dart';
import 'package:ecospot/widgets/draft_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'auth_provider_test.dart' show FakeAuthService;
import 'create_report_provider_test.dart' show FakeSubmission;
import 'draft_database_test.dart' show draftOwner, sampleSubmission;
import 'draft_provider_test.dart' show MemoryDraftStore, FakeNetwork;
import 'report_read_provider_test.dart' show FakeReadService;

void main() {
  testWidgets(
    'Riwayat keeps local waiting drafts visible while server history fails offline',
    (tester) async {
      final store = MemoryDraftStore();
      await store.save(sampleSubmission(), duplicateCheckComplete: false);
      final network = FakeNetwork();
      final service = FakeAuthService(id: draftOwner);
      final auth = AuthProvider(service);
      await auth.initialize();
      final drafts = DraftProvider(store, network, FakeSubmission(), auth);
      final history = ReportHistoryProvider(
        FakeReadService()..failHistory = true,
      );
      addTearDown(() async {
        drafts.dispose();
        history.dispose();
        auth.dispose();
        await service.events.close();
        await network.events.close();
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider.value(value: drafts),
            ChangeNotifierProvider.value(value: history),
          ],
          child: const MaterialApp(home: Scaffold(body: HistoryScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Menunggu kirim'), findsOneWidget);
      expect(find.text('Rumah tangga · Sedang'), findsOneWidget);
      expect(find.textContaining('Riwayat belum'), findsOneWidget);
      await tester.tap(find.byTooltip('Hapus draf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(store.rows, hasLength(1));
      await tester.tap(find.byTooltip('Hapus draf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();
      expect(store.rows, isEmpty);
      expect(find.text('Menunggu kirim'), findsNothing);
    },
  );

  testWidgets('review draft has visible duplicate message and Tinjau action', (
    tester,
  ) async {
    final store = MemoryDraftStore();
    final row = await store.save(
      sampleSubmission(),
      duplicateCheckComplete: false,
    );
    await store.setStatus(row, DraftStatus.review);
    final network = FakeNetwork();
    final service = FakeAuthService(id: draftOwner);
    final auth = AuthProvider(service);
    await auth.initialize();
    final drafts = DraftProvider(store, network, FakeSubmission(), auth);
    addTearDown(() async {
      drafts.dispose();
      auth.dispose();
      await service.events.close();
      await network.events.close();
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: drafts),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: DraftList())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Menunggu kirim'), findsOneWidget);
    expect(find.text('Tinjau'), findsOneWidget);
    expect(find.textContaining('50 meter'), findsOneWidget);
  });

  testWidgets(
    'offline restored session can open only its local drafts without loading a role home',
    (tester) async {
      final store = MemoryDraftStore();
      await store.save(sampleSubmission(), duplicateCheckComplete: false);
      final network = FakeNetwork();
      final auth = FakeAuthService(id: draftOwner)
        ..profileFailure = const AuthFailure(
          'Profil belum dapat dimuat.',
          isTransient: true,
        );
      addTearDown(() async {
        await auth.events.close();
        await network.events.close();
      });
      await tester.pumpWidget(
        EcoSpotApp(
          authService: auth,
          reportSubmissionService: FakeSubmission(),
          draftStore: store,
          networkMonitor: network,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Lihat draf tersimpan'), findsOneWidget);
      expect(find.text('Peta'), findsNothing);
      await tester.tap(find.text('Lihat draf tersimpan'));
      await tester.pumpAndSettle();
      expect(find.text('Draf tersimpan'), findsOneWidget);
      expect(find.text('Menunggu kirim'), findsOneWidget);
      final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Coba kirim'),
      );
      expect(button.onPressed, isNull);
    },
  );
}
