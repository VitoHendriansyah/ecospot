import '../models/profile.dart';

/// Contract lets auth state be tested without widgets accessing Supabase.
abstract interface class AuthService {
  String? get currentUserId;
  Stream<String?> get userChanges;
  Future<void> signIn({required String email, required String password});
  Future<void> register({
    required String name,
    required String email,
    required String password,
  });
  Future<Profile> loadProfile();
  Future<void> signOut();
}

class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.isTransient = false});
  final String message;

  /// A connection failure is not proof that an existing session was revoked.
  final bool isTransient;
}
