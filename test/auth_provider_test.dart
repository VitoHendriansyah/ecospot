import 'dart:async';

import 'package:ecospot/main.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuthService implements AuthService {
  FakeAuthService({this.role = UserRole.warga, this.id});
  UserRole role;
  String? id;
  bool failProfile = false;
  AuthFailure? profileFailure;
  bool failLogout = false;
  String? signInError;
  Completer<Profile>? profileRequest;
  int signInCalls = 0;
  final events = StreamController<String?>.broadcast(sync: true);

  @override
  String? get currentUserId => id;
  @override
  Stream<String?> get userChanges => events.stream;
  @override
  Future<void> signIn({required String email, required String password}) async {
    signInCalls++;
    if (signInError != null) throw AuthFailure(signInError!);
    id = role.name;
    events.add(id);
  }

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) => signIn(email: email, password: password);
  @override
  Future<Profile> loadProfile() async {
    if (profileRequest != null) return profileRequest!.future;
    if (profileFailure != null) throw profileFailure!;
    if (failProfile) throw const AuthFailure('Profil belum tersedia.');
    return Profile(id: id!, name: 'Pengguna uji', role: role);
  }

  @override
  Future<void> signOut() async {
    if (failLogout) {
      throw const AuthFailure('Keluar belum berhasil. Coba lagi.');
    }
    id = null;
    events.add(null);
  }
}

