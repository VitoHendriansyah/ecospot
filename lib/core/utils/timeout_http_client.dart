import 'package:http/http.dart' as http;

import '../constants/app_config.dart';

/// Bounds response headers and response-stream inactivity for SDK requests.
class TimeoutHttpClient extends http.BaseClient {
  TimeoutHttpClient({http.Client? inner}) : _inner = inner ?? http.Client();
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    try {
      final response = await _inner
          .send(request)
          .timeout(AppConfig.networkTimeout);
      return http.StreamedResponse(
        response.stream.timeout(AppConfig.networkTimeout),
        response.statusCode,
        contentLength: response.contentLength,
        request: response.request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );
    } catch (_) {
      // Translate errors at the service boundary, never expose raw errors in UI.
      rethrow;
    }
  }

  @override
  void close() => _inner.close();
}
