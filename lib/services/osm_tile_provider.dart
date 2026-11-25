import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;

import '../core/utils/timeout_http_client.dart';

/// Keep flutter_map's built-in HTTP-aware disk cache, and bound tile requests.
class OsmTileProvider extends NetworkTileProvider {
  factory OsmTileProvider({http.Client? client}) =>
      OsmTileProvider._(client ?? TimeoutHttpClient());

  OsmTileProvider._(this._client)
    : super(httpClient: _client, attemptDecodeOfHttpErrorResponses: false);
  final http.Client _client;

  @override
  Future<void> dispose() async {
    await super.dispose();
    _client.close();
  }
}
