import 'package:ecospot/models/region_recap.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/admin_overview_provider.dart';
import 'package:ecospot/screens/admin/region_recap_screen.dart';
import 'package:ecospot/screens/admin/stats_screen.dart';
import 'package:ecospot/services/region_recap_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'phase11_provider_test.dart' show FakeOverview, FakeShare;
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
    'statistics opens scoped recap while preserving existing CSV action',
    (tester) async {
      final share = FakeShare();
      final overview = AdminOverviewProvider(FakeOverview(), 'admin', share);
      final recap = NavigationRecapService();
      addTearDown(overview.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: overview),
            Provider<RegionRecapService>.value(value: recap),
          ],
          child: const MaterialApp(home: Scaffold(body: StatsScreen())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rekap wilayah dan waktu respons'));
      await tester.pumpAndSettle();
      expect(find.byType(RegionRecapScreen), findsOneWidget);
      expect(find.text('Rekap wilayah'), findsOneWidget);
      expect(recap.calls, 1);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Ekspor CSV'), 300);
      await tester.tap(find.text('Ekspor CSV'));
      await tester.pumpAndSettle();
      expect(share.calls, 1);
      expect(share.bytes, isNotEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
