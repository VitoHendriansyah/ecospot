import 'package:flutter/foundation.dart';

import '../services/supabase_service.dart';

class ConnectionProvider extends ChangeNotifier {
  ConnectionProvider(this._service, {String? startupError})
    : message =
          startupError ??
          (_service == null
              ? 'Konfigurasi Supabase belum tersedia. Jalankan aplikasi dengan '
                    'SUPABASE_URL dan SUPABASE_ANON_KEY melalui --dart-define.'
              : 'Aplikasi siap. Uji koneksi untuk menghubungi Supabase.');
  final SupabaseService? _service;
  bool isLoading = false;
  bool isConnected = false;
  bool _disposed = false;
  String message;
  bool get canCheck => _service != null && !isLoading;

  Future<void> checkConnection() async {
    if (!canCheck) return;
    isLoading = true;
    isConnected = false;
    message = 'Menghubungi Supabase…';
    notifyListeners();
    try {
      await _service!.checkConnection();
      isConnected = true;
      message = 'Berhasil terhubung ke Supabase.';
    } on ConnectionFailure catch (error) {
      message = error.message;
    } catch (_) {
      message = 'Koneksi belum berhasil. Silakan coba lagi.';
    } finally {
      isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
