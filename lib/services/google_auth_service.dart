import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';

import '../core/constants/app_config.dart';
import 'auth_service.dart';

abstract interface class GoogleTokenAuthService {
  Future<void> signInWithGoogleToken(String idToken);
}

abstract interface class GoogleAccountService {
  Future<String?> idToken();
}

class GoogleAuthService implements GoogleAccountService {
  GoogleAuthService({
    this.serverClientId = const String.fromEnvironment('GOOGLE_WEB_CLIENT_ID'),
  });
  final String serverClientId;
  Future<void>? _initialization;
  @override
  Future<String?> idToken() async {
    try {
      final google = GoogleSignIn.instance;
      await (_initialization ??= google.initialize(
        serverClientId: serverClientId.trim().isEmpty
            ? null
            : serverClientId.trim(),
      )).timeout(AppConfig.networkTimeout);
      if (!google.supportsAuthenticate()) {
        throw const AuthFailure('Login Google tersedia di aplikasi Android.');
      }
      // Allow time for the user to choose an account, with a finite deadline.
      final account = await google.authenticate().timeout(
        const Duration(minutes: 2),
      );
      final token = account.authentication.idToken;
      if (token == null || token.isEmpty) {
        throw const AuthFailure(
          'Token Google belum tersedia. Periksa konfigurasi login atau hubungi pengelola.',
        );
      }
      return token;
    } on GoogleSignInException catch (failure) {
      if (failure.code == GoogleSignInExceptionCode.canceled) return null;
      throw const AuthFailure(
        'Login Google belum berhasil. Periksa internet dan konfigurasi Google, lalu coba lagi.',
      );
    } on TimeoutException {
      throw const AuthFailure(
        'Login Google terlalu lama. Silakan coba lagi.',
        isTransient: true,
      );
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthFailure(
        'Login Google belum tersedia. Periksa konfigurasi atau hubungi pengelola.',
      );
    }
  }
}
