import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/services/report_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'auth_service_test.dart' show config, clientFor, sessionResponse, userId;
import 'report_service_test.dart' show row, jsonResponse;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  ReportSubmission input({
    String? wilayahId,
    String authorId = userId,
  }) => ReportSubmission(
    id: newReportId(),
    authorId: authorId,
    wilayahId: wilayahId,
    position: const LatLng(.92, 104.45),
    wasteType: WasteType.organik,
    volume: WasteVolume.besar,
    description: 'Uji foto',
    photos: List.generate(
      3,
      (_) =>
          ReportPhoto(id: newReportId(), bytes: Uint8List.fromList([1, 2, 3])),
    ),
  );

  test('HTTP upload timeout/client failure is typed offline; permission failure is not', () async {
    for (final failure in [
      TimeoutException('raw'),
      http.ClientException('raw'),
      null,
    ]) {
      final httpClient = MockClient((request) async {
        if (request.url.path == '/auth/v1/token') {
          return jsonResponse(request, sessionResponse());
        }
        if (failure != null) throw failure;
        return jsonResponse(request, {
          'statusCode': '403',
          'error': 'Unauthorized',
          'message': 'raw permission',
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
        service.submitReport(input(), onProgress: (_) {}),
        throwsA(
          isA<ReportFailure>()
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
    'uploads all JPEG photos to owner paths before one atomic RPC',
    () async {
      final request = input(wilayahId: '10000000-0000-0000-0000-000000000001');
      final uploads = <String>[];
      var rpcCalls = 0;
      final httpClient = MockClient((r) async {
        if (r.url.path == '/auth/v1/token') {
          return jsonResponse(r, sessionResponse());
        }
        if (r.url.path.startsWith('/storage/v1/object/report-photos/')) {
          expect(r.method, 'POST');
          expect(r.headers['content-type'], startsWith('multipart/form-data;'));
          expect(r.headers['x-upsert'], 'false');
          expect(r.body, contains('content-type: image/jpeg'));
          expect(r.bodyBytes, containsAllInOrder([1, 2, 3]));
          uploads.add(r.url.path);
          return jsonResponse(r, {'Key': r.url.path});
        }
        expect(uploads, hasLength(3));
        expect(r.url.path, '/rest/v1/rpc/create_report_with_photos');
        rpcCalls++;
        final body = jsonDecode(r.body) as Map;
        expect(body['p_id'], request.id);
        expect(body['p_wilayah_id'], request.wilayahId);
        expect(body['p_waste_type'], 'organik');
        expect(body['p_lng'], 104.45);
        expect(body['p_photos'], hasLength(3));
        for (final p in body['p_photos']) {
          expect(p['path'], startsWith('$userId/${request.id}/'));
          expect(
            p['url'],
            startsWith('${config.url}/storage/v1/object/public/report-photos/'),
          );
        }
        return jsonResponse(r, row(request.id));
      });
      final client = clientFor(httpClient);
      addTearDown(client.dispose);
      final service = SupabaseService(
        config: config,
        httpClient: httpClient,
        client: client,
      );
      await service.signIn(email: 'uji@example.com', password: 'Password123!');
      expect(
        (await service.submitReport(request, onProgress: (_) {})).status,
        ReportStatus.baru,
      );
      expect(rpcCalls, 1);
    },
  );

  test(
    'a different active account cannot upload photos or create the report',
    () async {
      final requests = <http.Request>[];
      final httpClient = MockClient((request) async {
        if (request.url.path == '/auth/v1/token') {
          return jsonResponse(request, sessionResponse());
        }
        requests.add(request);
        return jsonResponse(request, {}, status: 500);
      });
      final client = clientFor(httpClient);
      addTearDown(client.dispose);
      final service = SupabaseService(
        config: config,
        httpClient: httpClient,
        client: client,
      );
      await service.signIn(email: 'uji@example.com', password: 'Password123!');
      expect(service.currentUserId, userId);

      final submission = input(authorId: '00000000-0000-0000-0000-000000000002');
      await expectLater(
        service.submitReport(submission, onProgress: (_) {}),
        throwsA(
          isA<ReportFailure>().having(
            (failure) => failure.message,
            'message',
            'Sesi telah berubah. Masuk kembali sebelum mengirim laporan.',
          ),
        ),
      );
      expect(requests, isEmpty);
    },
  );

  test(
    'upload failure does not create report and never exposes raw error',
    () async {
      var calls = 0;
      final httpClient = MockClient((r) async {
        if (r.url.path == '/auth/v1/token') {
          return jsonResponse(r, sessionResponse());
        }
        calls++;
        expect(r.url.path, contains('/storage/v1/object/'));
        return jsonResponse(r, {
          'message': 'sensitive raw output',
          'statusCode': '403',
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
        service.submitReport(input(), onProgress: (_) {}),
        throwsA(
          isA<ReportFailure>().having(
            (e) => e.message,
            'message',
            contains('Foto belum'),
          ),
        ),
      );
      expect(calls, 1);
    },
  );

  test(
    'retry recognizes previously uploaded objects without UPDATE or DELETE',
    () async {
      final request = input();
      var infoCalls = 0;
      final httpClient = MockClient((r) async {
        if (r.url.path == '/auth/v1/token') {
          return jsonResponse(r, sessionResponse());
        }
        if (r.url.path.contains('/object/info/')) {
          infoCalls++;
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
        return jsonResponse(r, row(request.id));
      });
      final client = clientFor(httpClient);
      addTearDown(client.dispose);
      final service = SupabaseService(
        config: config,
        httpClient: httpClient,
        client: client,
      );
      await service.signIn(email: 'uji@example.com', password: 'Password123!');
      expect(
        (await service.submitReport(request, onProgress: (_) {})).id,
        request.id,
      );
      expect(infoCalls, 3);
    },
  );
}
