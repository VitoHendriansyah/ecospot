import 'package:ecospot/main.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/providers/admin_overview_provider.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/screens/admin/stats_screen.dart';
import 'package:ecospot/screens/admin/users_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'auth_provider_test.dart' show FakeAuthService;
import 'phase11_provider_test.dart'
    show FakeOverview, FakeShare, FakeGoogle, GoogleBackend;

void main() {
  testWidgets(
    'Google also works from registration without requiring email form fields',
    (tester) async {
      final backend = GoogleBackend();
      addTearDown(backend.events.close);
      await tester.pumpWidget(
        EcoSpotApp(authService: backend, googleAccountService: FakeGoogle()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Belum punya akun? Daftar'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Masuk dengan Google'),
      );
      await tester.pumpAndSettle();
      expect(backend.exchanges, 1);
      expect(find.text('Peta'), findsWidgets);
    },
  );
  testWidgets(
    'statistics renders all counts, completed total and CSV sharing',
    (tester) async {
      final share = FakeShare();
      final state = AdminOverviewProvider(FakeOverview(), 'admin', share);
      addTearDown(state.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: const MaterialApp(home: Scaffold(body: StatsScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Total selesai'), findsOneWidget);
      expect(find.text('Ditolak'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Ekspor CSV'), 300);
      expect(find.text('Elektronik'), findsOneWidget);
      await tester.tap(find.text('Ekspor CSV'));
      await tester.pumpAndSettle();
      expect(share.calls, 1);
    },
  );

  testWidgets(
    'user management disables own role, searches and confirms changing another user',
    (tester) async {
      final service = FakeOverview();
      final state = AdminOverviewProvider(service, 'admin', FakeShare());
      final backend = FakeAuthService(id: 'admin', role: UserRole.admin);
      final auth = AuthProvider(backend);
      await auth.initialize();
      addTearDown(() async {
        state.dispose();
        auth.dispose();
        await backend.events.close();
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: state),
            ChangeNotifierProvider.value(value: auth),
          ],
          child: const MaterialApp(home: Scaffold(body: UsersScreen())),
        ),
      );
      await tester.pumpAndSettle();
      final dropdowns = tester
          .widgetList<DropdownButton<UserRole>>(
            find.byType(DropdownButton<UserRole>),
          )
          .toList();
      expect(dropdowns.first.onChanged, isNull);
      expect(dropdowns.last.onChanged, isNotNull);
      await tester.enterText(find.byType(TextField), 'wARGa');
      await tester.pumpAndSettle();
      expect(find.text('Admin Uji (Anda)'), findsNothing);
      await tester.tap(find.byType(DropdownButton<UserRole>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Petugas').last);
      await tester.pumpAndSettle();
      expect(service.writes, 0);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(state.users.last.role, UserRole.warga);
      await tester.tap(find.byType(DropdownButton<UserRole>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Petugas').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Ubah peran'));
      await tester.pumpAndSettle();
      expect(service.writes, 1);
      expect(find.textContaining('diubah menjadi Petugas'), findsOneWidget);
    },
  );

  testWidgets(
    'Google button signs in and routes using verified admin profile',
    (tester) async {
      final backend = GoogleBackend(role: UserRole.admin);
      addTearDown(backend.events.close);
      await tester.pumpWidget(
        EcoSpotApp(authService: backend, googleAccountService: FakeGoogle()),
      );
      await tester.pumpAndSettle();
      final button = find.widgetWithText(OutlinedButton, 'Masuk dengan Google');
      expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Dashboard admin'), findsOneWidget);
      expect(backend.exchanges, 1);
    },
  );
}
