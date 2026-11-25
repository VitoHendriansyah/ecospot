import 'package:ecospot/models/admin_report.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/routing_log.dart';
import 'package:ecospot/models/status_log.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/screens/verifier/queue_screen.dart';
import 'package:ecospot/services/scoped_workflow_service.dart';
import 'package:ecospot/widgets/status_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'auth_provider_test.dart' show FakeAuthService;
import 'realtime_controller_test.dart' show FakeRealtime;

import 'package:ecospot/main.dart';

class ScopedAuth extends FakeAuthService {
  ScopedAuth() : super(role: UserRole.verifikator, id: 'verifier');
  String scopeId = 'kel';
  @override
  Future<Profile> loadProfile() async => Profile(
    id: 'verifier',
    name: 'Pemeriksa',
    role: UserRole.verifikator,
    wilayahId: scopeId,
    wilayahName: scopeId == 'kel' ? 'Kelurahan A' : 'Kelurahan B',
    wilayahLevel: 'kelurahan',
  );
}

class Workflow implements ScopedWorkflowService {
  final calls = <String>[];
  List<AdminReport> queue = [
    const AdminReport(
      report: Report(
        id: 'report',
        position: LatLng(.92, 104.45),
        wasteType: 'plastik',
        volume: 'kecil',
        status: ReportStatus.baru,
        supportCount: 0,
        wilayahId: 'kel',
        kelurahan: 'Kelurahan A',
      ),
    ),
  ];
  @override
  Future<List<AdminReport>> loadReviewQueue() async => queue;
  @override
  Future<void> reviewReport(
    Report report, {
    required bool reject,
    String? reason,
  }) async {
    calls.add(reject ? 'tolak:$reason' : 'verifikasi');
    queue = [];
  }

  @override
  Future<void> routeReport(
    Report report, {
    required String action,
    String? targetId,
    required String reason,
    required String requestId,
  }) async {
    expect(targetId, isNull);
    expect(requestId, isNotEmpty);
    calls.add('$action:$reason');
    queue = [];
  }

  @override
  Future<List<Profile>> loadEligibleOfficers(Report report) async => [];
  @override
  Future<Profile> manageScopedUser(
    Profile user,
    UserRole role,
    String wilayahId,
  ) async => user;
}

Future<Workflow> setup(WidgetTester tester) async {
  final authService = ScopedAuth();
  final auth = AuthProvider(authService);
  await auth.initialize();
  addTearDown(auth.dispose);
  addTearDown(authService.events.close);
  final work = Workflow();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        Provider<ScopedWorkflowService>.value(value: work),
      ],
      child: const MaterialApp(home: Scaffold(body: VerifierQueueScreen())),
    ),
  );
  await tester.pumpAndSettle();
  return work;
}

void main() {
  testWidgets(
    'account scope signal rebuilds the verifier queue and closes the previous subscription',
    (tester) async {
      final auth = ScopedAuth();
      final work = Workflow();
      final live = FakeRealtime();
      addTearDown(auth.events.close);
      await tester.pumpWidget(
        EcoSpotApp(
          authService: auth,
          scopedWorkflowService: work,
          realtimeService: live,
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('Plastik'), findsOneWidget);
      expect(live.active, 2);
      auth.scopeId = 'kel2';
      work.queue = [];
      for (final channel in List.of(
        live.subscriptions.where((s) => s.active),
      )) {
        channel.change();
      }
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('Plastik'), findsNothing);
      expect(find.text('Kelurahan Kelurahan B'), findsOneWidget);
      expect(live.active, 2);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 40));
      expect(live.active, 0);
    },
  );
  testWidgets(
    'verifier forwards only after a reason and then removes the report from its queue',
    (tester) async {
      final work = await setup(tester);
      await tester.tap(find.text('Teruskan: bukan wilayah saya'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Teruskan'));
      await tester.pumpAndSettle();
      expect(work.calls, isEmpty);
      expect(find.text('Alasan wajib diisi.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField),
        'Bukan kelurahan saya',
      );
      await tester.tap(find.text('Teruskan'));
      await tester.pumpAndSettle();
      expect(work.calls, ['teruskan:Bukan kelurahan saya']);
      expect(find.text('Plastik'), findsNothing);
    },
  );
  testWidgets('verifier rejects only after a mandatory reason', (tester) async {
    final work = await setup(tester);
    await tester.tap(find.text('Tolak'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tolak').last);
    await tester.pumpAndSettle();
    expect(work.calls, isEmpty);
    await tester.enterText(find.byType(TextFormField), 'Tidak sesuai');
    await tester.tap(find.text('Tolak').last);
    await tester.pumpAndSettle();
    expect(work.calls, ['tolak:Tidak sesuai']);
  });
  testWidgets(
    'routing appears between stored status events and retains its reason',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatusTimeline(
              canRead: true,
              logs: [
                StatusLog(
                  id: 'new',
                  reportId: 'r',
                  status: ReportStatus.baru,
                  createdAt: DateTime.utc(2026, 11, 24, 1),
                ),
                StatusLog(
                  id: 'verified',
                  reportId: 'r',
                  status: ReportStatus.diverifikasi,
                  createdAt: DateTime.utc(2026, 11, 24, 3),
                ),
              ],
              routingLogs: [
                RoutingLog(
                  id: 'forward',
                  action: 'teruskan',
                  from: 'Kelurahan A',
                  to: 'Kecamatan A',
                  reason: 'Salah wilayah',
                  createdAt: DateTime.utc(2026, 11, 24, 2),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Diteruskan ke kecamatan'), findsOneWidget);
      expect(find.text('Salah wilayah'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Dilaporkan')).dy,
        lessThan(tester.getTopLeft(find.text('Diteruskan ke kecamatan')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Diteruskan ke kecamatan')).dy,
        lessThan(tester.getTopLeft(find.text('Diverifikasi')).dy),
      );
    },
  );
}
