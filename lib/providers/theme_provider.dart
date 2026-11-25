import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide preference. Load before runApp so the first Flutter frame is correct.
class ThemeProvider extends ChangeNotifier {
  ThemeProvider({SharedPreferences? preferences}) : _preferences = preferences {
    _mode = switch (preferences?.getString(preferenceKey)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  static const preferenceKey = 'ecospot.theme_mode';
  final SharedPreferences? _preferences;
  late ThemeMode _mode;
  ThemeMode get mode => _mode;
  bool isSaving = false;
  String? error;
  bool _disposed = false;

  static Future<ThemeProvider> load() async {
    try {
      return ThemeProvider(preferences: await SharedPreferences.getInstance());
    } catch (_) {
      return ThemeProvider()
        ..error =
            'Pengaturan tema belum dapat dimuat. Coba buka ulang aplikasi.';
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_disposed || isSaving || mode == _mode) return;
    isSaving = true;
    error = null;
    notifyListeners();
    try {
      final saved = await _preferences?.setString(preferenceKey, mode.name);
      if (_preferences == null || saved != true) {
        throw StateError('Theme preference was not saved');
      }
      if (!_disposed) _mode = mode;
    } catch (_) {
      if (!_disposed) {
        error = 'Tema belum dapat disimpan. Silakan coba lagi.';
      }
    } finally {
      isSaving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
