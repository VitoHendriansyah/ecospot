import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/push_notice.dart';
import '../services/notification_service.dart';
import 'auth_provider.dart';

class NotificationProvider extends ChangeNotifier {
  NotificationProvider(this._push, this._tokens, this._auth) {
    _auth.beforeSignOut = beforeLogout;
    _auth.afterSignOut = afterLogout;
    _auth.addListener(_authChanged);
    _subscriptions.addAll([
      _push.tokenChanges.listen(_tokenChanged, onError: _streamError),
      _push.foregroundMessages.listen(_foreground, onError: _streamError),
      _push.openedMessages.listen(open, onError: _streamError),
    ]);
    unawaited(_readInitial());
    _authChanged();
  }
  final PushService _push;
  final NotificationTokenService _tokens;
  final AuthProvider _auth;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Set<String> _opened = {};
  Future<void> _queue = Future.value();
  String? _userId;
  bool _paused = false;
  bool _disposed = false;
  int _revision = 0;
  bool isBusy = false;
  String message = 'Menyiapkan notifikasi…';
  PushNotice? pendingOpen;
  PushNotice? foreground;
  bool get available => _push.available;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _streamError(Object error, StackTrace stack) {
    message = 'Notifikasi belum dapat diperbarui. Coba lagi di Profil.';
    _notify();
  }

  Future<void> _readInitial() async {
    try {
      final notice = await _push.initialMessage();
      if (!_disposed && notice != null) open(notice);
    } catch (error) {
      _streamError(error, StackTrace.current);
    }
  }

  void _authChanged() {
    if (_disposed || _paused || _auth.isBusy) return;
    final id = _auth.status == AuthStatus.ready ? _auth.profile?.id : null;
    if (id == _userId) return;
    _revision++;
    _userId = id;
    foreground = null;
    if (id != null && pendingOpen?.recipientId != id) pendingOpen = null;
    if (id != null) unawaited(enable());
    _notify();
  }

  bool _current(String id, int revision) =>
      !_disposed &&
      !_paused &&
      revision == _revision &&
      _userId == id &&
      _auth.profile?.id == id;

  Future<void> _serial(Future<void> Function() action) {
    final next = _queue.then((_) => action());
    // A failed write must not poison later token refreshes or logout.
    _queue = next.then<void>((_) {}, onError: (Object _, StackTrace stack) {});
    return next;
  }

  Future<void> enable() async {
    final id = _userId;
    if (id == null || isBusy || _paused) return;
    if (!available) {
      message = 'Notifikasi belum dikonfigurasi untuk aplikasi ini.';
      _notify();
      return;
    }
    final revision = _revision;
    isBusy = true;
    _notify();
    try {
      await _serial(() async {
        if (!_current(id, revision)) return;
        final allowed = await _push.requestPermission();
        if (!_current(id, revision)) return;
        if (!allowed) {
          message = 'Izin notifikasi belum diberikan. Aktifkan di pengaturan HP, lalu coba lagi.';
          return;
        }
        final token = await _push.getToken();
        if (!_current(id, revision)) return;
        if (token == null || token.isEmpty) {
          throw const NotificationFailure(
            'Token notifikasi belum tersedia. Coba lagi.',
          );
        }
        await _tokens.saveNotificationToken(id, token);
        if (_current(id, revision)) {
          message = 'Notifikasi aktif untuk akun ini.';
        }
      });
    } catch (_) {
      if (_current(id, revision)) {
        message = 'Notifikasi belum aktif. Periksa internet, lalu coba lagi.';
      }
    } finally {
      isBusy = false;
      _notify();
      // A different account may have signed in while the old request finished.
      if (!_disposed && !_paused && _userId != null && _userId != id) {
        unawaited(enable());
      }
    }
  }

  void _tokenChanged(String token) {
    final id = _userId;
    final revision = _revision;
    if (id == null || _paused || token.isEmpty) return;
    unawaited(_saveRefreshed(id, revision, token));
  }

  Future<void> _saveRefreshed(String id, int revision, String token) async {
    try {
      await _serial(() async {
        if (_current(id, revision)) {
          await _tokens.saveNotificationToken(id, token);
        }
      });
    } catch (error) {
      if (_current(id, revision)) _streamError(error, StackTrace.current);
    }
  }

  /// Wait for writes before Supabase clears the token and signs out.
  Future<void> beforeLogout() async {
    _paused = true;
    _revision++;
    pendingOpen = null;
    foreground = null;
    _notify();
    await _queue;
  }

  void afterLogout() {
    _paused = false;
    _userId = null;
    _authChanged();
  }

  void _foreground(PushNotice notice) {
    if (!_paused &&
        _auth.status == AuthStatus.ready &&
        notice.recipientId == _auth.profile?.id) {
      foreground = notice;
      _notify();
    }
  }

  void dismissForeground() {
    foreground = null;
  }

  void open(PushNotice notice) {
    if (_disposed || _paused || _opened.contains(notice.id)) return;
    final id = _auth.profile?.id;
    if (id != null && id != notice.recipientId) return;
    pendingOpen = notice;
    _notify();
  }

  PushNotice? takeOpen() {
    final notice = pendingOpen;
    if (_paused ||
        _auth.isBusy ||
        _auth.status != AuthStatus.ready ||
        notice?.recipientId != _auth.profile?.id) {
      return null;
    }
    pendingOpen = null;
    if (notice != null) _opened.add(notice.id);
    // Bound memory use during a long session.
    if (_opened.length > 100) _opened.remove(_opened.first);
    return notice;
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    _auth.removeListener(_authChanged);
    _auth.beforeSignOut = null;
    _auth.afterSignOut = null;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
