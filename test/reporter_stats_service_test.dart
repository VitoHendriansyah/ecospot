import 'dart:async';

import 'package:ecospot/services/reporter_stats_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'auth_service_test.dart' show config, clientFor, sessionResponse, userId;
import 'report_service_test.dart' show jsonResponse;
import 'reporter_stats_test.dart' show statsRow;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SupabaseService> serviceFor(
    Future<http.Response> Function(http.Request) handler,
  ) async {
    final httpClient = MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return jsonResponse(request, sessionResponse());
      }
      return handler(request);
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
    return service;
  }

  test(
    'reads only server RPC without caller-controlled reporter or points',
    () async {
      late http.Request captured;
      final service = await serviceFor((request) async {
        captured = request;
        return jsonResponse(request, [statsRow(owner: userId)]);
      });
      final result = await service.loadReporterStats();
      expect(captured.url.path, '/rest/v1/rpc/reporter_stats');
      expect(captured.method, 'POST');
      expect(captured.body, '{}');
      expect(result.reporterId, userId);
      expect(result.totalPoints, 42);
    },
  );

  test('missing migration, malformed result and network errors never leak raw details', () async {
    for (final response in [
      'missing',
      'malformed',
      'wrong-user',
      'offline',
      'timeout',
    ]) {
      final service = await serviceFor((request) async {
        if (response == 'offline') {
          throw http.ClientException('raw private detail');
        }
        if (response == 'timeout') throw TimeoutException('raw private detail');
        if (response == 'missing') {
          return jsonResponse(request, {
            'code': 'PGRST202',
            'message': 'raw private detail',
          }, status: 404);
        }
        if (response == 'malformed') return jsonResponse(request, []);
        return jsonResponse(request, [statsRow(owner: 'other')]);
      });
      await expectLater(
        service.loadReporterStats(),
        throwsA(
          isA<ReporterStatsFailure>().having(
            (failure) => failure.message,
            'friendly message',
            isNot(contains('raw private detail')),
          ),
        ),
      );
    }
  });

  test('response after logout is discarded', () async {
    final pending = Completer<http.Response>();
    late http.Request rpc;
    final service = await serviceFor((request) async {
      if (request.url.path == '/auth/v1/logout') {
        return jsonResponse(request, {});
      }
      rpc = request;
      return pending.future;
    });
    final loading = service.loadReporterStats();
    await Future<void>.delayed(Duration.zero);
    // Auth event happens while the aggregate request is still in flight.
    await service.signOut();
    pending.complete(jsonResponse(rpc, [statsRow(owner: userId)]));
    await expectLater(
      loading,
      throwsA(
        isA<ReporterStatsFailure>().having(
          (failure) => failure.message,
          'message',
          contains('Sesi berubah'),
        ),
      ),
    );
  });
}
