import 'dart:async';
import 'dart:convert';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/services/admin_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'auth_service_test.dart' show config, clientFor, sessionResponse, userId;
import 'report_read_service_test.dart' show detailRow;
import 'report_service_test.dart' show jsonResponse;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<SupabaseService> signedService(
    Future<http.Response> Function(http.Request) handler,
  ) async {
    final httpClient = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      if (r.url.path == '/rest/v1/profiles' &&
          r.url.queryParameters['id'] == 'eq.$userId') {
        return jsonResponse(r, {'id': userId, 'peran': 'admin'});
      }
      return handler(r);
    });
    final client = clientFor(httpClient);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: httpClient,
      client: client,
    );
    await service.signIn(email: 'admin@example.com', password: 'Password123!');
    return service;
  }

  test('admin list includes Baru/Diverifikasi/Ditolak and queries safe photo/officer metadata', () async {
    http.Request? captured;
    final service = await signedService((r) async {
      captured = r;
      return jsonResponse(r, [
        {
          ...detailRow('new'),
          'photos': [
            {
              'id': 'photo',
              'url': 'https://photos.example.test/a.jpg',
              'tipe': 'sebelum',
            },
          ],
          'officer': null,
        },
      ]);
    });
    final queue = await service.loadAdminReports();
    expect(
      captured!.url.queryParameters['status'],
      'in.("baru","diverifikasi","ditolak")',
    );
    expect(
      captured!.url.queryParameters['order'],
      'created_at.asc.nullslast,id.asc.nullslast',
    );
    expect(
      captured!.url.queryParameters['select'],
      contains('reports_assigned_to_fkey(nama)'),
    );
    expect(queue.single.photo!.id, 'photo');
  });

  test('admin read retains rejected reason and excludes unrelated task statuses', () async {
    final service = await signedService((r) async => jsonResponse(r, [
      {...detailRow('rejected', status: 'ditolak'), 'alasan_penolakan': 'Bukan titik sampah'},
      detailRow('processing', status: 'diproses'),
      detailRow('completed', status: 'selesai'),
    ]));
    final reports = await service.loadAdminReports();
    expect(reports.single.report.id, 'rejected');
    expect(reports.single.report.rejectionReason, 'Bukan titik sampah');
  });

  test('verification updates only status with stale-state filter; trigger owns timestamps and logs', () async {
    final requests = <http.Request>[];
    final service = await signedService((r) async {
      requests.add(r);
      return jsonResponse(r, [detailRow('new', status: 'diverifikasi')]);
    });
    final result = await service.verifyReport('new');
    expect(result.status, ReportStatus.diverifikasi);
    expect(requests, hasLength(1));
    expect(requests.single.method, 'PATCH');
    expect(requests.single.url.path, '/rest/v1/reports');
    expect(requests.single.url.queryParameters['status'], 'eq.baru');
    expect(jsonDecode(requests.single.body), {'status': 'diverifikasi'});
  });

  test(
    'rejection requires reason and sends trimmed text with no manual log write',
    () async {
      var calls = 0;
      Map? body;
      final service = await signedService((r) async {
        calls++;
        body = jsonDecode(r.body) as Map;
        return jsonResponse(r, [detailRow('new', status: 'ditolak')]);
      });
      await expectLater(
        service.rejectReport('new', '  '),
        throwsA(isA<AdminFailure>()),
      );
      expect(calls, 0);
      await service.rejectReport('new', '  Bukan titik sampah  ');
      expect(calls, 1);
      expect(body, {
        'status': 'ditolak',
        'alasan_penolakan': 'Bukan titik sampah',
      });
    },
  );

  test('assignment updates only assigned_to and compares both status and prior assignment', () async {
    final requests = <http.Request>[];
    final service = await signedService((r) async {
      requests.add(r);
      return jsonResponse(r, [
        {
          ...detailRow('verified', status: 'diverifikasi'),
          'assigned_to': 'officer',
        },
      ]);
    });
    final initial = Report.fromJson(
      detailRow('verified', status: 'diverifikasi'),
    );
    final result = await service.assignOfficer(initial, 'officer');
    expect(result.status, ReportStatus.diverifikasi);
    expect(jsonDecode(requests.single.body), {'assigned_to': 'officer'});
    expect(requests.single.url.queryParameters['status'], 'eq.diverifikasi');
    expect(requests.single.url.queryParameters['assigned_to'], 'is.null');
    requests.clear();
    await service.assignOfficer(result, 'other-officer');
    expect(requests.single.url.queryParameters['assigned_to'], 'eq.officer');
  });

  test(
    'officer list selects only public fields and server-side Petugas role',
    () async {
      http.Request? captured;
      final service = await signedService((r) async {
        captured = r;
        return jsonResponse(r, [
          {'id': 'officer', 'nama': 'Petugas Akmal', 'peran': 'petugas'},
        ]);
      });
      expect((await service.loadOfficers()).single.name, 'Petugas Akmal');
      expect(captured!.url.queryParameters['peran'], 'eq.petugas');
      expect(captured!.url.queryParameters['select'], 'id,nama,peran,wilayah_id,wilayah:wilayah!profiles_wilayah_id_fkey(nama,level)');
    },
  );

  test(
    'zero rows from stale update returns clear message instead of success',
    () async {
      final service = await signedService((r) async => jsonResponse(r, []));
      await expectLater(
        service.verifyReport('stale'),
        throwsA(
          isA<AdminFailure>().having(
            (e) => e.message,
            'message',
            contains('sudah berubah'),
          ),
        ),
      );
    },
  );

  test('known trigger refusal is translated, arbitrary database details stay hidden', () async {
    var message = 'Perubahan status laporan tidak diizinkan.';
    final service = await signedService(
      (r) async => jsonResponse(r, {
        'message': message,
        'code': 'P0001',
        'details': 'internal schema details',
      }, status: 400),
    );
    await expectLater(
      service.verifyReport('new'),
      throwsA(
        isA<AdminFailure>().having(
          (e) => e.message,
          'message',
          contains('ditolak oleh database'),
        ),
      ),
    );
    message = 'private SQL and server diagnostics';
    await expectLater(
      service.verifyReport('new'),
      throwsA(
        isA<AdminFailure>().having(
          (e) => e.message,
          'message',
          isNot(contains('private SQL')),
        ),
      ),
    );
  });

  test('timeout warns that server outcome may already be committed', () async {
    final service = await signedService((r) async {
      throw TimeoutException('raw');
    });
    await expectLater(
      service.verifyReport('new'),
      throwsA(
        isA<AdminFailure>().having(
          (e) => e.message,
          'message',
          contains('mungkin sudah tersimpan'),
        ),
      ),
    );
  });

  test('non-admin profile cannot reach mutation endpoint', () async {
    var writes = 0;
    final httpClient = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      if (r.url.path == '/rest/v1/profiles') {
        return jsonResponse(r, {'id': userId, 'peran': 'warga'});
      }
      writes++;
      return jsonResponse(r, []);
    });
    final client = clientFor(httpClient);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: httpClient,
      client: client,
    );
    await service.signIn(email: 'warga@example.com', password: 'Password123!');
    await expectLater(
      service.verifyReport('new'),
      throwsA(isA<AdminFailure>()),
    );
    expect(writes, 0);
  });
}
