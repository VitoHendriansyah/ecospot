import 'dart:async';
import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:ecospot/models/admin_summary.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/services/admin_service.dart';
import 'package:ecospot/services/auth_service.dart';
import 'package:ecospot/services/report_export_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'auth_service_test.dart' show config, clientFor, sessionResponse, userId;
import 'report_read_service_test.dart' show detailRow;
import 'report_service_test.dart' show jsonResponse;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<SupabaseService> signed(
    Future<http.Response> Function(http.Request) handler, {
    String role = 'admin',
  }) async {
    final transport = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      if (r.url.path == '/rest/v1/profiles' &&
          r.url.queryParameters['select'] == 'id,peran') {
        return jsonResponse(r, {'id': userId, 'peran': role});
      }
      return handler(r);
    });
    final client = clientFor(transport);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: transport,
      client: client,
    );
    await service.signIn(email: 'test@example.com', password: 'Password123!');
    return service;
  }

  test(
    'summary reads all pages and statuses without map/queue filters or photos',
    () async {
      final calls = <http.Request>[];
      final service = await signed((r) async {
        calls.add(r);
        expect(r.url.queryParameters.containsKey('status'), isFalse);
        expect(
          r.url.queryParameters['select'],
          isNot(contains('report_photos')),
        );
        expect(
          r.url.queryParameters['select'],
          contains('reports_reporter_id_fkey(nama)'),
        );
        if (calls.length == 1) {
          return jsonResponse(r, [
            for (var i = 0; i < 200; i++) detailRow('$i'),
          ]);
        }
        expect(r.url.queryParameters['offset'], '200');
        return jsonResponse(r, [
          {
            ...detailRow('rejected', status: 'ditolak'),
            'jenis_sampah': 'plastik',
          },
          detailRow('done', status: 'selesai'),
        ]);
      });
      final result = await service.loadSummary();
      expect(result.total, 202);
      expect(result.statusCount(ReportStatus.baru), 200);
      expect(result.statusCount(ReportStatus.ditolak), 1);
      expect(result.statusCount(ReportStatus.selesai), 1);
      expect(result.typeCount(WasteType.plastik), 202);
      expect(result.typeCount(WasteType.elektronik), 0);
      expect(calls, hasLength(2));
    },
  );

  test('CSV exact PRD columns, names, UTC date, coordinates and escaping', () {
    final summary = AdminSummary([
      ExportReport.fromJson({
        ...detailRow('csv'),
        'reporter': {'nama': 'Ayu, "Putri"\nKedua'},
        'officer': {'nama': '=HYPERLINK("bad")'},
      }),
    ]);
    final bytes = ReportExportService.encode(summary);
    final text = utf8.decode(bytes);
    expect(bytes.take(3), [239, 187, 191]);
    final rows = csv.decode(text);
    expect(rows.first, ReportExportService.columns);
    expect(rows[1].length, 9);
    expect(rows[1][1], '2026-10-19T10:00:00.000Z');
    expect(
      rows[1][5].toString(),
      summary.reports.single.report.position.latitude.toString(),
    );
    expect(
      rows[1][6].toString(),
      summary.reports.single.report.position.longitude.toString(),
    );
    expect(rows[1][7], 'Ayu, "Putri"\nKedua');
    expect(rows[1][8], startsWith("'="));
    expect(
      csv.decode(utf8.decode(ReportExportService.encode(AdminSummary([])))),
      [ReportExportService.columns],
    );
  });

  test('users reads safe columns across pages, including all roles', () async {
    var calls = 0;
    final service = await signed((r) async {
      calls++;
      expect(r.url.path, '/rest/v1/rpc/scoped_users');
      expect(r.url.queryParameters['select'], isNull);
      expect(r.url.queryParameters.containsKey('peran'), isFalse);
      return jsonResponse(
        r,
        calls == 1
            ? [
                for (var i = 0; i < 200; i++)
                  {'id': '$i', 'nama': 'A$i', 'peran': 'warga'},
              ]
            : [
                {'id': 'officer', 'nama': 'B', 'peran': 'petugas'},
              ],
      );
    });
    expect(await service.loadUsers(), hasLength(201));
    expect(calls, 2);
  });

  test('role and scope change uses one guarded RPC and checks the previous profile', () async {
    http.Request? patch;
    final service = await signed((r) async {
      patch = r;
      return jsonResponse(r, {
        'id': 'other',
        'nama': 'Warga',
        'peran': 'petugas',
        'wilayah_id': 'scope',
      });
    });
    const profile = Profile(
      id: 'other',
      name: 'Warga',
      role: UserRole.warga,
      wilayahId: 'scope',
    );
    final result = await service.changeRole(profile, UserRole.petugas);
    expect(result.role, UserRole.petugas);
    expect(patch!.method, 'POST');
    expect(patch!.url.path, '/rest/v1/rpc/manage_scoped_user');
    expect(jsonDecode(patch!.body), {
      'p_user_id': 'other',
      'p_role': 'petugas',
      'p_wilayah_id': 'scope',
      'p_expected_role': 'warga',
      'p_expected_wilayah_id': 'scope',
    });
  });

  test('self demotion is blocked and a missing scope requires an explicit selection', () async {
    var calls = 0;
    final service = await signed((r) async {
      calls++;
      return jsonResponse(r, []);
    });
    await expectLater(
      service.changeRole(
        const Profile(id: userId, name: 'Admin', role: UserRole.admin),
        UserRole.warga,
      ),
      throwsA(
        isA<AdminFailure>().having(
          (e) => e.message,
          'message',
          contains('sendiri'),
        ),
      ),
    );
    expect(calls, 0);
    await expectLater(
      service.changeRole(
        const Profile(id: 'other', name: 'Other', role: UserRole.warga),
        UserRole.petugas,
      ),
      throwsA(
        isA<AdminFailure>().having(
          (e) => e.message,
          'message',
          contains('cakupan'),
        ),
      ),
    );
  });

  test('non-admin is blocked before stats/users/changeRole requests', () async {
    var calls = 0;
    final service = await signed((r) async {
      calls++;
      return jsonResponse(r, []);
    }, role: 'warga');
    await expectLater(service.loadSummary(), throwsA(isA<AdminFailure>()));
    await expectLater(service.loadUsers(), throwsA(isA<AdminFailure>()));
    await expectLater(
      service.changeRole(
        const Profile(id: 'other', name: 'Other', role: UserRole.warga),
        UserRole.admin,
      ),
      throwsA(isA<AdminFailure>()),
    );
    expect(calls, 0);
  });

  test('later-page failure never returns partial statistics', () async {
    var calls = 0;
    final service = await signed((r) async {
      if (++calls == 1) {
        return jsonResponse(r, [for (var i = 0; i < 200; i++) detailRow('$i')]);
      }
      throw TimeoutException('raw secret');
    });
    await expectLater(
      service.loadSummary(),
      throwsA(
        isA<AdminFailure>().having(
          (e) => e.message,
          'message',
          isNot(contains('raw secret')),
        ),
      ),
    );
  });

  test(
    'database self-demotion error is translated without raw details',
    () async {
      final service = await signed(
        (r) async => http.Response(
          jsonEncode({
            'code': 'P0001',
            'message': 'Admin tidak dapat menurunkan perannya sendiri.',
            'details': 'private',
          }),
          400,
          request: r,
          headers: {'content-type': 'application/json'},
        ),
      );
      await expectLater(
        service.changeRole(
          const Profile(
            id: 'other',
            name: 'Other',
            role: UserRole.warga,
            wilayahId: 'scope',
          ),
          UserRole.admin,
        ),
        throwsA(
          isA<AdminFailure>().having(
            (e) => e.message,
            'message',
            'Admin tidak dapat menurunkan perannya sendiri.',
          ),
        ),
      );
    },
  );

  test(
    'Google exchanges native ID token via Supabase id_token grant',
    () async {
      http.Request? request;
      final transport = MockClient((r) async {
        request = r;
        return jsonResponse(r, sessionResponse());
      });
      final client = clientFor(transport);
      addTearDown(client.dispose);
      final service = SupabaseService(
        config: config,
        httpClient: transport,
        client: client,
      );
      await service.signInWithGoogleToken('test-google-id-token');
      expect(request!.url.queryParameters['grant_type'], 'id_token');
      final body = jsonDecode(request!.body) as Map;
      expect(body['provider'], 'google');
      expect(body['id_token'], 'test-google-id-token');
      expect(service.currentUserId, userId);
      await expectLater(
        service.signInWithGoogleToken(''),
        throwsA(isA<AuthFailure>()),
      );
    },
  );

  test(
    'Google server error is friendly and never reveals token/response',
    () async {
      final transport = MockClient(
        (r) async => http.Response(
          jsonEncode({'msg': 'raw private', 'code': 'provider_disabled'}),
          400,
          headers: {'content-type': 'application/json'},
        ),
      );
      final client = clientFor(transport);
      addTearDown(client.dispose);
      final service = SupabaseService(
        config: config,
        httpClient: transport,
        client: client,
      );
      await expectLater(
        service.signInWithGoogleToken('private-token'),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.message,
            'message',
            isNot(contains('private')),
          ),
        ),
      );
    },
  );
}
