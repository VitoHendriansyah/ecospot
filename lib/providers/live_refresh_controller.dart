import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/realtime_service.dart';

/// One visible screen owns one subscription and one coalesced read queue.
class LiveRefreshController extends ChangeNotifier {
  LiveRefreshController(
    this.service,
    this.request, {
    required this.refresh,
    required this.canRefresh,
  });
  final RealtimeService service;
  final LiveRequest request;
  final Future<void> Function() refresh;
  final bool Function() canRefresh;
  LiveSubscription? _subscription;
  Timer? _readTimer;
  Timer? _retryTimer;
  Timer? _stableTimer;
  bool _active = false;
  bool _disposed = false;
  bool _dirty = false;
  bool _reading = false;
  int _generation = 0;
  int _retry = 0;
  bool connected = false;
  String? message;

  bool _valid(int generation) =>
      !_disposed && _active && _generation == generation;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    if (_active || _disposed) return;
    _active = true;
    _retry = 0;
    _connect();
  }

  void _connect() {
    if (!_active || _disposed) return;
    final generation = ++_generation;
    try {
      final subscription = service.subscribe(
        request,
        onChange: () {
          if (_valid(generation)) invalidate();
        },
        onConnection: (state) {
          if (!_valid(generation)) return;
          if (state == LiveConnection.connected) {
            connected = true;
            message = null;
            // A join may be acknowledged before replication setup fails.
            _stableTimer?.cancel();
            _stableTimer = Timer(const Duration(seconds: 30), () {
              _retry = 0;
            });
            _notify();
            // Re-read after every successful join: recover missed offline events.
            invalidate();
          } else {
            _failed(generation);
          }
        },
      );
      if (_valid(generation)) {
        _subscription = subscription;
      } else {
        unawaited(_cancel(subscription));
      }
    } catch (_) {
      _failed(generation);
    }
  }

  Future<void> _cancel(LiveSubscription subscription) async {
    try {
      await subscription.cancel();
    } catch (_) {
      /* Already offline/closed. */
    }
  }

  void _failed(int generation) {
    if (!_valid(generation)) return;
    _generation++;
    connected = false;
    message = 'Pembaruan langsung terputus. Menyambung ulang; muat ulang manual tetap tersedia.';
    final old = _subscription;
    _subscription = null;
    if (old != null) unawaited(_cancel(old));
    _readTimer?.cancel();
    _stableTimer?.cancel();
    _notify();
    const delays = [1, 2, 4, 8, 16, 30];
    final delay = delays[_retry.clamp(0, delays.length - 1)];
    _retry++;
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: delay), _connect);
  }

  void invalidate() {
    if (!_active || _disposed) return;
    _dirty = true;
    _readTimer?.cancel();
    _readTimer = Timer(const Duration(milliseconds: 250), _read);
  }

  Future<void> _read() async {
    if (!_active || _disposed || !_dirty || _reading) return;
    if (!canRefresh()) {
      _readTimer = Timer(const Duration(milliseconds: 250), _read);
      return;
    }
    _reading = true;
    _dirty = false;
    try {
      await refresh();
      if (connected && message != null && !_disposed) {
        message = null;
        _notify();
      }
    } catch (_) {
      if (!_disposed && _active) {
        message = 'Perubahan belum dapat dimuat. Silakan muat ulang manual.';
        _notify();
      }
    } finally {
      _reading = false;
      if (_active && !_disposed && _dirty) invalidate();
    }
  }

  void stop() {
    _active = false;
    _generation++;
    connected = false;
    _dirty = false;
    _readTimer?.cancel();
    _retryTimer?.cancel();
    _stableTimer?.cancel();
    final old = _subscription;
    _subscription = null;
    if (old != null) unawaited(_cancel(old));
  }

  @override
  void dispose() {
    stop();
    _disposed = true;
    super.dispose();
  }
}
