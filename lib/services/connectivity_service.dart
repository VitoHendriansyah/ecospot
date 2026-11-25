import 'package:connectivity_plus/connectivity_plus.dart';

abstract interface class NetworkMonitor {
  Future<bool> hasNetwork();
  Stream<bool> get changes;
}

class ConnectivityService implements NetworkMonitor {
  ConnectivityService({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();
  final Connectivity _connectivity;
  bool _available(List<ConnectivityResult> results) =>
      results.any((value) => value != ConnectivityResult.none);
  @override
  Future<bool> hasNetwork() async {
    try {
      return _available(await _connectivity.checkConnectivity());
    } catch (_) {
      return true;
    } // Actual HTTP still decides success/failure.
  }

  @override
  Stream<bool> get changes =>
      _connectivity.onConnectivityChanged.map(_available);
}
