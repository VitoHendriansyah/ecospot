import 'dart:async';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/services/report_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'auth_service_test.dart' show config, clientFor, sessionResponse, userId;
import 'report_service_test.dart' show row, jsonResponse;

Map<String, dynamic> detailRow(
  String id, {
  String status = 'baru',
  String owner = userId,
}) => {
  ...row(id, status: status),
  'reporter_id': owner,
  'assigned_to': null,
  'created_at': '2026-10-19T10:00:00Z',
  'alasan_penolakan': status == 'ditolak' ? 'Bukan titik sampah' : null,
};
Map<String, dynamic> logRow(
  String id,
  String status, {
  String time = '2026-10-19T10:00:00Z',
}) => {
  'id': id,
  'report_id': 'report-id',
  'status': status,
  'diubah_oleh': userId,
  'catatan': status == 'ditolak' ? 'Bukan titik sampah' : null,
  'created_at': time,
  'actor': {'nama': 'Pengguna uji'},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final hasWilayah in [true, false]) {
    test(
      'history/detail preserve report and resolve parent region (wilayah=$hasWilayah)',
      () async {
        final record = {
          ...detailRow('report-id'),
          'wilayah_id': hasWilayah ? 'kelurahan-id' : null,
          'wilayah': hasWilayah
              ? {
                  'nama': 'Tanjungpinang Timur',
                  'parent': {'nama': 'Bukit Bestari'},
                }
              : null,
        };
        final httpClient = MockClient((request) async {
          if (request.url.path == '/auth/v1/token') {
            return jsonResponse(request, sessionResponse());
          }
          if (request.url.path == '/rest/v1/reports') {
            final select = request.url.queryParameters['select']!;
            // Mirrors the PGRST200 returned by the hosted API for the rejected
            // self-FK hint. The parent must be requested by its column target.
            if (select.contains('wilayah!wilayah_parent_id_fkey')) {
              return jsonResponse(request, {
                'code': 'PGRST200',
                'message': 'Could not find a self-referencing relationship',
                'details': null,
                'hint': null,
              }, status: 400);
            }
            expect(select, contains('parent:parent_id(nama)'));
            expect(select, isNot(contains('!inner')));
            expect(request.headers['authorization'], startsWith('Bearer '));
            return jsonResponse(
              request,
              request.url.queryParameters.containsKey('id') ? record : [record],
            );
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
        await service.signIn(
          email: 'uji@example.com',
          password: 'Password123!',
        );
        final history = await service.loadMyReports();
        final detail = await service.loadReportDetail('report-id');
        for (final report in [history.single, detail.report]) {
          expect(report.id, 'report-id');
          expect(report.kelurahan, hasWilayah ? 'Tanjungpinang Timur' : null);
          expect(report.kecamatan, hasWilayah ? 'Bukit Bestari' : null);
        }
      },
    );
  }
  test('history explicitly filters authenticated owner, includes rejection, newest first', () async {
    final httpClient = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      expect(r.url.path, '/rest/v1/reports');
      expect(r.url.queryParameters['reporter_id'], 'eq.$userId');
      expect(r.url.queryParameters.containsKey('status'), isFalse);
      expect(
        r.url.queryParameters['order'],
        'created_at.desc.nullslast,id.desc.nullslast',
      );
      return jsonResponse(r, [
        detailRow('rejected', status: 'ditolak'),
        detailRow('other-owner', owner: 'another-user'),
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
    final history = await service.loadMyReports();
    expect(history.single.status, ReportStatus.ditolak);
    expect(history.single.rejectionReason, 'Bukan titik sampah');
    expect(history.single.createdAt, DateTime.utc(2026, 10, 19, 10));
  });

  test('history paginates instead of truncating at the first page', () async {
    var requests = 0;
    final httpClient = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      requests++;
      final offset = int.parse(r.url.queryParameters['offset'] ?? '0');
      return jsonResponse(
        r,
        offset == 0
            ? List.generate(200, (i) => detailRow('$i'))
            : [detailRow('200')],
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
    expect(await service.loadMyReports(), hasLength(201));
    expect(requests, 2);
  });

  test('history reads stored status and routing together per page under the owner filter', () async {
    var requests = 0;
    final httpClient = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      requests++;
      expect(r.method, 'GET');
      expect(r.url.path, '/rest/v1/reports');
      expect(r.url.queryParameters['reporter_id'], 'eq.$userId');
      final select = r.url.queryParameters['select']!;
      expect(select, contains('status_logs(id,report_id,status,created_at)'));
      expect(
        select,
        contains(
          'report_routing_logs(id,aksi,from_nama,to_nama,alasan,created_at)',
        ),
      );
      expect(select, isNot(contains('!inner')));
      return jsonResponse(r, [
        {
          ...detailRow('report-id', status: 'diverifikasi'),
          // Report columns intentionally disagree: only the events define stages.
          'verified_at': '2026-10-22T00:00:00Z',
          'status_logs': [
            logRow('verified', 'diverifikasi', time: '2026-10-20T10:00:00Z'),
            logRow('reported', 'baru'),
          ],
          'report_routing_logs': [
            {
              'id': 'route',
              'aksi': 'teruskan',
              'from_nama': 'Kelurahan A',
              'to_nama': 'Kecamatan A',
              'alasan': 'Bukan wilayah saya',
              'created_at': '2026-10-19T11:00:00Z',
            },
          ],
        },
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
    final entries = await service.loadMyReportHistory();
    expect(requests, 1);
    expect(
      entries.single.progress.stages[1].elapsed,
      'Diverifikasi 1 hari setelah dilaporkan',
    );
    expect(entries.single.progress.stages[2].at, isNull);
    expect(
      entries.single.progress.routingLogs.single.reason,
      'Bukan wilayah saya',
    );
  });

  test('history with empty or RLS-filtered child events retains reports and pagination', () async {
    var requests = 0;
    final httpClient = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      requests++;
      final offset = int.parse(r.url.queryParameters['offset'] ?? '0');
      final records = offset == 0
          ? List.generate(200, (i) => detailRow('$i'))
          : [detailRow('last')];
      return jsonResponse(r, [
        for (final row in records)
          {...row, 'status_logs': [], 'report_routing_logs': []},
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
    final entries = await service.loadMyReportHistory();
    expect(entries, hasLength(201));
    expect(requests, 2);
    expect(entries.every((entry) => entry.progress.logs.isEmpty), isTrue);
  });

  test('detail queries actual logs with actor name and preserves notes without inventing stages', () async {
    final httpClient = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      if (r.url.path == '/rest/v1/reports') {
        expect(r.url.queryParameters['id'], 'eq.report-id');
        return jsonResponse(r, detailRow('report-id', status: 'ditolak'));
      }
      expect(r.url.queryParameters['report_id'], 'eq.report-id');
      if (r.url.path == '/rest/v1/report_photos') {
        return jsonResponse(r, [
          {
            'id': 'photo',
            'url': 'https://photos.example.test/a.jpg',
            'tipe': 'sebelum',
          },
        ]);
      }
      expect(r.url.path, '/rest/v1/status_logs');
      expect(
        r.url.queryParameters['select'],
        contains('actor:profiles!status_logs_diubah_oleh_fkey(nama)'),
      );
      expect(
        r.url.queryParameters['order'],
        'created_at.asc.nullslast,id.asc.nullslast',
      );
      // Identical transaction times and reverse IDs: status progression breaks the tie.
      return jsonResponse(r, [
        logRow('a-reject', 'ditolak'),
        logRow('z-new', 'baru'),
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
    final detail = await service.loadReportDetail('report-id');
    expect(detail.logs.map((log) => log.status), [
      ReportStatus.baru,
      ReportStatus.ditolak,
    ]);
    expect(detail.logs.last.note, 'Bukan titik sampah');
    expect(detail.logs.last.actorName, 'Pengguna uji');
    expect(detail.photos, hasLength(1));
  });

  test('RLS-empty logs stay empty and no timestamps are synthesized from report columns', () async {
    final httpClient = MockClient((r) async {
      if (r.url.path == '/auth/v1/token') {
        return jsonResponse(r, sessionResponse());
      }
      return jsonResponse(
        r,
        r.url.path == '/rest/v1/reports' ? detailRow('report-id') : [],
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
    expect((await service.loadReportDetail('report-id')).logs, isEmpty);
  });

  test(
    'missing/forbidden report has friendly error and stops child queries',
    () async {
      var calls = 0;
      final httpClient = MockClient((r) async {
        if (r.url.path == '/auth/v1/token') {
          return jsonResponse(r, sessionResponse());
        }
        calls++;
        return http.Response(
          'null',
          200,
          request: r,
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
        service.loadReportDetail('hidden'),
        throwsA(
          isA<ReportFailure>().having(
            (e) => e.message,
            'message',
            contains('tidak ditemukan'),
          ),
        ),
      );
      expect(calls, 1);
    },
  );

  test(
    'public photo download does not forward auth or API headers to photo host',
    () async {
      final httpClient = MockClient((r) async {
        expect(r.url.host, 'photos.example.test');
        expect(r.headers.containsKey('apikey'), isFalse);
        expect(r.headers.containsKey('authorization'), isFalse);
        return http.Response.bytes([1, 2, 3], 200, request: r);
      });
      final service = SupabaseService(config: config, httpClient: httpClient);
      expect(
        await service.loadReportPhoto('https://photos.example.test/a.jpg'),
        [1, 2, 3],
      );
    },
  );

  test(
    'photo timeout, invalid URL and server errors never show raw details',
    () async {
      var timeout = true;
      final httpClient = MockClient((r) async {
        if (timeout) throw TimeoutException('raw debug information');
        return http.Response(
          'raw error with internal details',
          500,
          request: r,
        );
      });
      final service = SupabaseService(config: config, httpClient: httpClient);
      await expectLater(
        service.loadReportPhoto('http://unsafe.test/a.jpg'),
        throwsA(isA<ReportFailure>()),
      );
      await expectLater(
        service.loadReportPhoto('https://photos.example.test/a.jpg'),
        throwsA(
          isA<ReportFailure>().having(
            (e) => e.message,
            'message',
            contains('terlalu lama'),
          ),
        ),
      );
      timeout = false;
      await expectLater(
        service.loadReportPhoto('https://photos.example.test/a.jpg'),
        throwsA(
          isA<ReportFailure>().having(
            (e) => e.message,
            'message',
            isNot(contains('raw error')),
          ),
        ),
      );
    },
  );
}
