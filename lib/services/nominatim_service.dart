import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants/app_config.dart';
import '../core/utils/timeout_http_client.dart';
import '../models/address_result.dart';

class NominatimFailure implements Exception {
  const NominatimFailure(this.message);
  final String message;
}

class NominatimService {
  NominatimService({
    http.Client? client,
    Uri? endpoint,
    this._elapsed,
    Future<void> Function(Duration)? delay,
  }) : _client = client ?? TimeoutHttpClient(),
       _endpoint =
           endpoint ?? Uri.https('nominatim.openstreetmap.org', '/search'),
       _delay = delay ?? Future<void>.delayed;

  static const userAgent = 'EcoSpot/0.1.0 (com.ecospot.ecospot; Android)';
  final http.Client _client;
  final Uri _endpoint;
  final Stopwatch _clock = Stopwatch()..start();
  final Duration Function()? _elapsed;
  final Future<void> Function(Duration) _delay;
  final Map<String, List<AddressResult>> _cache = {};
  Future<void> _queue = Future<void>.value();
  Duration? _lastStarted;
  bool _disposed = false;
  Duration get _now => _elapsed?.call() ?? _clock.elapsed;

  /// One app-wide instance serializes requests across roles and map tabs.
  /// No query is sent until the caller explicitly submits the search.
  Future<List<AddressResult>> search(String query) {
    final normalized = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    final key = normalized.toLowerCase();
    final result = _queue.then((_) async {
      if (_disposed) {
        throw const NominatimFailure(
          'Pencarian sudah ditutup. Buka ulang peta.',
        );
      }
      if (normalized.isEmpty) {
        throw const NominatimFailure('Masukkan alamat atau nama tempat.');
      }
      if (_cache.containsKey(key)) return _cache[key]!;
      try {
        final last = _lastStarted;
        if (last != null) {
          final remaining = const Duration(seconds: 1) - (_now - last);
          if (remaining > Duration.zero) await _delay(remaining);
        }
        if (_disposed) throw const NominatimFailure('Pencarian sudah ditutup.');
        _lastStarted = _now;
        final response = await _client
            .get(
              _endpoint.replace(
                queryParameters: {
                  ..._endpoint.queryParameters,
                  'q': normalized,
                  'format': 'jsonv2',
                  'limit': '5',
                },
              ),
              headers: {
                'User-Agent': userAgent,
                'Accept': 'application/json',
                'Accept-Language': 'id',
              },
            )
            .timeout(AppConfig.networkTimeout);
        if (response.statusCode == 429) {
          throw const NominatimFailure(
            'Pencarian terlalu sering. Tunggu sebentar, lalu coba lagi.',
          );
        }
        if (response.statusCode != 200) {
          throw const NominatimFailure(
            'Layanan pencarian belum tersedia. Coba lagi nanti.',
          );
        }
        final rows = jsonDecode(utf8.decode(response.bodyBytes));
        if (rows is! List) throw const FormatException('Invalid response');
        final addresses = List<AddressResult>.unmodifiable(
          rows
              .take(5)
              .map(
                (row) => AddressResult.fromJson(
                  Map<String, dynamic>.from(row as Map),
                ),
              ),
        );
        if (!_disposed) _cache[key] = addresses;
        return addresses;
      } on NominatimFailure {
        rethrow;
      } on TimeoutException {
        throw const NominatimFailure(
          'Pencarian terlalu lama. Periksa internet, lalu coba lagi.',
        );
      } on FormatException {
        throw const NominatimFailure(
          'Hasil pencarian belum dapat dibaca. Coba alamat lain.',
        );
      } catch (_) {
        throw const NominatimFailure(
          'Alamat belum dapat dicari. Periksa koneksi internet Anda.',
        );
      }
    });
    // A failed request must not poison the queue or reset the throttle.
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  void dispose() {
    _disposed = true;
    _cache.clear();
    _clock.stop();
    _client.close();
  }
}
