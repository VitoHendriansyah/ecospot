import 'package:flutter/foundation.dart';

import '../models/region_recap.dart';
import '../services/admin_service.dart';
import '../services/region_recap_service.dart';
import '../services/report_export_service.dart';

/// Filters are requests to the server. Only its returned scope, year choices and
/// period bounds are used to describe a successful result.
class RegionRecapProvider extends ChangeNotifier {
  RegionRecapProvider(this._service);
  final RegionRecapService _service;
  RegionRecap? data;
  bool isLoading = false;
  bool isExporting = false;
  String? error;
  String? _wilayahId;
  String? _groupLevel;
  RecapPeriod period = RecapPeriod.all;
  int? year;
  int _request = 0;
  bool _disposed = false;

  Future<void> refresh() async {
    if (_disposed || isExporting) return;
    final request = ++_request;
    final wilayah = _wilayahId;
    final level = _groupLevel;
    final requestedPeriod = period;
    final requestedYear = requestedPeriod == RecapPeriod.year ? year : null;
    isLoading = true;
    data = null;
    error = null;
    notifyListeners();
    try {
      final result = await _service.loadRegionRecap(
        wilayahId: wilayah,
        groupLevel: level,
        period: requestedPeriod,
        year: requestedYear,
      );
      if (_disposed || request != _request) return;
      data = result;
      _wilayahId = result.selected.id;
      _groupLevel = result.groupLevel;
      period = result.period;
      year = result.selectedYear;
    } catch (failure) {
      if (_disposed || request != _request) return;
      data = null;
      error = failure is AdminFailure
          ? failure.message
          : 'Rekap wilayah belum dapat dimuat. Periksa koneksi lalu coba lagi.';
    } finally {
      if (!_disposed && request == _request) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> selectRegion(String id) async {
    final current = data;
    if (current == null) return;
    if (isExporting) return;
    final options = current.regions.where(
      (region) => region.id == id && region.level == current.groupLevel,
    );
    if (options.isEmpty || id == _wilayahId) return;
    final selected = options.first;
    _wilayahId = selected.id;
    const levels = ['kota', 'kecamatan', 'kelurahan'];
    if (levels.indexOf(_groupLevel ?? '') < levels.indexOf(selected.level)) {
      _groupLevel = selected.level;
    }
    year = null;
    await refresh();
  }

  Future<void> selectLevel(String level) async {
    final current = data;
    if (current == null || level == _groupLevel || isExporting) return;
    const levels = ['kota', 'kecamatan', 'kelurahan'];
    if (!levels.contains(level) ||
        levels.indexOf(level) < levels.indexOf(current.scope.level)) {
      return;
    }
    final options = current.regions
        .where((region) => region.level == level)
        .toList();
    if (options.isEmpty) return;
    RegionOption? ancestor;
    String? parent = current.selected.id;
    final visited = <String>{};
    while (parent != null && visited.add(parent)) {
      final node = current.regions
          .where((region) => region.id == parent)
          .firstOrNull;
      if (node?.level == level) {
        ancestor = node;
        break;
      }
      parent = node?.parentId;
    }
    _wilayahId = (ancestor ?? options.first).id;
    _groupLevel = level;
    year = null;
    await refresh();
  }

  Future<void> selectPeriod(RecapPeriod value) async {
    if (period == value || _disposed || isExporting) return;
    period = value;
    await refresh();
  }

  Future<void> selectYear(int value) async {
    if (data == null ||
        isExporting ||
        period != RecapPeriod.year ||
        !data!.years.contains(value) ||
        year == value) {
      return;
    }
    year = value;
    await refresh();
  }

  Future<void> export(
    CsvShareService share, {
    bool Function()? canShare,
  }) async {
    final selection = data;
    final service = _service;
    if (_disposed ||
        isLoading ||
        isExporting ||
        selection == null ||
        selection.total == 0 ||
        service is! RegionRecapExportService) {
      return;
    }
    isExporting = true;
    error = null;
    notifyListeners();
    try {
      final file = await (service as RegionRecapExportService)
          .loadRegionRecapExport(selection);
      if (_disposed || canShare?.call() == false) return;
      await share.share(file.bytes, file.filename);
    } catch (failure) {
      if (!_disposed) {
        error = failure is AdminFailure
            ? failure.message
            : 'CSV rekap belum dapat dibuat. Silakan coba lagi.';
      }
    } finally {
      isExporting = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    super.dispose();
  }
}
