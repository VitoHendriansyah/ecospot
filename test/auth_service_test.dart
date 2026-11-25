import 'dart:async';
import 'dart:convert';

import 'package:ecospot/core/constants/app_config.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/services/auth_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const config = AppConfig(
  url: 'https://example.supabase.co',
  anonKey: 'public-test-key',
);
const userId = '00000000-0000-0000-0000-000000000001';
Map<String, dynamic> sessionResponse() => {
  'access_token': 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIwMDAwMDAwMC0wMDAwLTAwMDAtMDAwMC0wMDAwMDAwMDAwMDEiLCJleHAiOjQxMDI0NDQ4MDB9.test-signature',
  'refresh_token': 'test-refresh-token',
  'token_type': 'bearer',
  'expires_in': 3600,
  'user': {
    'id': userId,
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'uji@example.com',
    'created_at': DateTime.now().toUtc().toIso8601String(),
  },
};

SupabaseClient clientFor(http.Client httpClient) => SupabaseClient(
  config.url,
  config.anonKey,
  httpClient: httpClient,
  authOptions: AuthClientOptions(
    autoRefreshToken: false,
    pkceAsyncStorage: MemoryStorage(),
  ),
);

Matcher authMessage(String message) =>
    isA<AuthFailure>().having((e) => e.message, 'message', message);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'FCM token writes target only current profile; wrong account blocked',
    () async {
      final writes = <http.Request>[];
      final httpClient = MockClient((request) async {
        if (request.url.path == '/auth/v1/token') {
          return http.Response(
            jsonEncode(sessionResponse()),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        writes.add(request);
        return http.Response(
          '',
          204,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = clientFor(httpClient);
      addTearDown(client.dispose);
      await client.auth.signInWithPassword(
        email: 'uji@example.com',
        password: 'Password123!',
      );
      final service = SupabaseService(
        config: config,
        httpClient: httpClient,
        client: client,
      );
      await service.saveNotificationToken(userId, 'new-token');
      expect(writes.single.url.queryParameters['id'], 'eq.$userId');
      expect(jsonDecode(writes.single.body), {'fcm_token': 'new-token'});
      await expectLater(
        service.saveNotificationToken('another-user', 'bad'),
        throwsA(isA<AuthFailure>()),
      );
      expect(writes.length, 1);
    },
  );
  test('real profile HTTP offline errors are classified as transient, missing profile is definitive', () async {
    Object? failure;
    var missing = false;
    final httpClient = MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return http.Response(
          jsonEncode(sessionResponse()),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }
      if (failure != null) throw failure;
      return http.Response(
        jsonEncode(
          missing
              ? []
              : [
                  {'id': userId, 'nama': 'Petugas', 'peran': 'petugas'},
                ],
        ),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    final client = clientFor(httpClient);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: httpClient,
      client: client,
    );
    await service.signIn(email: 'uji@example.com', password: 'Password123!');
    expect((await service.loadProfile()).role, UserRole.petugas);
    for (final problem in [
      http.ClientException('private transport detail'),
      TimeoutException('private timeout'),
    ]) {
      failure = problem;
      await expectLater(
        service.loadProfile(),
        throwsA(
          isA<AuthFailure>()
              .having((e) => e.isTransient, 'transient', isTrue)
              .having(
                (e) => e.message,
                'safe message',
                isNot(contains('private')),
              ),
        ),
      );
      expect(service.currentUserId, userId);
    }
    failure = null;
    missing = true;
    await expectLater(
      service.loadProfile(),
      throwsA(
        isA<AuthFailure>().having((e) => e.isTransient, 'transient', isFalse),
      ),
    );
  });
  for (final role in UserRole.values) {
    test(
      'real SDK login -> protected profile query for ${role.name}',
      () async {
        final httpClient = MockClient((request) async {
          if (request.url.path == '/auth/v1/token') {
            expect(jsonDecode(request.body)['password'], 'Password123!');
            return http.Response(
              jsonEncode(sessionResponse()),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }
          expect(request.url.path, '/rest/v1/profiles');
          expect(
            request.headers['authorization'],
            'Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIwMDAwMDAwMC0wMDAwLTAwMDAtMDAwMC0wMDAwMDAwMDAwMDEiLCJleHAiOjQxMDI0NDQ4MDB9.test-signature',
          );
          expect(
            request.url.queryParameters['select'],
            'id,nama,peran,wilayah_id,wilayah:wilayah!profiles_wilayah_id_fkey(nama,level)',
          );
          expect(request.url.queryParameters['id'], 'eq.$userId');
          return http.Response(
            jsonEncode([
              {'id': userId, 'nama': 'Uji', 'peran': role.name},
            ]),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        });
        final client = clientFor(httpClient);
        addTearDown(client.dispose);
        final service = SupabaseService(
          config: config,
          httpClient: httpClient,
          client: client,
        );
        await service.signIn(
          email: 'uji@example.com',
          password: 'Password123!',
        );
        expect((await service.loadProfile()).role, role);
      },
    );
  }

  test('SDK register sends only nama metadata, never role', () async {
    final httpClient = MockClient((request) async {
      expect(request.url.path, '/auth/v1/signup');
      expect(jsonDecode(request.body)['data'], {'nama': 'Warga'});
      return http.Response(
        jsonEncode(sessionResponse()),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    final client = clientFor(httpClient);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: httpClient,
      client: client,
    );
    await service.register(
      name: 'Warga',
      email: 'uji@example.com',
      password: 'Password123!',
    );
    expect(service.currentUserId, userId);
  });

  for (final item in [
    ('invalid_credentials', 'Email atau kata sandi tidak sesuai'),
    ('user_already_exists', 'Email sudah terdaftar. Silakan masuk.'),
    (
      'over_request_rate_limit',
      'Terlalu banyak percobaan. Tunggu sebentar, lalu coba lagi.',
    ),
  ]) {
    test('SDK error ${item.$1} maps to Indonesian', () async {
      final httpClient = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'code': 400,
            'error_code': item.$1,
            'msg': 'RAW SERVER MESSAGE',
          }),
          400,
          request: request,
          headers: {'content-type': 'application/json'},
        ),
      );
      final client = clientFor(httpClient);
      addTearDown(client.dispose);
      final service = SupabaseService(
        config: config,
        httpClient: httpClient,
        client: client,
      );
      await expectLater(
        service.signIn(email: 'uji@example.com', password: 'wrong'),
        throwsA(authMessage(item.$2)),
      );
    });
  }

  test('missing profile and invalid role are blocked', () async {
    var roleIsInvalid = false;
    final httpClient = MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return http.Response(
          jsonEncode(sessionResponse()),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        roleIsInvalid
            ? jsonEncode([
                {'id': userId, 'nama': 'Uji', 'peran': 'superadmin'},
              ])
            : '[]',
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    final client = clientFor(httpClient);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: httpClient,
      client: client,
    );
    await service.signIn(email: 'uji@example.com', password: 'Password123!');
    await expectLater(
      service.loadProfile(),
      throwsA(
        authMessage(
          'Profil akun belum tersedia. Coba lagi atau hubungi pengelola.',
        ),
      ),
    );
    roleIsInvalid = true;
    await expectLater(
      service.loadProfile(),
      throwsA(
        authMessage('Peran akun belum dikenali. Silakan hubungi pengelola.'),
      ),
    );
  });

  test(
    'browser logout keeps the phone token and signs out only its session',
    () async {
      final calls = <String>[];
      var phoneTokenPresent = true;
      final httpClient = MockClient((request) async {
        if (request.url.path == '/auth/v1/token') {
          return http.Response(
            jsonEncode(sessionResponse()),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        calls.add(request.url.path);
        if (request.url.path == '/rest/v1/profiles' &&
            request.method == 'PATCH') {
          phoneTokenPresent = false;
        }
        return http.Response(
          '',
          204,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = clientFor(httpClient);
      addTearDown(client.dispose);
      final service = SupabaseService(
        config: config,
        httpClient: httpClient,
        client: client,
        clearNotificationTokenOnLogout: false,
      );
      await service.signIn(email: 'uji@example.com', password: 'Password123!');
      await service.signOut();
      expect(phoneTokenPresent, isTrue);
      expect(calls, ['/auth/v1/logout']);
      expect(service.currentUserId, isNull);
    },
  );

  test('logout clears own FCM token before revoking session', () async {
    final calls = <String>[];
    final httpClient = MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return http.Response(
          jsonEncode(sessionResponse()),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }
      calls.add(request.url.path);
      if (request.url.path == '/rest/v1/profiles') {
        expect(request.method, 'PATCH');
        expect(jsonDecode(request.body), {'fcm_token': null});
        expect(request.url.queryParameters['id'], 'eq.$userId');
      }
      return http.Response(
        '',
        204,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    final client = clientFor(httpClient);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: httpClient,
      client: client,
    );
    await service.signIn(email: 'uji@example.com', password: 'Password123!');
    await service.signOut();
    expect(calls, ['/rest/v1/profiles', '/auth/v1/logout']);
    expect(service.currentUserId, isNull);
  });

  test(
    'SDK session JSON can restore a session across client recreation',
    () async {
      final httpClient = MockClient(
        (request) async => http.Response(
          jsonEncode(sessionResponse()),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        ),
      );
      final first = clientFor(httpClient);
      await first.auth.signInWithPassword(
        email: 'uji@example.com',
        password: 'Password123!',
      );
      final saved = jsonEncode(first.auth.currentSession!.toJson());
      final second = clientFor(httpClient);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      await second.auth.recoverSession(saved);
      expect(second.auth.currentSession!.user.id, userId);
    },
  );

  test(
    'Flutter SDK persists, restores and removes a session through LocalStorage',
    () async {
      final storage = MemoryStorage();
      MockClient newHttpClient() => MockClient(
        (request) async => http.Response(
          request.url.path == '/auth/v1/logout'
              ? ''
              : jsonEncode(sessionResponse()),
          request.url.path == '/auth/v1/logout' ? 204 : 200,
          request: request,
          headers: {'content-type': 'application/json'},
        ),
      );
      final options = FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: storage,
        pkceAsyncStorage: storage,
      );
      await Supabase.initialize(
        url: config.url,
        publishableKey: config.anonKey,
        httpClient: newHttpClient(),
        authOptions: options,
        debug: false,
      );
      await Supabase.instance.client.auth.signInWithPassword(
        email: 'uji@example.com',
        password: 'Password123!',
      );
      await Future<void>.delayed(Duration.zero);
      expect(storage.savedSession, isNotNull);
      await Supabase.instance.dispose();
      await Supabase.initialize(
        url: config.url,
        publishableKey: config.anonKey,
        httpClient: newHttpClient(),
        authOptions: options,
        debug: false,
      );
      addTearDown(() => Supabase.instance.dispose());
      expect(Supabase.instance.client.auth.currentSession!.user.id, userId);
      await Future<void>.delayed(Duration.zero);
      await Supabase.instance.client.auth.signOut();
      await Future<void>.delayed(Duration.zero);
      expect(storage.savedSession, isNull);
    },
  );
  test('network failure maps to a friendly message', () async {
    final httpClient = MockClient(
      (_) async => throw TimeoutException('raw detail'),
    );
    final client = clientFor(httpClient);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: httpClient,
      client: client,
    );
    await expectLater(
      service.signIn(email: 'uji@example.com', password: 'Password123!'),
      throwsA(
        isA<AuthFailure>().having(
          (e) => e.message,
          'message',
          isNot(contains('raw detail')),
        ),
      ),
    );
  });
}

class MemoryStorage extends LocalStorage implements GotrueAsyncStorage {
  String? savedSession;
  final items = <String, String>{};
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => savedSession != null;
  @override
  Future<String?> accessToken() async => savedSession;
  @override
  Future<void> persistSession(String value) async {
    savedSession = value;
  }

  @override
  Future<void> removePersistedSession() async {
    savedSession = null;
  }

  @override
  Future<String?> getItem({required String key}) async => items[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    items[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    items.remove(key);
  }
}
