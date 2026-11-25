import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/notification_provider.dart';
import 'package:ecospot/providers/theme_provider.dart';
import 'package:ecospot/screens/profile/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_provider_test.dart' show FakeAuthService;
import 'notification_provider_test.dart' show FakePush, FakeTokens;

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'profile dropdowns and logout fit small screen in $brightness',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final service = FakeAuthService(id: 'warga');
        final auth = AuthProvider(service);
        await auth.initialize();
        final push = FakePush();
        final tokens = FakeTokens();
        final notifications = NotificationProvider(push, tokens, auth);
        SharedPreferences.setMockInitialValues({});
        final theme = await ThemeProvider.load();
        addTearDown(theme.dispose);
        addTearDown(() async {
          notifications.dispose();
          auth.dispose();
          await push.dispose();
          await service.events.close();
        });
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: auth),
              ChangeNotifierProvider.value(value: notifications),
              ChangeNotifierProvider.value(value: theme),
            ],
            child: MaterialApp(
              theme: ThemeData(
                useMaterial3: true,
                colorScheme: ColorScheme.fromSeed(
                  seedColor: Colors.green,
                  brightness: brightness,
                ),
              ),
              home: Scaffold(
                appBar: AppBar(title: const Text('Profil')),
                body: const ProfileScreen(),
                bottomNavigationBar: NavigationBar(
                  destinations: const [
                    NavigationDestination(icon: Icon(Icons.map), label: 'Peta'),
                    NavigationDestination(
                      icon: Icon(Icons.person),
                      label: 'Profil',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final privacy = find.textContaining('Nama dan peran digunakan');
        final notificationText = find.text(notifications.message);
        expect(privacy, findsNothing);
        expect(notificationText, findsNothing);
        await tester.scrollUntilVisible(find.text('Tampilan'), 100);
        expect(find.text('Tampilan'), findsOneWidget);
        final logout = find.widgetWithText(OutlinedButton, 'Keluar');
        final logoutRect = tester.getRect(logout);
        expect(
          logoutRect.bottom,
          lessThan(tester.getRect(find.byType(NavigationBar)).top),
        );
        expect(logoutRect.width, 272);
        await tester.scrollUntilVisible(find.text('Kebijakan data'), 100);
        expect(
          tester
              .widget<ExpansionTile>(
                find.widgetWithText(ExpansionTile, 'Kebijakan data'),
              )
              .initiallyExpanded,
          isFalse,
        );
        await tester.tap(find.text('Kebijakan data'));
        await tester.pumpAndSettle();
        expect(privacy, findsOneWidget);
        expect(tester.getRect(logout), logoutRect);
        await tester.scrollUntilVisible(find.text('Notifikasi'), 100);
        expect(
          tester
              .widget<ExpansionTile>(
                find.widgetWithText(ExpansionTile, 'Notifikasi'),
              )
              .initiallyExpanded,
          isFalse,
        );
        await tester.tap(find.text('Notifikasi'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(notificationText, 100);
        expect(notificationText, findsOneWidget);
        expect(tester.getRect(logout), logoutRect);
        await tester.tap(logout);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(service.id, 'warga');
        expect(tokens.writes, isNot(contains('warga:')));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
