import 'package:ecospot/main.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/providers/theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_provider_test.dart' show FakeAuthService;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('default and invalid saved choice follow system', () async {
    final defaultTheme = await ThemeProvider.load();
    addTearDown(defaultTheme.dispose);
    expect(defaultTheme.mode, ThemeMode.system);
    SharedPreferences.setMockInitialValues({
      ThemeProvider.preferenceKey: 'invalid',
    });
    final invalidTheme = await ThemeProvider.load();
    addTearDown(invalidTheme.dispose);
    expect(invalidTheme.mode, ThemeMode.system);
  });

  test('saves and reloads all three choices using local preferences', () async {
    final state = await ThemeProvider.load();
    addTearDown(state.dispose);
    for (final mode in [ThemeMode.dark, ThemeMode.light, ThemeMode.system]) {
      await state.setMode(mode);
      expect(state.mode, mode);
      expect(state.error, isNull);
      expect(
        (await SharedPreferences.getInstance()).getString(
          ThemeProvider.preferenceKey,
        ),
        mode.name,
      );
      final restored = await ThemeProvider.load();
      expect(restored.mode, mode);
      restored.dispose();
    }
  });

  test('storage failure is friendly and retains previous selection', () async {
    final state = ThemeProvider();
    addTearDown(state.dispose);
    await state.setMode(ThemeMode.dark);
    expect(state.mode, ThemeMode.system);
    expect(state.isSaving, isFalse);
    expect(state.error, 'Tema belum dapat disimpan. Silakan coba lagi.');
  });

  testWidgets('saved dark mode is used on first frame even with light system', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    SharedPreferences.setMockInitialValues({
      ThemeProvider.preferenceKey: 'dark',
    });
    final theme = await ThemeProvider.load();
    addTearDown(theme.dispose);
    await tester.pumpWidget(EcoSpotApp(themeProvider: theme));
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.dark,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'system choice reacts to OS and explicit light overrides OS dark',
    (tester) async {
      final theme = await ThemeProvider.load();
      addTearDown(theme.dispose);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpWidget(EcoSpotApp(themeProvider: theme));
      await tester.pumpAndSettle();
      Brightness current() =>
          Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
      expect(current(), Brightness.light);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(current(), Brightness.dark);
      await theme.setMode(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(current(), Brightness.light);
    },
  );

  for (final role in UserRole.values) {
    testWidgets(
      'shared Profile changes theme and retains logout layout for ${role.name}',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final theme = await ThemeProvider.load();
        final auth = FakeAuthService(id: role.name, role: role);
        addTearDown(theme.dispose);
        addTearDown(auth.events.close);
        await tester.pumpWidget(
          EcoSpotApp(themeProvider: theme, authService: auth),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Profil'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byType(DropdownButtonFormField<ThemeMode>),
          150,
        );
        expect(find.text('Tampilan'), findsOneWidget);
        final logout = find.widgetWithText(OutlinedButton, 'Keluar');
        final before = tester.getRect(logout);
        await tester.tap(find.byType(DropdownButtonFormField<ThemeMode>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gelap').last);
        await tester.pumpAndSettle();
        expect(theme.mode, ThemeMode.dark);
        expect(tester.getRect(logout), before);
        expect(Theme.of(tester.element(logout)).brightness, Brightness.dark);
        expect(
          (await SharedPreferences.getInstance()).getString(
            ThemeProvider.preferenceKey,
          ),
          'dark',
        );
        await tester.tap(logout);
        await tester.pumpAndSettle();
        expect(find.text('Keluar dari akun?'), findsOneWidget);
        expect(
          Theme.of(tester.element(find.byType(AlertDialog))).brightness,
          Brightness.dark,
        );
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(auth.id, role.name);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
