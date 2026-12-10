import 'package:ecospot/main.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/screens/admin/region_recap_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/admin_provider_test.dart' show FakeAdminService;
import '../test/auth_provider_test.dart' show FakeAuthService;
import '../test/region_recap_screen_test.dart'
    show ExportRecapFake, recapScrollTo;

class _DistrictAdminAuth extends FakeAuthService {
  _DistrictAdminAuth() : super(role: UserRole.admin);

  @override
  Future<Profile> loadProfile() async => Profile(
    id: id!,
    name: 'Admin Uji',
    role: role,
    wilayahId: 'district-a',
    wilayahLevel: 'kecamatan',
  );
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const collectEvidence = bool.fromEnvironment('ECOSPOT_TEST_EVIDENCE');
  const profile = bool.fromEnvironment('ECOSPOT_TEST_PROFILE');

  testWidgets('Android: login, rekap kelurahan, dan logout dengan data uji', (
    tester,
  ) async {
    final auth = _DistrictAdminAuth();
    final recap = ExportRecapFake();
    addTearDown(auth.events.close);
    // Use Flutter's test keyboard so the emulator IME cannot interleave input.
    tester.testTextInput.register();
    addTearDown(tester.testTextInput.unregister);
    await tester.pumpWidget(
      EcoSpotApp(
        authService: auth,
        adminService: FakeAdminService(),
        regionRecapService: recap,
      ),
    );
    await tester.pumpAndSettle();

    final email = find.widgetWithText(TextFormField, 'Email');
    final password = find.widgetWithText(TextFormField, 'Kata sandi');
    await tester.enterText(email, 'admin@example.test');
    await tester.pump();
    await tester.enterText(password, 'sandi-uji-123');
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final signIn = find.widgetWithText(FilledButton, 'Masuk');
    await tester.ensureVisible(signIn);
    await tester.pumpAndSettle();
    await tester.tap(signIn.hitTestable());
    final dashboard = find.text('Dashboard admin');
    for (
      var attempt = 0;
      attempt < 30 && dashboard.evaluate().isEmpty;
      attempt++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(auth.signInCalls, 1);
    expect(dashboard, findsOneWidget);

    final statistics = find.widgetWithText(Tab, 'Statistik');
    await tester.ensureVisible(statistics);
    await tester.tap(statistics);
    await tester.pumpAndSettle();
    expect(find.byType(RegionRecapScreen), findsOneWidget);
    expect(find.textContaining('Cakupan akun: Kecamatan A'), findsOneWidget);

    final level = find.byKey(const ValueKey('recap-level-kecamatan'));
    Future<void> chooseKelurahan() async {
      await tester.ensureVisible(level);
      await tester.tap(level);
      await tester.pumpAndSettle();
      expect(find.text('Kota'), findsNothing);
      await tester.tap(find.text('Kelurahan').last);
      await tester.pumpAndSettle();
    }

    if (profile) {
      // The engine batches FrameTiming callbacks on a profile build.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 2)),
      );
      final timings = <FrameTiming>[];
      void collect(List<FrameTiming> frames) => timings.addAll(frames);
      SchedulerBinding.instance.addTimingsCallback(collect);
      try {
        await chooseKelurahan();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(seconds: 2)),
        );
      } finally {
        SchedulerBinding.instance.removeTimingsCallback(collect);
      }
      expect(timings, isNotEmpty, reason: 'Filter frames must be recorded.');
      (binding.reportData ??= {})['rekap_filter'] = [
        for (final timing in timings)
          {
            'build_ms': timing.buildDuration.inMicroseconds / 1000,
            'raster_ms': timing.rasterDuration.inMicroseconds / 1000,
            'total_ms': timing.totalSpan.inMicroseconds / 1000,
          },
      ];
    } else {
      await chooseKelurahan();
    }
    expect(recap.requests.last.level, 'kelurahan');
    final region = find.byKey(const ValueKey('recap-region-kel-a'));
    final picker = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: region,
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(picker.items!.map((item) => item.value), ['kel-a', 'kel-b']);

    if (collectEvidence) {
      await binding.convertFlutterSurfaceToImage();
      await tester.ensureVisible(region);
      await tester.tap(region);
      await tester.pumpAndSettle();
      await binding.takeScreenshot('01-rekap-cakupan-kelurahan');
      await tester.tap(find.text('Kelurahan A').last);
      await tester.pumpAndSettle();
    }

    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final export = find.byKey(const ValueKey('recap-export'));
    await tester.pumpAndSettle();
    await recapScrollTo(tester, export);
    expect(find.text('Ekspor CSV sesuai filter').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (collectEvidence) {
      await binding.takeScreenshot('02-rekap-teks-130-persen');
    }

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    final logout = find.widgetWithText(OutlinedButton, 'Keluar');
    await tester.scrollUntilVisible(logout, 140);
    await tester.tap(logout);
    await tester.pumpAndSettle();
    final confirm = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Keluar'),
    );
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('Masuk ke EcoSpot'), findsOneWidget);
    expect(auth.currentUserId, isNull);
    if (collectEvidence) await binding.takeScreenshot('03-setelah-logout');
  });
}
