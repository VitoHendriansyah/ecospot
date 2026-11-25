import 'dart:async';
import 'dart:convert';

import 'package:csv/csv.dart';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/region_recap.dart';
import 'package:ecospot/services/admin_service.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service_test.dart' show config, clientFor, sessionResponse, userId;
import 'report_service_test.dart' show jsonResponse;

Map<String, Object?> recapResponse() {
  Map<String, int> counts(int count) => {
    'baru': count,
    'diverifikasi': 0,
    'diproses': 0,
    'selesai': 0,
    'ditolak': 0,
  };
  final region = {
    'id': 'district-a',
    'nama': 'Kecamatan A',
    'level': 'kecamatan',
    'parent_id': 'city',
  };
  return {
    'scope': region,
    'selected': region,
    'regions': [region],
    'group_level': 'kecamatan',
    'period': 'year',
    'period_start': '2024-12-31T17:00:00Z',
    'period_end': '2025-12-31T17:00:00Z',
    'as_of': '2026-11-25T10:00:00Z',
    'years': [2025, 2023],
    'selected_year': 2025,
    'total': 1,
    'counts': counts(1),
    'rows': [
      {
        'id': 'district-a',
        'nama': 'Kecamatan A',
        'level': 'kecamatan',
        'total': 1,
        'counts': counts(1),
      },
    ],
    'annual': [
      {'year': 2023, 'total': 2, 'counts': counts(2)},
      {'year': 2025, 'total': 1, 'counts': counts(1)},
    ],
    'monthly': [
      for (var m = 1; m <= 12; m++)
        {'month': m, 'total': m == 1 ? 1 : 0, 'counts': counts(m == 1 ? 1 : 0)},
    ],
    'durations': [
      {
        'key': 'created_verified',
        'n': 1,
        'mean_seconds': 90.5,
        'median_seconds': 90.5,
      },
      for (final key in [
        'verified_processing',
        'processing_completed',
        'created_completed',
      ])
        {'key': key, 'n': 0, 'mean_seconds': null, 'median_seconds': null},
    ],
    'forwarded_count': 1,
    'waiting_verification_count': 7,
    'unassigned_count': 0,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SupabaseService> serviceFor(
    Future<http.Response> Function(http.Request) handler, {
    String role = 'admin',
  }) async {
    final transport = MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return jsonResponse(request, sessionResponse());
      }
      if (request.url.path == '/rest/v1/profiles') {
        return jsonResponse(request, {'id': userId, 'peran': role});
      }
      return handler(request);
    });
    final client = clientFor(transport);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: transport,
      client: client,
    );
    await service.signIn(email: 'admin@example.test', password: 'Password123!');
    return service;
  }

  test('filtered CSV paginates with WIB dates, period context and formula protection', () async {
    var calls = 0;
    final service = await serviceFor((r) async {
      expect(r.url.path, '/rest/v1/rpc/admin_region_reports');
      final body = jsonDecode(r.body) as Map;
      expect(body['p_wilayah_id'], 'district-a');
      expect(body['p_year'], 2025);
      expect(body['p_expected_start'], '2024-12-31T17:00:00.000Z');
      final offset = int.parse(r.url.queryParameters['offset'] ?? '0');
      calls++;
      return jsonResponse(
        r,
        List.generate(
          offset == 0 ? 200 : 1,
          (i) => {
            'id': 'report-${offset + i}',
            'tanggal': '2024-12-31T17:30:00Z',
            'jenis': 'plastik',
            'volume': 'kecil',
            'status': 'baru',
            'lat': .92,
            'lng': 104.45,
            'pelapor': '=SUM(1)',
            'petugas': 'Petugas',
          },
        ),
      );
    });
    final file = await service.loadRegionRecapExport(
      RegionRecap.fromJson(recapResponse()),
    );
    expect(calls, 2);
    final rows = csv.decode(utf8.decode(file.bytes).replaceFirst('\uFEFF', ''));
    expect(rows, hasLength(202));
    expect(rows.first, hasLength(14));
    expect(rows[1][1], '2025-01-01T00:30:00.000+07:00');
    expect(rows[1][7], "'=SUM(1)");
    expect(rows[1][9], 'Kecamatan A');
    expect(rows[1][11], 'Tahun 2025');
    expect(rows[1][12], '2025-01-01T00:00:00.000+07:00');
    expect(file.filename, contains('kecamatan-Kecamatan_A-year-2025.csv'));
  });

  test(
    'empty filtered export does not generate a misleading header-only CSV',
    () async {
      final service = await serviceFor((r) async => jsonResponse(r, []));
      await expectLater(
        service.loadRegionRecapExport(RegionRecap.fromJson(recapResponse())),
        throwsA(
          isA<AdminFailure>().having(
            (e) => e.message,
            'message',
            contains('Belum ada data'),
          ),
        ),
      );
    },
  );

  test('model preserves server year choices, WIB bounds, nullable metrics and independent counts', () {
    final data = RegionRecap.fromJson(recapResponse());
    expect(data.years, [2025, 2023]);
    expect(data.selectedYear, 2025);
    expect(data.periodStart, DateTime.utc(2024, 12, 31, 17));
    expect(data.periodEnd, DateTime.utc(2025, 12, 31, 17));
    expect(data.count(ReportStatus.baru), 1);
    expect(data.rows.single.count(ReportStatus.ditolak), 0);
    expect(data.monthly, hasLength(12));
    expect(data.annual.first.year, 2023);
    expect(data.durations.first.meanSeconds, 90.5);
    expect(data.durations[1].n, 0);
    expect(data.durations[1].meanSeconds, isNull);
    expect(data.waitingVerificationCount, 7);
    expect(data.forwardedCount, 1);
  });

  test('RPC sends selected area, level, period and year without actor or device-computed dates', () async {
    var calls = 0;
    final service = await serviceFor((request) async {
      calls++;
      expect(request.method, 'POST');
      expect(request.url.path, '/rest/v1/rpc/admin_region_recap');
      expect(jsonDecode(request.body), {
        'p_wilayah_id': 'district-a',
        'p_level': 'kecamatan',
        'p_period': 'year',
        'p_year': 2025,
      });
      return jsonResponse(request, recapResponse());
    });
    final result = await service.loadRegionRecap(
      wilayahId: 'district-a',
      groupLevel: 'kecamatan',
      period: RecapPeriod.year,
      year: 2025,
    );
    expect(result.total, 1);
    expect(calls, 1);
  });

  test('default selection is resolved by database from current account and available report years', () async {
    final service = await serviceFor((request) async {
      expect(jsonDecode(request.body), {
        'p_wilayah_id': null,
        'p_level': null,
        'p_period': 'all',
        'p_year': null,
      });
      return jsonResponse(request, {
        ...recapResponse(),
        'period': 'all',
        'period_start': null,
        'period_end': null,
      });
    });
    final result = await service.loadRegionRecap();
    expect(result.period, RecapPeriod.all);
    expect(result.periodStart, isNull);
    expect(result.selectedYear, 2025);
  });

  test('non-admin role stops before invoking the aggregate RPC', () async {
    var calls = 0;
    final service = await serviceFor((request) async {
      calls++;
      throw StateError('No RPC');
    }, role: 'warga');
    await expectLater(service.loadRegionRecap(), throwsA(isA<AdminFailure>()));
    expect(calls, 0);
  });

  test('known scope denial is readable, unknown SQL errors do not expose internal data', () async {
    for (final message in [
      'Wilayah rekap berada di luar cakupan akun.',
      'private-internal-secret',
    ]) {
      final service = await serviceFor(
        (request) async => jsonResponse(request, {
          'message': message,
          'code': 'P0001',
        }, status: 400),
      );
      await expectLater(
        service.loadRegionRecap(),
        throwsA(
          isA<AdminFailure>().having(
            (failure) => failure.message,
            'safe message',
            message.startsWith('Wilayah')
                ? equals(message)
                : isNot(contains(message)),
          ),
        ),
      );
    }
  });

  test(
    'malformed aggregate is a setup error instead of invented zero totals',
    () async {
      final service = await serviceFor(
        (request) async => jsonResponse(request, {'total': 0}),
      );
      await expectLater(
        service.loadRegionRecap(),
        throwsA(
          isA<AdminFailure>().having(
            (failure) => failure.message,
            'message',
            contains('Format rekap belum sesuai'),
          ),
        ),
      );
    },
  );

  test('a late aggregate response cannot escape after sign-out', () async {
    final pending = Completer<http.Response>();
    final sent = Completer<http.Request>();
    final transport = MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return jsonResponse(request, sessionResponse());
      }
      if (request.url.path == '/auth/v1/logout') {
        return http.Response('', 200, request: request);
      }
      if (request.url.path == '/rest/v1/profiles') {
        return jsonResponse(request, {'id': userId, 'peran': 'admin'});
      }
      sent.complete(request);
      return pending.future;
    });
    final client = clientFor(transport);
    addTearDown(client.dispose);
    final service = SupabaseService(
      config: config,
      httpClient: transport,
      client: client,
    );
    await service.signIn(email: 'admin@example.test', password: 'Password123!');
    final result = service.loadRegionRecap();
    final request = await sent.future;
    await client.auth.signOut(scope: SignOutScope.local);
    pending.complete(jsonResponse(request, recapResponse()));
    await expectLater(
      result,
      throwsA(
        isA<AdminFailure>().having(
          (f) => f.message,
          'session changed',
          contains('Sesi berubah'),
        ),
      ),
    );
  });
}
