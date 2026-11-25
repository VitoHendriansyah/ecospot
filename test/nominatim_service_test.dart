import 'dart:async';
import 'dart:convert';

import 'package:ecospot/services/nominatim_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, String> addressRow([String label = 'Tanjungpinang']) => {
  'lat': '0.9187',
  'lon': '104.4553',
  'display_name': label,
};

void main() {
  NominatimService makeService(
    Future<http.Response> Function(http.Request) handler, {
    Duration Function()? elapsed,
    Future<void> Function(Duration)? delay,
  }) {
    final service = NominatimService(
      client: MockClient(handler),
      elapsed: elapsed,
      delay: delay,
    );
    addTearDown(service.dispose);
    return service;
  }

  test('GET uses EcoSpot user agent, limit 5 and Indonesian JSON; sends no Supabase credentials', () async {
    final service = makeService((r) async {
      expect(r.url.host, 'nominatim.openstreetmap.org');
      expect(r.url.path, '/search');
      expect(r.url.queryParameters, {
        'q': 'Tanjungpinang',
        'format': 'jsonv2',
        'limit': '5',
      });
      expect(r.headers['user-agent'], contains('EcoSpot'));
      expect(r.headers['user-agent'], contains('com.ecospot.ecospot'));
      expect(r.headers['accept-language'], 'id');
      expect(r.headers.containsKey('authorization'), isFalse);
      expect(r.headers.containsKey('apikey'), isFalse);
      return http.Response(
        jsonEncode(List.generate(8, (i) => addressRow('Alamat $i'))),
        200,
      );
    });
    final results = await service.search('  Tanjungpinang  ');
    expect(results, hasLength(5));
    expect(results.first.position.latitude, .9187);
    expect(() => results.clear(), throwsUnsupportedError);
  });
  test(
    'session cache normalizes case and whitespace, including zero results',
    () async {
      var calls = 0;
      final service = makeService((r) async {
        calls++;
        return http.Response('[]', 200);
      });
      await service.search('Jalan  Merdeka');
      await service.search(' jalan merdeka ');
      expect(calls, 1);
    },
  );
  test('concurrent queries serialize and request starts are at least one second apart', () async {
    var time = Duration.zero;
    final starts = <Duration>[];
    final delays = <Duration>[];
    final firstResponse = Completer<http.Response>();
    final service = makeService(
      (r) async {
        starts.add(time);
        if (starts.length == 1) return firstResponse.future;
        return http.Response('[]', 200);
      },
      elapsed: () => time,
      delay: (value) async {
        delays.add(value);
        time += value;
      },
    );
    final first = service.search('Satu');
    final second = service.search('Dua');
    final third = service.search('Tiga');
    await Future<void>.delayed(Duration.zero);
    expect(starts, hasLength(1));
    firstResponse.complete(http.Response('[]', 200));
    await Future.wait([first, second, third]);
    expect(starts, [
      Duration.zero,
      const Duration(seconds: 1),
      const Duration(seconds: 2),
    ]);
    expect(delays, [const Duration(seconds: 1), const Duration(seconds: 1)]);
  });
  test(
    'failure is not cached and retry still honors previous request start time',
    () async {
      var time = Duration.zero;
      var calls = 0;
      final service = makeService(
        (r) async {
          calls++;
          if (calls == 1) return http.Response('private details', 429);
          return http.Response('[]', 200);
        },
        elapsed: () => time,
        delay: (value) async => time += value,
      );
      await expectLater(
        service.search('Alamat'),
        throwsA(
          isA<NominatimFailure>().having(
            (e) => e.message,
            'message',
            contains('Tunggu'),
          ),
        ),
      );
      await service.search('Alamat');
      expect(calls, 2);
      expect(time, const Duration(seconds: 1));
    },
  );
  test('timeouts, invalid responses, server failures and transport errors are friendly', () async {
    for (final mode in ['timeout', 'network', 'server', 'json', 'point']) {
      final service = makeService((r) async {
        if (mode == 'timeout') throw TimeoutException('private details');
        if (mode == 'network') throw http.ClientException('private details');
        if (mode == 'server') return http.Response('private details', 503);
        if (mode == 'json') {
          return http.Response('not JSON private details', 200);
        }
        return http.Response(
          jsonEncode([
            {...addressRow(), 'lat': '999'},
          ]),
          200,
        );
      });
      await expectLater(
        service.search('Alamat'),
        throwsA(
          isA<NominatimFailure>().having(
            (e) => e.message,
            'safe message',
            isNot(contains('private')),
          ),
        ),
      );
    }
  });
  test('blank query and closed service do not send network requests', () async {
    var calls = 0;
    final service = NominatimService(
      client: MockClient((r) async {
        calls++;
        return http.Response('[]', 200);
      }),
    );
    await expectLater(service.search(' '), throwsA(isA<NominatimFailure>()));
    service.dispose();
    await expectLater(
      service.search('Alamat'),
      throwsA(isA<NominatimFailure>()),
    );
    expect(calls, 0);
  });
}
