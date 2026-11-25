import 'dart:convert';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:ecospot/services/wilayah_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service_test.dart' show config, clientFor, sessionResponse;
import 'report_service_test.dart' show row, jsonResponse;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('previously loaded reference data remains available offline without caching reports or tokens', () async {
    var offline = false;
    final transport = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      expect(r.url.path, '/rest/v1/wilayah');
      if (offline) throw http.ClientException('offline');
      return jsonResponse(r, [
        {
          'id': 'a',
          'nama': 'Kelurahan',
          'level': 'kelurahan',
          'parent_id': 'k',
          'kode_kemendagri': '21.72.01.1001',
        },
      ]);
    });
    final client = clientFor(transport);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: transport,
      client: client,
    );
    await service.signIn(email: 'test@example.com', password: 'Password123!');
    expect((await service.loadWilayah()).single.id, 'a');
    offline = true;
    expect((await service.loadWilayah()).single.id, 'a');
  });
  test('RPC sends lat/lng without reverse geocoding; boundary candidates are retained', () async {
    final http = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      expect(r.url.path, '/rest/v1/rpc/find_wilayah');
      expect(jsonDecode(r.body), {'lat': .92, 'lng': 104.45});
      return jsonResponse(r, [
        {'id': 'a'},
        {'id': 'b'},
      ]);
    });
    final client = clientFor(http);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: http,
      client: client,
    );
    await service.signIn(email: 'test@example.com', password: 'Password123!');
    expect(await service.findWilayah(const LatLng(.92, 104.45)), ['a', 'b']);
  });
  test('server scope denial is translated, not exposed as raw SQL', () async {
    final http = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      expect(r.url.path, '/rest/v1/rpc/set_report_wilayah');
      return jsonResponse(r, {
        'code': '42501',
        'message': 'private SQL details',
      }, status: 403);
    });
    final client = clientFor(http);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: http,
      client: client,
    );
    await service.signIn(email: 'test@example.com', password: 'Password123!');
    await expectLater(
      service.setReportWilayah('report', 'wilayah'),
      throwsA(
        isA<WilayahFailure>().having(
          (e) => e.message,
          'message',
          isNot(contains('private')),
        ),
      ),
    );
  });
  test('detail handles old NULL and renders source names rather than matching text', () {
    final old = Report.fromJson(row('old'));
    expect(old.wilayahId, isNull);
    expect(old.kecamatan, isNull);
    final parsed = Report.fromJson({
      ...row('new'),
      'wilayah_id': 'kel',
      'wilayah': {
        'nama': 'Tanjungpinang Timur',
        'parent': {'nama': 'Bukit Bestari'},
      },
    });
    expect(parsed.kelurahan, 'Tanjungpinang Timur');
    expect(parsed.kecamatan, 'Bukit Bestari');
  });
}