void main() {
  test('offline background profile reload retains verified profile for the same session', () async {
    final service = FakeAuthService(id: 'officer', role: UserRole.petugas);
    final auth = AuthProvider(service);
    addTearDown(auth.dispose);
    addTearDown(service.events.close);
    await auth.initialize();
    final original = auth.profile;
    service.profileFailure = const AuthFailure(
      'Internet tidak tersedia.',
      isTransient: true,
    );
    await auth.reloadProfile(keepCurrentProfile: true);
    expect(auth.status, AuthStatus.ready);
    expect(auth.profile, same(original));
    expect(auth.error, 'Internet tidak tersedia.');
    service.profileFailure = null;
    service.role = UserRole.warga;
    await auth.reloadProfile(keepCurrentProfile: true);
    expect(auth.profile!.role, UserRole.warga);
  });
  test('transient auth-stream error keeps same-session profile but real signout clears it', () async {
    final service = FakeAuthService(id: 'officer', role: UserRole.petugas);
    final auth = AuthProvider(service);
    addTearDown(auth.dispose);
    addTearDown(service.events.close);
    await auth.initialize();
    service.events.addError(
      const AuthFailure('Gangguan jaringan.', isTransient: true),
    );
    expect(auth.status, AuthStatus.ready);
    expect(auth.profile!.id, 'officer');
    service.id = null;
    service.events.add(null);
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.profile, isNull);
  });
  test('transient failure never grants a profile on startup or to a different session', () async {
    final service = FakeAuthService(id: 'officer', role: UserRole.petugas)
      ..profileFailure = const AuthFailure('Offline.', isTransient: true);
    final auth = AuthProvider(service);
    addTearDown(auth.dispose);
    addTearDown(service.events.close);
    await auth.initialize();
    expect(auth.status, AuthStatus.profileError);
    expect(auth.profile, isNull);
    service.profileFailure = null;
    await auth.reloadProfile();
    service.id = 'another-officer';
    service.profileFailure = const AuthFailure('Offline.', isTransient: true);
    await auth.reloadProfile(keepCurrentProfile: true);
    expect(auth.status, AuthStatus.profileError);
    expect(auth.profile, isNull);
  });
  test('definitive profile failure still clears cached role during background reload', () async {
    final service = FakeAuthService(id: 'officer', role: UserRole.petugas);
    final auth = AuthProvider(service);
    addTearDown(auth.dispose);
    addTearDown(service.events.close);
    await auth.initialize();
    service.profileFailure = const AuthFailure('Profil tidak ditemukan.');
    await auth.reloadProfile(keepCurrentProfile: true);
    expect(auth.status, AuthStatus.profileError);
    expect(auth.profile, isNull);
  });
  test('resume preserves the map while profile refresh is pending and still applies role changes', () async {
    final service = FakeAuthService(id: 'admin', role: UserRole.admin);
    final auth = AuthProvider(service);
    addTearDown(auth.dispose);
    addTearDown(service.events.close);
    await auth.initialize();
    service.profileRequest = Completer<Profile>();
    final pending = auth.reloadProfile(keepCurrentProfile: true);
    expect(auth.status, AuthStatus.ready);
    expect(auth.profile!.role, UserRole.admin);
    service.profileRequest!.complete(
      const Profile(id: 'admin', name: 'Uji', role: UserRole.petugas),
    );
    await pending;
    expect(auth.profile!.role, UserRole.petugas);
  });
  for (final role in UserRole.values) {
    testWidgets(
      'login ${role.name} routes to correct home, map accessible and logout clears pages',
      (tester) async {
        final service = FakeAuthService(role: role);
        addTearDown(service.events.close);
        await tester.pumpWidget(EcoSpotApp(authService: service));
        await tester.pumpAndSettle();
        expect(
          tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
          isNull,
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'uji@example.com',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Kata sandi'),
          'Password123!',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
        await tester.pumpAndSettle();
        final target = switch (role) {
          UserRole.warga => 'Peta',
          UserRole.petugas => 'Tugas',
          UserRole.admin => 'Dashboard admin',
          UserRole.verifikator => 'Verifikasi',
        };
        expect(find.text(target), findsWidgets);
        if (role == UserRole.warga) {
          expect(find.text('Dashboard admin'), findsNothing);
          expect(find.text('Daftar tugas'), findsNothing);
        }
        await tester.tap(find.byIcon(Icons.map_outlined).last);
        await tester.pumpAndSettle();
        expect(find.text('Peta'), findsWidgets);
        await tester.tap(find.byIcon(Icons.person_outline).last);
        await tester.pumpAndSettle();
        expect(find.text('Pengguna uji'), findsOneWidget);
        expect(find.text(role.label), findsOneWidget);
        await tester.tap(find.widgetWithText(OutlinedButton, 'Keluar'));
        await tester.pumpAndSettle();
        expect(find.text('Keluar dari akun?'), findsOneWidget);
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(service.currentUserId, isNotNull);
        expect(find.text('Pengguna uji'), findsOneWidget);
        await tester.tap(find.widgetWithText(OutlinedButton, 'Keluar'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
        await tester.pumpAndSettle();
        expect(find.text('Masuk ke EcoSpot'), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(service.currentUserId, isNull);
      },
    );
  }

  testWidgets('invalid registration is blocked before calling service', (
    tester,
  ) async {
    final service = FakeAuthService();
    addTearDown(service.events.close);
    await tester.pumpWidget(EcoSpotApp(authService: service));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Belum punya akun? Daftar'));
    await tester.tap(find.text('Belum punya akun? Daftar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Nama'), 'Nama');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'bukan-email',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kata sandi'),
      '123',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Daftar'));
    await tester.tap(find.widgetWithText(FilledButton, 'Daftar'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan alamat email yang valid.'), findsOneWidget);
    expect(find.text('Kata sandi minimal 8 karakter.'), findsOneWidget);
    expect(service.signInCalls, 0);
  });

  testWidgets('successful registration opens Warga home', (tester) async {
    final service = FakeAuthService();
    addTearDown(service.events.close);
    await tester.pumpWidget(EcoSpotApp(authService: service));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Belum punya akun? Daftar'));
    await tester.tap(find.text('Belum punya akun? Daftar'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama'),
      'Warga uji',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'warga@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kata sandi'),
      'Password123!',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Daftar'));
    await tester.tap(find.widgetWithText(FilledButton, 'Daftar'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Peta'), findsWidgets);
  });

  test('restored session reads role again on app initialization', () async {
    final service = FakeAuthService(id: 'persisted', role: UserRole.admin);
    final auth = AuthProvider(service);
    addTearDown(auth.dispose);
    addTearDown(service.events.close);
    await auth.initialize();
    expect(auth.status, AuthStatus.ready);
    expect(auth.profile!.role, UserRole.admin);
  });

  test(
    'profile failure never grants default Warga access and can retry',
    () async {
      final service = FakeAuthService(id: 'admin', role: UserRole.admin)
        ..failProfile = true;
      final auth = AuthProvider(service);
      addTearDown(auth.dispose);
      addTearDown(service.events.close);
      await auth.initialize();
      expect(auth.status, AuthStatus.profileError);
      expect(auth.profile, isNull);
      service.failProfile = false;
      await auth.reloadProfile();
      expect(auth.profile!.role, UserRole.admin);
    },
  );

  test(
    'late profile response after signout cannot restore protected pages',
    () async {
      final request = Completer<Profile>();
      final service = FakeAuthService(id: 'admin')..profileRequest = request;
      final auth = AuthProvider(service);
      addTearDown(auth.dispose);
      addTearDown(service.events.close);
      final loading = auth.initialize();
      await auth.signOut();
      request.complete(
        const Profile(id: 'admin', name: 'Admin', role: UserRole.admin),
      );
      await loading;
      expect(auth.status, AuthStatus.signedOut);
      expect(auth.profile, isNull);
    },
  );

  test('logout failure keeps existing account and permits retry', () async {
    final service = FakeAuthService(id: 'warga')..failLogout = true;
    final auth = AuthProvider(service);
    addTearDown(auth.dispose);
    addTearDown(service.events.close);
    await auth.initialize();
    await auth.signOut();
    expect(auth.status, AuthStatus.ready);
    expect(auth.error, contains('Keluar belum berhasil'));
    expect(auth.isBusy, isFalse);
    service.failLogout = false;
    await auth.signOut();
    expect(auth.status, AuthStatus.signedOut);
  });

  test(
    'auth-stream errors are handled without raw errors or fallback role',
    () async {
      final service = FakeAuthService(id: 'admin', role: UserRole.admin);
      final auth = AuthProvider(service);
      addTearDown(auth.dispose);
      addTearDown(service.events.close);
      await auth.initialize();
      service.events.addError(
        StateError('raw network detail'),
        StackTrace.current,
      );
      expect(auth.status, AuthStatus.profileError);
      expect(auth.profile, isNull);
      expect(auth.error, isNot(contains('raw network detail')));
    },
  );

  test('duplicate login presses invoke auth once and wrong credentials stay signed out', () async {
    final service = FakeAuthService()
      ..signInError = 'Email atau kata sandi tidak sesuai';
    final auth = AuthProvider(service);
    addTearDown(auth.dispose);
    addTearDown(service.events.close);
    await auth.initialize();
    final first = auth.signIn('uji@example.com', 'incorrect');
    await auth.signIn('uji@example.com', 'incorrect');
    await first;
    expect(service.signInCalls, 1);
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.error, 'Email atau kata sandi tidak sesuai');
    expect(auth.isBusy, isFalse);
  });
}
