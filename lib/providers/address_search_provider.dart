import 'package:flutter/foundation.dart';

import '../models/address_result.dart';
import '../services/nominatim_service.dart';

class AddressSearchProvider extends ChangeNotifier {
  AddressSearchProvider(this._service);
  final NominatimService _service;
  String query = '';
  List<AddressResult> results = const [];
  AddressResult? selected;
  String? error;
  bool isSearching = false;
  bool searched = false;
  bool _disposed = false;
  int _revision = 0;

  void setQuery(String text) {
    if (_disposed) return;
    _revision++;
    query = text;
    results = const [];
    error = null;
    searched = false;
    notifyListeners();
  }

  void clear() {
    selected = null;
    setQuery('');
  }

  Future<void> search() async {
    if (isSearching || _disposed) return;
    if (query.trim().isEmpty) {
      error = 'Masukkan alamat atau nama tempat.';
      notifyListeners();
      return;
    }
    final revision = _revision;
    isSearching = true;
    error = null;
    results = const [];
    notifyListeners();
    try {
      final value = await _service.search(query);
      if (_disposed || revision != _revision) return;
      results = value;
      searched = true;
    } catch (failure) {
      if (_disposed || revision != _revision) return;
      error = failure is NominatimFailure
          ? failure.message
          : 'Pencarian belum berhasil. Silakan coba lagi.';
    } finally {
      isSearching = false;
      if (!_disposed) notifyListeners();
    }
  }

  void select(AddressResult address) {
    if (_disposed) return;
    _revision++;
    selected = address;
    results = const [];
    searched = false;
    error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    super.dispose();
  }
}
