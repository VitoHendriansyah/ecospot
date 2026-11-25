import 'dart:async';

import 'package:ecospot/core/constants/app_config.dart';
import 'package:ecospot/main.dart';
import 'package:ecospot/providers/connection_provider.dart';
import 'package:ecospot/services/supabase_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const config = AppConfig(
  url: 'https://example.supabase.co',
  anonKey: 'test-public-key',
);

void main() {
  testWidgets('missing configuration renders safely without a network call', (
    tester,
  ) async {
    await tester.pumpWidget(const EcoSpotApp());
    expect(
      find.textContaining('Konfigurasi Supabase belum tersedia'),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('connection button reaches service and displays success', (
    tester,
  ) async {
    final client = MockClient((request) async {
      expect(request.url.path, '/auth/v1/settings');
      expect(request.headers['apikey'], config.anonKey);
      return http.Response('{"external":{"email":true}}', 200);
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      EcoSpotApp(
        service: SupabaseService(config: config, httpClient: client),
      ),
    );
    await tester.tap(find.text('Uji koneksi Supabase'));
    await tester.pumpAndSettle();
    expect(find.text('Berhasil terhubung ke Supabase.'), findsOneWidget);
  });

  for (final code in [401, 403, 500]) {
    test(
      'HTTP $code produces a friendly message without response contents',
      () async {
        final client = MockClient(
          (_) async => http.Response('internal secret detail', code),
        );
        addTearDown(client.close);
        final provider = ConnectionProvider(
          SupabaseService(config: config, httpClient: client),
        );
        addTearDown(provider.dispose);
        await provider.checkConnection();
        expect(provider.isConnected, isFalse);
        expect(provider.isLoading, isFalse);
        expect(provider.message, isNot(contains('internal secret detail')));
        expect(
          provider.message,
          contains(code == 500 ? 'belum dapat dihubungi' : 'Kunci publik'),
        );
      },
    );
  }

  test('timeout is translated and permits retry', () async {
    final client = MockClient(
      (_) async => throw TimeoutException('raw timeout'),
    );
    addTearDown(client.close);
    final provider = ConnectionProvider(
      SupabaseService(config: config, httpClient: client),
    );
    addTearDown(provider.dispose);
    await provider.checkConnection();
    expect(provider.message, contains('Koneksi terlalu lama'));
    expect(provider.canCheck, isTrue);
  });

  test('duplicate taps do not send duplicate requests; disposal during request is safe', () async {
    final response = Completer<http.Response>();
    var calls = 0;
    final client = MockClient((_) {
      calls++;
      return response.future;
    });
    addTearDown(client.close);
    final provider = ConnectionProvider(
      SupabaseService(config: config, httpClient: client),
    );
    final pending = provider.checkConnection();
    await provider.checkConnection();
    provider.dispose();
    response.complete(http.Response('{}', 200));
    await pending;
    expect(calls, 1);
  });

  test('invalid configuration cannot initialize SDK', () {
    expect(const AppConfig.fromEnvironment().isValid, isFalse);
    expect(
      const AppConfig(url: 'http://example.com', anonKey: 'x').isValid,
      isFalse,
    );
    expect(
      const AppConfig(url: 'https://example.com', anonKey: '').isValid,
      isFalse,
    );
    expect(config.isValid, isTrue);
  });
}
