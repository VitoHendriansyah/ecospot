import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/utils/auth_validators.dart';
import '../models/profile.dart';
import '../services/auth_service.dart';
import '../services/google_auth_service.dart';

enum AuthStatus { loading, signedOut, ready, profileError }

class AuthProvider extends ChangeNotifier {
  AuthProvider(this._service, {this.google});
  final AuthService _service;
  final GoogleAccountService? google;
  bool get canSignInWithGoogle =>
      google != null && _service is GoogleTokenAuthService;

  Future<bool> signInWithGoogle() async {
    if (isBusy || !canSignInWithGoogle) return false;
    return _authenticate(() async {
      final token = await google!.idToken();
      if (_disposed) return;
      if (token == null) throw const AuthFailure('Login Google dibatalkan.');
      await (_service as GoogleTokenAuthService).signInWithGoogleToken(token);
    }, null);
  }

  String? get sessionUserId => _service.currentUserId;
  StreamSubscription<String?>? _subscription;
  AuthStatus status = AuthStatus.loading;
  Profile? profile;
  String? error;
  bool isBusy = false;
  bool _disposed = false;
  int _revision = 0;
  Future<void> Function()? beforeSignOut;
  VoidCallback? afterSignOut;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    _subscription ??= _service.userChanges.listen(
      (id) {
        if (isBusy) {
          return;
        } // Commands reconcile the final session below.
        if (id == null) {
          _revision++;
          profile = null;
          status = AuthStatus.signedOut;
          error = null;
          _notify();
        } else if (profile?.id != id || status != AuthStatus.ready) {
          unawaited(reloadProfile());
        }
      },
      onError: (Object failure, StackTrace _) {
        if (isBusy || _disposed) return;
        _revision++;
        final canKeepProfile =
            failure is AuthFailure &&
            failure.isTransient &&
            status == AuthStatus.ready &&
            profile != null &&
            _service.currentUserId == profile!.id;
        if (!canKeepProfile) {
          profile = null;
          status = _service.currentUserId == null
              ? AuthStatus.signedOut
              : AuthStatus.profileError;
        }
        error = 'Sesi belum dapat diperbarui. Periksa koneksi, lalu coba lagi.';
        _notify();
      },
    );
    await reloadProfile();
  }

  Future<void> reloadProfile({bool keepCurrentProfile = false}) async {
    final revision = ++_revision;
    final userId = _service.currentUserId;
    final retainedProfile =
        keepCurrentProfile &&
            status == AuthStatus.ready &&
            profile?.id == userId
        ? profile
        : null;
    if (userId == null) {
      profile = null;
      status = AuthStatus.signedOut;
      _notify();
      return;
    }
    if (!keepCurrentProfile ||
        profile?.id != userId ||
        status != AuthStatus.ready) {
      profile = null;
      status = AuthStatus.loading;
    }
    error = null;
    _notify();
    try {
      final loaded = await _service.loadProfile();
      if (_disposed || revision != _revision) return;
      if (_service.currentUserId != userId || loaded.id != userId) {
        throw const AuthFailure('Sesi berubah. Silakan masuk kembali.');
      }
      profile = loaded;
      status = AuthStatus.ready;
    } catch (failure) {
      if (_disposed || revision != _revision) return;
      if (retainedProfile != null &&
          _service.currentUserId == userId &&
          failure is AuthFailure &&
          failure.isTransient) {
        profile = retainedProfile;
        status = AuthStatus.ready;
      } else {
        profile = null;
        status = _service.currentUserId == null
            ? AuthStatus.signedOut
            : AuthStatus.profileError;
      }
      error = failure is AuthFailure
          ? failure.message
          : 'Profil belum dapat dimuat. Silakan coba lagi.';
    }
    _notify();
  }

  Future<bool> signIn(String email, String password) => _authenticate(
    () => _service.signIn(email: email.trim(), password: password),
    AuthValidators.email(email) ?? AuthValidators.password(password),
  );

  Future<bool> register(String name, String email, String password) =>
      _authenticate(
        () => _service.register(
          name: name.trim(),
          email: email.trim(),
          password: password,
        ),
        AuthValidators.name(name) ??
            AuthValidators.email(email) ??
            AuthValidators.newPassword(password),
      );

  Future<bool> _authenticate(
    Future<void> Function() action,
    String? validation,
  ) async {
    if (isBusy) return false;
    if (validation != null) {
      error = validation;
      _notify();
      return false;
    }
    isBusy = true;
    error = null;
    _notify();
    try {
      await action();
      await reloadProfile();
      return status == AuthStatus.ready;
    } catch (failure) {
      error = failure is AuthFailure
          ? failure.message
          : 'Permintaan belum berhasil. Silakan coba lagi.';
      // A response may fail after the SDK has established a session.
      if (_service.currentUserId != null) {
        status = AuthStatus.profileError;
        profile = null;
      }
      return false;
    } finally {
      isBusy = false;
      _notify();
    }
  }

  Future<void> signOut() async {
    if (isBusy) return;
    isBusy = true;
    error = null;
    _revision++; // Invalidate any profile request that is still in flight.
    _notify();
    try {
      await beforeSignOut?.call();
      await _service.signOut();
    } catch (failure) {
      error = failure is AuthFailure
          ? failure.message
          : 'Keluar belum berhasil. Silakan coba lagi.';
    } finally {
      // SDK may clear the local session even when remote revocation fails.
      if (_service.currentUserId == null) {
        profile = null;
        status = AuthStatus.signedOut;
      }
      isBusy = false;
      afterSignOut?.call();
      _notify();
    }
  }

  void clearError() {
    error = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
