import 'dart:convert';

import 'package:ecospot/services/report_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import 'auth_service_test.dart' show config, clientFor, sessionResponse;
import 'report_service_test.dart' show jsonResponse, row;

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
    );
    await service.signIn(email: 'uji@example.com', password: 'Password123!');
    return service;
  }

  test('map radius RPC includes completed, uses meters and paginates past one page', () async {
    final calls = <http.Request>[];
    final service = await serviceFor((request) async {
      calls.add(request);
      final offset = int.parse(request.url.queryParameters['offset'] ?? '0');
      return jsonResponse(
        request,
        offset == 0
            ? [for (var n = 0; n < 200; n++) row('$n', status: 'selesai')]
            : [row('last'), row('hidden', status: 'ditolak')],
      );
    });
    final result = await service.loadNearbyMapReports(
      const LatLng(.92, 104.45),
      3000,
    );
    expect(result, hasLength(201));
    expect(calls, hasLength(2));
    expect(calls.first.url.path, '/rest/v1/rpc/nearby_reports');
    expect(jsonDecode(calls.first.body), {
      'lat': .92,
      'lng': 104.45,
      'radius_m': 3000,
      'include_completed': true,
    });
    expect(calls.last.url.queryParameters['offset'], '200');
  });
  test(
    'old duplicate RPC remains three arguments and50m without Selesai',
    () async {
      late http.Request captured;
      final service = await serviceFor((request) async {
        captured = request;
        return jsonResponse(request, [
          row('active'),
          row('done', status: 'selesai'),
        ]);
      });
      final result = await service.nearbyReports(const LatLng(.92, 104.45));
      expect(jsonDecode(captured.body), {
        'lat': .92,
        'lng': 104.45,
        'radius_m': 50,
      });
      expect(result.single.id, 'active');
    },
  );
  test('invalid map radius and coordinates never call RPC; missing migration is friendly', () async {
    var calls = 0;
    final service = await serviceFor((request) async {
      calls++;
      return jsonResponse(request, {
        'code': 'PGRST202',
        'message': 'raw secret error',
      }, status: 404);
    });
    await expectLater(
      service.loadNearbyMapReports(const LatLng(.92, 104.45), 50),
      throwsA(isA<ReportFailure>()),
    );
    expect(calls, 0);
    await expectLater(
      service.loadNearbyMapReports(const LatLng(.92, 104.45), 1000),
      throwsA(
        isA<ReportFailure>().having(
          (e) => e.message,
          'message',
          isNot(contains('raw secret')),
        ),
      ),
    );
  });
}
