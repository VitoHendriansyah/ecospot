import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/wilayah.dart';
import '../services/wilayah_service.dart';

class WilayahSelection extends ChangeNotifier {
  WilayahSelection(this.service);
  final WilayahService service;
  List<Wilayah> items = [];
  String? kecamatanId;
  String? kelurahanId;
  String? message;
  bool loading = false;
  bool locating = false;
  bool _disposed = false;
  int _revision = 0;
  Timer? _timer;
  Future<void>? _loading;
  List<Wilayah> get kecamatan =>
      items.where((w) => w.level == 'kecamatan').toList();
  List<Wilayah> get kelurahan => items
      .where((w) => w.level == 'kelurahan' && w.parentId == kecamatanId)
      .toList();
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() => _loading ??= _load();
  Future<void> _load() async {
    loading = true;
    _notify();
    try {
      final result = await service.loadWilayah();
      if (_disposed) return;
      items = result;
      message = result.isEmpty
          ? 'Data wilayah belum tersedia. Hubungi admin.'
          : null;
    } catch (_) {
      if (!_disposed) {
        message = 'Daftar wilayah belum dapat dimuat. Coba lagi saat online.';
      }
    } finally {
      loading = false;
      _loading = null;
      _notify();
    }
  }

  void positionChanged(LatLng point) {
    _timer?.cancel();
    final revision = ++_revision;
    kecamatanId = null;
    kelurahanId = null;
    locating = true;
    message = null;
    _notify();
    _timer = Timer(const Duration(milliseconds: 450), () async {
      try {
        if (items.isEmpty) await load();
        if (_disposed || revision != _revision) return;
        if (items.isEmpty) {
          message = 'Data wilayah belum tersedia. Muat ulang saat online atau hubungi admin.';
          return;
        }
        final ids = await service.findWilayah(point);
        if (_disposed || revision != _revision) return;
        final matches = items
            .where((w) => ids.contains(w.id) && w.level == 'kelurahan')
            .toList();
        if (matches.length == 1) {
          kelurahanId = matches.single.id;
          kecamatanId = matches.single.parentId;
          message = 'Wilayah diisi dari titik peta. Anda dapat mengoreksinya.';
        } else {
          message = matches.isEmpty
              ? 'Wilayah belum ditemukan (di luar poligon). Pilih kecamatan dan kelurahan secara manual.'
              : 'Titik berada di perbatasan beberapa kelurahan. Pilih wilayah secara manual.';
        }
      } catch (_) {
        if (!_disposed && revision == _revision) message = 'Wilayah belum dapat diperiksa. Pilih manual atau coba lagi saat online.';
      } finally {
        if (!_disposed && revision == _revision) {
          locating = false;
          _notify();
        }
      }
    });
  }

  void selectKecamatan(String? id) {
    _cancelLookup();
    kecamatanId = id;
    kelurahanId = null;
    _notify();
  }

  void selectKelurahan(String? id) {
    _cancelLookup();
    kelurahanId = id;
    _notify();
  }

  void _cancelLookup() {
    _timer?.cancel();
    _revision++;
    locating = false;
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelLookup();
    super.dispose();
  }
}
