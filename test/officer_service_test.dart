import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/services/officer_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'auth_service_test.dart' show config, clientFor, sessionResponse, userId;
import 'report_read_service_test.dart' show detailRow;
import 'report_service_test.dart' show jsonResponse;

Map<String, dynamic> taskRow([String status = 'diproses']) => {
  ...detailRow('task', status: status),
  'assigned_to': userId,
};
final evidence = ReportPhoto(
  id: '60000000-0000-0000-0000-000000000001',
  bytes: Uint8List.fromList([1, 2, 3]),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<SupabaseService> serviceFor(
    Future<http.Response> Function(http.Request) handler, {
    String role = 'petugas',
  }) async {
    final httpClient = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      if (r.url.path == '/rest/v1/profiles') {
        return jsonResponse(r, {'id': userId, 'peran': role});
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
    await service.signIn(
      email: 'officer@example.test',
      password: 'Password123!',
    );
    return service;
  }

  Future<Report> finish(SupabaseService s) => s.completeTask(
    reportId: 'task',
    officerId: userId,
    photo: evidence,
    onProgress: (_) {},
  );

  test('task query filters assignment on server, stable order, and rejects unrelated returned rows', () async {
    final service = await serviceFor((r) async {
      expect(r.url.queryParameters['assigned_to'], 'eq.$userId');
      expect(
        r.url.queryParameters['status'],
        'in.("diverifikasi","diproses","selesai")',
      );
      expect(
        r.url.queryParameters['order'],
        'created_at.asc.nullslast,id.asc.nullslast',
      );
      return jsonResponse(r, [
        taskRow(),
        {...taskRow(), 'assigned_to': 'other'},
      ]);
    });
    expect(await service.loadAssignedReports(), hasLength(1));
  });
  test(
    'start only patches status with assignment and previous-status conditions',
    () async {
      final service = await serviceFor((r) async {
        expect(r.method, 'PATCH');
        expect(jsonDecode(r.body), {'status': 'diproses'});
        expect(r.url.queryParameters['assigned_to'], 'eq.$userId');
        expect(r.url.queryParameters['status'], 'eq.diverifikasi');
        expect(r.headers['prefer'], contains('return=representation'));
        expect(r.url.queryParameters['select'], contains('routing_version'));
        return jsonResponse(r, [taskRow()]);
      });
      expect((await service.startTask('task')).status, ReportStatus.diproses);
    },
  );
  test('upload and photo record must succeed before completion, no client timeline write', () async {
    final steps = <String>[];
    final service = await serviceFor((r) async {
      if (r.url.path == '/rest/v1/rpc/my_scoped_tasks' && r.method == 'GET') {
        return jsonResponse(r, taskRow());
      }
      if (r.url.path.startsWith('/storage/')) {
        steps.add('upload');
        expect(
          r.url.path,
          contains('/$userId/task/sesudah-${evidence.id}.jpg'),
        );
        expect(r.headers['x-upsert'], 'false');
        return jsonResponse(r, {'Key': r.url.path});
      }
      if (r.url.path == '/rest/v1/report_photos' && r.method == 'GET') {
        return jsonResponse(r, []);
      }
      if (r.url.path == '/rest/v1/report_photos') {
        steps.add('photo');
        final body = jsonDecode(r.body);
        expect(body['tipe'], 'sesudah');
        expect(body['report_id'], 'task');
        expect(body['id'], evidence.id);
        return http.Response('', 204, request: r);
      }
      steps.add('status');
      expect(r.url.path, '/rest/v1/reports');
      expect(jsonDecode(r.body), {'status': 'selesai'});
      expect(r.url.queryParameters['status'], 'eq.diproses');
      expect(r.url.queryParameters['assigned_to'], 'eq.$userId');
      expect(r.headers['prefer'], contains('return=representation'));
      expect(r.url.queryParameters['select'], contains('routing_version'));
      return jsonResponse(r, [taskRow('selesai')]);
    });
    expect((await finish(service)).status, ReportStatus.selesai);
    expect(steps, ['upload', 'photo', 'status']);
  });
  test(
    'failed storage upload leaves status untouched and hides raw failure',
    () async {
      var writes = 0;
      final service = await serviceFor((r) async {
        if (r.url.path == '/rest/v1/reports' ||
            r.url.path == '/rest/v1/rpc/my_scoped_tasks') {
          if (r.method == 'PATCH') writes++;
          return jsonResponse(r, taskRow());
        }
        return jsonResponse(r, {
          'message': 'raw-private',
          'statusCode': '403',
        }, status: 403);
      });
      await expectLater(
        finish(service),
        throwsA(
          isA<OfficerFailure>().having(
            (e) => e.message,
            'message',
            contains('Status belum diubah'),
          ),
        ),
      );
      expect(writes, 0);
    },
  );
  test('failed photo row insert cannot advance status', () async {
    var patches = 0;
    final service = await serviceFor((r) async {
      if (r.url.path == '/rest/v1/reports' ||
          r.url.path == '/rest/v1/rpc/my_scoped_tasks') {
        if (r.method == 'PATCH') patches++;
        return jsonResponse(r, taskRow());
      }
      if (r.url.path.startsWith('/storage/')) {
        return jsonResponse(r, {'Key': 'ok'});
      }
      if (r.method == 'GET') return jsonResponse(r, []);
      return jsonResponse(r, {
        'message': 'raw-private',
        'code': '42501',
      }, status: 403);
    });
    await expectLater(finish(service), throwsA(isA<OfficerFailure>()));
    expect(patches, 0);
  });
  test('retry reuses same uploaded object and evidence row without insert/update/delete', () async {
    final service = await serviceFor((r) async {
      if (r.url.path.contains('/object/info/')) {
        return jsonResponse(r, {
          'id': 'id',
          'version': '1',
          'name': 'file.jpg',
          'bucket_id': 'report-photos',
          'created_at': '2026-10-19',
          'size': 3,
          'content_type': 'image/jpeg',
        });
      }
      if (r.url.path.startsWith('/storage/')) {
        return jsonResponse(r, {
          'message': 'The resource already exists',
          'error': 'Duplicate',
          'statusCode': '409',
        }, status: 409);
      }
      if (r.url.path == '/rest/v1/report_photos') {
        expect(r.method, 'GET');
        return jsonResponse(r, {
          'id': evidence.id,
          'report_id': 'task',
          'tipe': 'sesudah',
          'url':
              '${config.url}/storage/v1/object/public/report-photos/$userId/task/sesudah-${evidence.id}.jpg',
        });
      }
      return jsonResponse(
        r,
        r.method == 'GET' ? taskRow() : [taskRow('selesai')],
      );
    });
    expect((await finish(service)).status, ReportStatus.selesai);
  });
  test(
    'already completed response is reconciled without uploading again',
    () async {
      var calls = 0;
      final service = await serviceFor((r) async {
        calls++;
        expect(r.method, 'GET');
        expect(r.url.path, '/rest/v1/rpc/my_scoped_tasks');
        return jsonResponse(r, taskRow('selesai'));
      });
      expect((await finish(service)).status, ReportStatus.selesai);
      expect(calls, 1);
    },
  );
  test('unassigned report and wrong status stop before upload', () async {
    for (final row in [null, taskRow('diverifikasi')]) {
      final service = await serviceFor((r) async {
        expect(r.url.path, '/rest/v1/rpc/my_scoped_tasks');
        expect(r.method, 'GET');
        return jsonResponse(r, row ?? []);
      });
      await expectLater(finish(service), throwsA(isA<OfficerFailure>()));
    }
  });
  test('non-officer blocked before report/storage access', () async {
    final service = await serviceFor(
      (_) async => throw StateError('Must not access tasks'),
      role: 'warga',
    );
    await expectLater(
      service.startTask('task'),
      throwsA(
        isA<OfficerFailure>().having(
          (e) => e.message,
          'message',
          contains('hanya tersedia'),
        ),
      ),
    );
  });
  test(
    'stale mutation, trigger refusal, and timeout have clear safe errors',
    () async {
      for (final mode in ['stale', 'trigger', 'timeout']) {
        final service = await serviceFor((r) async {
          if (mode == 'timeout') throw TimeoutException('raw-private');
          return mode == 'stale'
              ? jsonResponse(r, [])
              : jsonResponse(r, {
                  'message': 'Perubahan status laporan tidak diizinkan.',
                  'code': 'P0001',
                }, status: 400);
        });
        await expectLater(
          service.startTask('task'),
          throwsA(
            isA<OfficerFailure>().having(
              (e) => e.message,
              'message',
              isNot(contains('raw-private')),
            ),
          ),
        );
      }
    },
  );
}
