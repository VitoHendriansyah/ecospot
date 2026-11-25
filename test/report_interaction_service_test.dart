import 'dart:async';
import 'dart:convert';

import 'package:ecospot/services/report_interaction_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import 'auth_service_test.dart' show config, clientFor, sessionResponse, userId;
import 'report_read_service_test.dart' show detailRow;
import 'report_service_test.dart' show jsonResponse;

Map<String, dynamic> commentRow({
  String id = 'comment-id',
  String text = 'Informasi tambahan',
  String owner = userId,
}) => {
  'id': id,
  'report_id': 'report',
  'user_id': owner,
  'isi': text,
  'created_at': '2026-10-22T10:00:00Z',
  'author': {'nama': 'Warga uji'},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<SupabaseService> signed(
    Future<http.Response> Function(http.Request) handler,
  ) async {
    final httpClient = MockClient(
      (r) async => r.url.path == '/auth/v1/token'
          ? jsonResponse(r, sessionResponse())
          : handler(r),
    );
    final client = clientFor(httpClient);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: httpClient,
      client: client,
    );
    await service.signIn(email: 'uji@example.test', password: 'Password123!');
    return service;
  }

  test('nearby RPC network errors are typed offline and permission errors stay permanent', () async {
    for (final failure in [
      TimeoutException('raw'),
      http.ClientException('raw'),
      null,
    ]) {
      final service = await signed((request) async {
        if (failure != null) throw failure;
        return jsonResponse(request, {
          'code': '42501',
          'message': 'raw denied',
        }, status: 403);
      });
      await expectLater(
        service.nearbyReports(const LatLng(.92, 104.45)),
        throwsA(
          isA<InteractionFailure>()
              .having(
                (error) => error.isNetworkFailure,
                'isNetworkFailure',
                failure != null,
              )
              .having(
                (error) => error.message,
                'friendly message',
                isNot(contains('raw')),
              ),
        ),
      );
    }
  });

  test(
    'loads actual count, own support, newest comments and public author name',
    () async {
      final service = await signed((r) async {
        if (r.url.path.endsWith('/reports')) {
          return jsonResponse(r, {...detailRow('report'), 'support_count': 7});
        }
        if (r.url.path.endsWith('/report_supports')) {
          expect(r.url.queryParameters['user_id'], 'eq.$userId');
          expect(r.url.queryParameters['report_id'], 'eq.report');
          return jsonResponse(r, [
            {'id': 'support'},
          ]);
        }
        expect(r.url.path, '/rest/v1/comments');
        expect(r.url.queryParameters['report_id'], 'eq.report');
        expect(
          r.url.queryParameters['order'],
          'created_at.desc.nullslast,id.desc.nullslast',
        );
        expect(
          r.url.queryParameters['select'],
          contains('comments_user_id_fkey(nama)'),
        );
        return jsonResponse(r, [commentRow()]);
      });
      final result = await service.loadInteractions('report');
      expect(result.report.supportCount, 7);
      expect(result.hasSupported, isTrue);
      expect(result.comments.single.authorName, 'Warga uji');
    },
  );

  test(
    'support writes only own pair, never patches count; reads trigger result',
    () async {
      var count = 3;
      var inserts = 0;
      final service = await signed((r) async {
        if (r.url.path.endsWith('/reports')) {
          expect(r.method, 'GET');
          return jsonResponse(r, {
            ...detailRow('report'),
            'support_count': count,
          });
        }
        if (r.method == 'GET') return jsonResponse(r, []);
        expect(r.url.path, '/rest/v1/report_supports');
        expect(jsonDecode(r.body), {'report_id': 'report', 'user_id': userId});
        inserts++;
        count++;
        return http.Response('', 204, request: r);
      });
      final result = await service.supportReport('report');
      expect(result.alreadySupported, isFalse);
      expect(result.report.supportCount, 4);
      expect(inserts, 1);
    },
  );

  test('second support and unique race return friendly message without changing count', () async {
    for (final preExisting in [true, false]) {
      var inserts = 0;
      final service = await signed((r) async {
        if (r.url.path.endsWith('/reports')) {
          return jsonResponse(r, {...detailRow('report'), 'support_count': 4});
        }
        if (r.method == 'GET') {
          return jsonResponse(
            r,
            preExisting
                ? [
                    {'id': 'support'},
                  ]
                : [],
          );
        }
        inserts++;
        return jsonResponse(r, {
          'code': '23505',
          'message': 'private constraint name',
        }, status: 409);
      });
      final result = await service.supportReport('report');
      expect(result.message, 'Anda sudah mendukung laporan ini.');
      expect(result.report.supportCount, 4);
      expect(inserts, preExisting ? 0 : 1);
    }
  });

  test(
    'comment validates whitespace and 501 Unicode code points before network',
    () async {
      var calls = 0;
      final service = await signed((r) async {
        calls++;
        return jsonResponse(r, []);
      });
      for (final body in ['  ', List.filled(501, '😀').join()]) {
        await expectLater(
          service.addComment(
            id: 'id',
            reportId: 'report',
            authorId: userId,
            text: body,
          ),
          throwsA(
            isA<InteractionFailure>().having(
              (e) => e.message,
              'message',
              contains('500'),
            ),
          ),
        );
      }
      expect(calls, 0);
    },
  );

  test('500 character comment has stable ID and trimmed text, no manual timestamp/author spoof', () async {
    final body = List.filled(500, 'a').join();
    final service = await signed((r) async {
      if (r.url.path.endsWith('/reports')) {
        return jsonResponse(r, detailRow('report'));
      }
      if (r.method == 'GET') return jsonResponse(r, []);
      expect(jsonDecode(r.body), {
        'id': 'comment-id',
        'report_id': 'report',
        'user_id': userId,
        'isi': body,
      });
      return jsonResponse(r, [commentRow(text: body)]);
    });
    expect(
      (await service.addComment(
        id: 'comment-id',
        reportId: 'report',
        authorId: userId,
        text: ' $body ',
      )).text,
      body,
    );
  });

  test(
    'lost response retry reuses stored comment rather than insert again',
    () async {
      final service = await signed((r) async {
        expect(r.method, 'GET');
        return jsonResponse(
          r,
          r.url.path.endsWith('/reports') ? detailRow('report') : commentRow(),
        );
      });
      expect(
        (await service.addComment(
          id: 'comment-id',
          reportId: 'report',
          authorId: userId,
          text: 'Informasi tambahan',
        )).id,
        'comment-id',
      );
    },
  );

  test(
    'comment ID collision with another user/text is not reported as success',
    () async {
      final service = await signed(
        (r) async => jsonResponse(
          r,
          r.url.path.endsWith('/reports')
              ? detailRow('report')
              : commentRow(owner: 'someone-else'),
        ),
      );
      await expectLater(
        service.addComment(
          id: 'comment-id',
          reportId: 'report',
          authorId: userId,
          text: 'Informasi tambahan',
        ),
        throwsA(isA<InteractionFailure>()),
      );
    },
  );

  test('nearby RPC sends lat/lng and fixed 50 meter radius, excludes inactive reports', () async {
    final service = await signed((r) async {
      expect(r.url.path, '/rest/v1/rpc/nearby_reports');
      expect(jsonDecode(r.body), {'lat': .92, 'lng': 104.45, 'radius_m': 50});
      return jsonResponse(r, [
        detailRow('nearby'),
        detailRow('done', status: 'selesai'),
        detailRow('rejected', status: 'ditolak'),
      ]);
    });
    expect(
      (await service.nearbyReports(const LatLng(.92, 104.45))).single.id,
      'nearby',
    );
  });

  test(
    'timeout, RLS denial and network errors never expose raw messages',
    () async {
      for (final mode in ['timeout', 'rls', 'network']) {
        final service = await signed((r) async {
          if (mode == 'timeout') throw TimeoutException('private timeout');
          if (mode == 'network') throw http.ClientException('private network');
          return jsonResponse(r, {
            'code': '42501',
            'message': 'private detail',
          }, status: 403);
        });
        await expectLater(
          service.nearbyReports(const LatLng(.92, 104.45)),
          throwsA(
            isA<InteractionFailure>().having(
              (e) => e.message,
              'message',
              isNot(contains('private')),
            ),
          ),
        );
      }
    },
  );

  test(
    'changed author and unreadable report stop comment and support writes',
    () async {
      var calls = 0;
      final service = await signed((r) async {
        calls++;
        expect(r.method, 'GET');
        return jsonResponse(r, []);
      });
      await expectLater(
        service.addComment(
          id: 'id',
          reportId: 'report',
          authorId: 'other',
          text: 'Isi',
        ),
        throwsA(isA<InteractionFailure>()),
      );
      expect(calls, 0);
      await expectLater(
        service.supportReport('hidden'),
        throwsA(isA<InteractionFailure>()),
      );
      expect(calls, 1);
    },
  );
}
