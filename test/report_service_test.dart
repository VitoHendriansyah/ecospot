import 'dart:convert';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/services/report_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'auth_service_test.dart' show config, clientFor, sessionResponse;
import 'map_provider_test.dart' show pointHex;

Map<String, dynamic> row(String id, {String status = 'baru'}) => {
  'id': id,
  'lokasi': pointHex(),
  'jenis_sampah': 'plastik',
  'volume': 'kecil',
  'status': status,
  'support_count': 2,
  'alamat': 'Alamat uji',
  'deskripsi': 'Deskripsi uji',
};
http.Response jsonResponse(
  http.Request request,
  Object body, {
  int status = 200,
}) => http.Response(
  jsonEncode(body),
  status,
  request: request,
  headers: {'content-type': 'application/json'},
);

void main() {
  test('authenticated query excludes Ditolak and converts geography without schema changes', () async {
    final httpClient = MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return jsonResponse(request, sessionResponse());
      }
      expect(request.url.path, '/rest/v1/reports');
      expect(request.url.queryParameters['status'], 'neq.ditolak');
      expect(request.headers['authorization'], startsWith('Bearer '));
      return jsonResponse(request, [
        row('visible'),
        row('hidden', status: 'ditolak'),
      ]);
    });
    final client = clientFor(httpClient);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: httpClient,
      client: client,
    );
    await service.signIn(email: 'uji@example.com', password: 'Password123!');
    final reports = await service.loadMapReports();
    expect(reports.length, 1);
    expect(reports.single.status, ReportStatus.baru);
    expect(reports.single.position.longitude, closeTo(104.4553, .000001));
  });

  test('pagination does not silently drop reports above one page', () async {
    var pages = 0;
    final httpClient = MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return jsonResponse(request, sessionResponse());
      }
      pages++;
      final offset = int.parse(request.url.queryParameters['offset'] ?? '0');
      expect(request.url.queryParameters['limit'], '200');
      return jsonResponse(
        request,
        offset == 0 ? List.generate(200, (i) => row('$i')) : [row('200')],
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
    expect((await service.loadMapReports()).length, 201);
    expect(pages, 2);
  });

  test('photo is lazy and fetched without auth headers on its URL', () async {
    final httpClient = MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return jsonResponse(request, sessionResponse());
      }
      if (request.url.path == '/rest/v1/report_photos') {
        expect(request.url.queryParameters['report_id'], 'eq.report-id');
        expect(request.url.queryParameters['tipe'], 'eq.sebelum');
        expect(request.url.queryParameters['limit'], '1');
        return jsonResponse(request, [
          {'url': 'https://photos.example.test/report.png'},
        ]);
      }
      expect(request.url.host, 'photos.example.test');
      expect(request.headers.containsKey('authorization'), isFalse);
      expect(request.headers.containsKey('apikey'), isFalse);
      return http.Response.bytes([1, 2, 3], 200, request: request);
    });
    final client = clientFor(httpClient);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: httpClient,
      client: client,
    );
    await service.signIn(email: 'uji@example.com', password: 'Password123!');
    expect(await service.loadPreviewPhoto('report-id'), [1, 2, 3]);
  });

  test('missing photo is not a fatal report error', () async {
    final httpClient = MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return jsonResponse(request, sessionResponse());
      }
      return jsonResponse(request, []);
    });
    final client = clientFor(httpClient);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: httpClient,
      client: client,
    );
    await service.signIn(email: 'uji@example.com', password: 'Password123!');
    expect(await service.loadPreviewPhoto('report-id'), isNull);
  });

  test(
    'API errors hide raw server output and leave retry to provider',
    () async {
      final httpClient = MockClient((request) async {
        if (request.url.path == '/auth/v1/token') {
          return jsonResponse(request, sessionResponse());
        }
        return jsonResponse(request, {
          'message': 'PRIVATE RAW MESSAGE',
          'code': '42501',
        }, status: 403);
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
        service.loadMapReports(),
        throwsA(
          isA<ReportFailure>().having(
            (e) => e.message,
            'message',
            isNot(contains('PRIVATE RAW MESSAGE')),
          ),
        ),
      );
    },
  );
}
