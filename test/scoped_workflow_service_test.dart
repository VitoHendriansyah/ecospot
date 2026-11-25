import 'dart:convert';

import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/services/admin_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as transport_http;

import 'auth_service_test.dart' show config, clientFor, sessionResponse;
import 'report_read_service_test.dart' show detailRow;
import 'report_service_test.dart' show jsonResponse;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('forwarding sends immutable request ID and previous version, never caller actor or status', () async {
    final calls = <String>[];
    final http = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      calls.add(r.url.path);
      expect(r.url.path, '/rest/v1/rpc/route_report');
      expect(r.method, 'POST');
      expect(jsonDecode(r.body), {
        'p_report_id': 'report',
        'p_action': 'teruskan',
        'p_target': null,
        'p_reason': 'Bukan kelurahan saya',
        'p_request_id': 'request',
        'p_expected_version': 2,
      });
      return transport_http.Response(
        'null',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    final client = clientFor(http);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: http,
      client: client,
    );
    await service.signIn(email: 'test@example.com', password: 'Password123!');
    final report = Report.fromJson({
      ...detailRow('report'),
      'routing_version': 2,
    });
    await service.routeReport(
      report,
      action: 'teruskan',
      reason: 'Bukan kelurahan saya',
      requestId: 'request',
    );
    expect(calls, hasLength(1));
  });
  test('rejection accepts a void response without trying to read the now-hidden report', () async {
    final calls = <String>[];
    final http = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      calls.add(r.url.path);
      expect(r.url.path, '/rest/v1/rpc/review_report');
      expect(jsonDecode(r.body)['p_reject'], true);
      return transport_http.Response(
        'null',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    final client = clientFor(http);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: http,
      client: client,
    );
    await service.signIn(email: 'test@example.com', password: 'Password123!');
    await service.reviewReport(
      Report.fromJson(detailRow('report')),
      reject: true,
      reason: 'Tidak sesuai',
    );
    expect(calls, hasLength(1));
  });
  test(
    'unknown database exception details remain hidden from scoped actions',
    () async {
      final http = MockClient((r) async {
        if (r.url.path == '/auth/v1/token') {
          return jsonResponse(r, sessionResponse());
        }
        return jsonResponse(r, {
          'code': 'P0001',
          'message': 'raw-secret-internal',
          'details': 'private',
        }, status: 400);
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
        service.manageScopedUser(
          const Profile(id: 'other', name: 'User', role: UserRole.warga),
          UserRole.verifikator,
          'kel',
        ),
        throwsA(
          isA<AdminFailure>().having(
            (e) => e.message,
            'message',
            isNot(contains('raw-secret')),
          ),
        ),
      );
    },
  );
  test('detail reads persisted routing reason and parent level rather than inventing a new status', () async {
    final http = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      if (r.url.path == '/rest/v1/reports') {
        return jsonResponse(r, {
          ...detailRow('report'),
          'routing_version': 1,
          'wilayah_id': 'district',
          'wilayah': {
            'level': 'kecamatan',
            'nama': 'Tanjungpinang Barat',
            'parent': {'nama': 'Tanjungpinang'},
          },
        });
      }
      if (r.url.path == '/rest/v1/report_routing_logs') {
        return jsonResponse(r, [
          {
            'id': 'route',
            'aksi': 'teruskan',
            'from_nama': 'Kelurahan A',
            'to_nama': 'Tanjungpinang Barat',
            'alasan': 'Salah wilayah',
            'created_at': '2026-11-24T01:00:00Z',
            'actor': {'nama': 'Pemeriksa'},
          },
        ]);
      }
      return jsonResponse(r, []);
    });
    final client = clientFor(http);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: http,
      client: client,
    );
    await service.signIn(email: 'test@example.com', password: 'Password123!');
    final result = await service.loadReportDetail('report');
    expect(result.report.status, ReportStatus.baru);
    expect(result.report.kelurahan, isNull);
    expect(result.report.kecamatan, 'Tanjungpinang Barat');
    expect(result.routingLogs.single.reason, 'Salah wilayah');
  });
}
