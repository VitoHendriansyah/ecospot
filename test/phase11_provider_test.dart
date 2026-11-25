import 'dart:async';
import 'dart:typed_data';

import 'package:ecospot/models/admin_summary.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/providers/admin_overview_provider.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/services/admin_overview_service.dart';
import 'package:ecospot/services/admin_service.dart';
import 'package:ecospot/services/google_auth_service.dart';
import 'package:ecospot/services/auth_service.dart';
import 'package:ecospot/services/report_export_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_provider_test.dart' show FakeAuthService;
import 'report_read_provider_test.dart' show historyReport;

const adminUser = Profile(id: 'admin', name: 'Admin Uji', role: UserRole.admin);
const otherUser = Profile(id: 'other', name: 'Warga Uji', role: UserRole.warga);

class FakeOverview implements AdminOverviewService {
  int reads = 0;
  int writes = 0;
  bool fail = false;
  Completer<AdminSummary>? pending;
  @override
  Future<AdminSummary> loadSummary() async {
    reads++;
    if (fail) throw const AdminFailure('Data belum dapat dimuat.');
    return pending?.future ??
        AdminSummary([
          ExportReport(historyReport('done', ReportStatus.selesai)),
        ]);
  }

  @override
  Future<List<Profile>> loadUsers() async => [adminUser, otherUser];
  @override
  Future<Profile> changeRole(Profile user, UserRole role) async {
    writes++;
    if (fail) throw const AdminFailure('Peran sudah berubah. Muat ulang.');
    return Profile(id: user.id, name: user.name, role: role);
  }
}

class FakeShare implements CsvShareService {
  int calls = 0;
  Uint8List? bytes;
  bool fail = false;
  @override
  Future<void> share(Uint8List bytes, String filename) async {
    calls++;
    this.bytes = bytes;
    if (fail) throw const AdminFailure('CSV belum dapat dibagikan.');
  }
}

class FakeGoogle implements GoogleAccountService {
  int calls = 0;
  Completer<String?>? pending;
  String? token = 'native-token';
  AuthFailure? failure;
  @override
  Future<String?> idToken() async {
    calls++;
    if (failure != null) throw failure!;
    return pending?.future ?? token;
  }
}

class GoogleBackend extends FakeAuthService implements GoogleTokenAuthService {
  GoogleBackend({super.role});
  int exchanges = 0;
  String? token;
  @override
  Future<void> signInWithGoogleToken(String idToken) async {
    exchanges++;
    token = idToken;
    id = role.name;
    events.add(id);
  }
}

void main() {
  test(
    'user search matches case-insensitive name and ID; self demotion blocked',
    () async {
      final service = FakeOverview();
      final state = AdminOverviewProvider(service, 'admin', FakeShare());
      addTearDown(state.dispose);
      await state.refreshUsers();
      state.search('  wArGa ');
      expect(state.filteredUsers.single.id, 'other');
      state.search('OTHER');
      expect(state.filteredUsers.single.id, 'other');
      await state.changeRole(adminUser, UserRole.warga);
      expect(service.writes, 0);
      expect(state.error, contains('sendiri'));
      await state.changeRole(otherUser, UserRole.petugas);
      expect(state.users.last.role, UserRole.petugas);
      expect(state.message, contains('Petugas'));
    },
  );
  test('failed role update preserves last confirmed role and gives retry instructions', () async {
    final service = FakeOverview()..fail = true;
    final state = AdminOverviewProvider(service, 'admin', FakeShare());
    addTearDown(state.dispose);
    await state.refreshUsers();
    await state.changeRole(otherUser, UserRole.petugas);
    expect(state.users.last.role, UserRole.warga);
    expect(state.error, contains('Muat ulang'));
  });
  test('export loads fresh full data, serializes taps and does not share after disposal', () async {
    final service = FakeOverview()..pending = Completer();
    final share = FakeShare();
    final state = AdminOverviewProvider(service, 'admin', share);
    final first = state.export();
    await state.export();
    expect(service.reads, 1);
    expect(state.isBusy, isTrue);
    state.dispose();
    service.pending!.complete(AdminSummary([]));
    await first;
    expect(share.calls, 0);
  });
  test(
    'failed refresh never shares stale CSV; failed sharing unlocks retry',
    () async {
      final service = FakeOverview();
      final share = FakeShare();
      final state = AdminOverviewProvider(service, 'admin', share);
      addTearDown(state.dispose);
      await state.refreshStats();
      service.fail = true;
      await state.export();
      expect(share.calls, 0);
      expect(state.summary!.total, 1);
      service.fail = false;
      share.fail = true;
      await state.export();
      expect(state.error, contains('CSV'));
      expect(state.isBusy, isFalse);
      share.fail = false;
      await state.export();
      expect(share.calls, 2);
    },
  );
  for (final role in UserRole.values) {
    test(
      'Google login reads actual profile role ${role.name} and uses existing auth state',
      () async {
        final backend = GoogleBackend(role: role);
        final google = FakeGoogle();
        final auth = AuthProvider(backend, google: google);
        addTearDown(auth.dispose);
        addTearDown(backend.events.close);
        await auth.initialize();
        expect(await auth.signInWithGoogle(), isTrue);
        expect(auth.profile!.role, role);
        expect(auth.status, AuthStatus.ready);
        expect(backend.token, 'native-token');
      },
    );
  }
  test(
    'Google cancel and network/config failure do not exchange a token',
    () async {
      final backend = GoogleBackend();
      final google = FakeGoogle()..token = null;
      final auth = AuthProvider(backend, google: google);
      addTearDown(auth.dispose);
      addTearDown(backend.events.close);
      await auth.initialize();
      expect(await auth.signInWithGoogle(), isFalse);
      expect(auth.error, contains('dibatalkan'));
      google.failure = const AuthFailure('Periksa konfigurasi Google.');
      expect(await auth.signInWithGoogle(), isFalse);
      expect(auth.isBusy, isFalse);
      expect(backend.exchanges, 0);
    },
  );
  test(
    'concurrent Google tap exchanges once; disposal ignores late picker result',
    () async {
      final backend = GoogleBackend();
      final google = FakeGoogle()..pending = Completer();
      final auth = AuthProvider(backend, google: google);
      addTearDown(backend.events.close);
      await auth.initialize();
      final first = auth.signInWithGoogle();
      expect(await auth.signInWithGoogle(), isFalse);
      expect(google.calls, 1);
      auth.dispose();
      google.pending!.complete('late-token');
      await first;
      expect(backend.exchanges, 0);
    },
  );
}
