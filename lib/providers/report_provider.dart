import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/report.dart';
import '../models/report_submission.dart';
import '../services/report_service.dart';

class ReportProvider extends ChangeNotifier {
  ReportProvider(this.service);
  final ReportService service;
  RadiusReportService? get _radiusService =>
      service is RadiusReportService ? service as RadiusReportService : null;
  int? _radiusKm;
  LatLng? _radiusCenter;
  String? radiusCenterLabel;
  Set<String>? _radiusIds;
  int _radiusRevision = 0;
  bool isRadiusLoading = false;
  String? radiusError;
  int? get selectedRadiusKm => _radiusKm;
  LatLng? get radiusCenter => _radiusCenter;
  bool get canFilterRadius => _radiusCenter != null && _radiusService != null;
  String get radiusUnavailableMessage => _radiusCenter == null
      ? 'Radius belum tersedia. Aktifkan lokasi melalui Lokasi saya atau pilih hasil pencarian alamat.'
      : 'Layanan radius belum tersedia. Silakan coba lagi nanti.';

  void updateRadiusCenter(LatLng? center, {String? label}) {
    if (_disposed) return;
    if (center != null &&
        (!center.latitude.isFinite ||
            !center.longitude.isFinite ||
            center.latitude.abs() > 90 ||
            center.longitude.abs() > 180)) {
      center = null;
    }
    if (_radiusCenter?.latitude == center?.latitude &&
        _radiusCenter?.longitude == center?.longitude &&
        radiusCenterLabel == label) {
      return;
    }
    _radiusCenter = center;
    radiusCenterLabel = label;
    _invalidateRadius();
    notifyListeners();
    if (_radiusKm != null) unawaited(refreshRadius());
  }

  void _invalidateRadius() {
    _radiusRevision++;
    _radiusIds = null;
    isRadiusLoading = false;
    radiusError = null;
  }

  void setRadius(int? kilometers) {
    if (_disposed || kilometers == _radiusKm) return;
    if (kilometers != null && !const {1, 3, 5}.contains(kilometers)) return;
    _radiusKm = kilometers;
    _invalidateRadius();
    notifyListeners();
    if (kilometers != null) unawaited(refreshRadius());
  }

  Future<void> refreshRadius() async {
    if (_disposed || _radiusKm == null) return;
    final revision = ++_radiusRevision;
    final center = _radiusCenter;
    final radiusService = _radiusService;
    _radiusIds = null;
    radiusError = null;
    if (center == null || radiusService == null) {
      isRadiusLoading = false;
      radiusError = radiusUnavailableMessage;
      notifyListeners();
      return;
    }
    isRadiusLoading = true;
    notifyListeners();
    try {
      final result = await radiusService.loadNearbyMapReports(
        center,
        _radiusKm! * 1000,
      );
      if (_disposed || revision != _radiusRevision) return;
      final visible = result
          .where((r) => r.status != ReportStatus.ditolak)
          .toList();
      _radiusIds = visible.map((r) => r.id).toSet();
      // Merge current server rows, including reports created since global refresh.
      _revision++;
      reports = List.unmodifiable([
        ...reports.where((r) => !_radiusIds!.contains(r.id)),
        ...visible,
      ]);
    } catch (failure) {
      if (_disposed || revision != _radiusRevision) return;
      radiusError = failure is ReportFailure
          ? failure.message
          : 'Laporan dalam radius belum dapat dimuat. Silakan coba lagi.';
    } finally {
      if (!_disposed && revision == _radiusRevision) {
        isRadiusLoading = false;
        notifyListeners();
      }
    }
  }

  List<Report> reports = const [];
  bool isLoading = false;
  bool initialized = false;
  String? error;
  bool _disposed = false;
  int _revision = 0;
  Set<ReportStatus> _statuses = {};
  Set<WasteType> _wasteTypes = {};
  Set<ReportStatus> get selectedStatuses => Set.unmodifiable(_statuses);
  Set<WasteType> get selectedWasteTypes => Set.unmodifiable(_wasteTypes);
  bool get hasFilters =>
      _statuses.isNotEmpty || _wasteTypes.isNotEmpty || _radiusKm != null;
  int get filterCount =>
      _statuses.length + _wasteTypes.length + (_radiusKm == null ? 0 : 1);
  List<Report> get filteredReports => List.unmodifiable(
    reports.where(
      (report) =>
          report.status != ReportStatus.ditolak &&
          (_radiusKm == null || (_radiusIds?.contains(report.id) ?? false)) &&
          (_statuses.isEmpty || _statuses.contains(report.status)) &&
          (_wasteTypes.isEmpty ||
              _wasteTypes.any(
                (type) => type.databaseValue == report.wasteType,
              )),
    ),
  );

  void setFilters({
    required Set<ReportStatus> statuses,
    required Set<WasteType> wasteTypes,
  }) {
    if (_disposed) return;
    _statuses = {...statuses}..remove(ReportStatus.ditolak);
    _wasteTypes = {...wasteTypes};
    notifyListeners();
  }

  void clearFilters() {
    if (_disposed) return;
    _statuses = {};
    _wasteTypes = {};
    _radiusKm = null;
    _invalidateRadius();
    notifyListeners();
  }

  void addCreated(Report report) {
    applyUpdated(report);
  }

  void applyUpdated(Report report) {
    if (_disposed) return;
    _revision++;
    reports = List.unmodifiable([
      ...reports.where((existing) => existing.id != report.id),
      if (report.status != ReportStatus.ditolak) report,
    ]);
    if (_radiusKm != null) {
      _invalidateRadius();
      unawaited(refreshRadius());
    }
    notifyListeners();
  }

  Future<void> refresh() async {
    if (isLoading || _disposed) return;
    final revision = _revision;
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final result = await service.loadMapReports();
      if (_disposed || revision != _revision) return;
      // Defence in depth even when the authenticated service is replaced in tests.
      reports = List.unmodifiable(
        result.where((r) => r.status != ReportStatus.ditolak),
      );
    } catch (failure) {
      if (_disposed) return;
      error = failure is ReportFailure
          ? failure.message
          : 'Laporan belum dapat dimuat. Silakan coba lagi.';
    } finally {
      initialized = true;
      isLoading = false;
      if (!_disposed) notifyListeners();
    }
    if (!_disposed && _radiusKm != null) await refreshRadius();
  }

  @override
  void dispose() {
    _disposed = true;
    _radiusRevision++;
    super.dispose();
  }
}

class ReportPreviewProvider extends ChangeNotifier {
  ReportPreviewProvider(this._service, this._reportId);
  final ReportService _service;
  final String _reportId;
  Uint8List? photo;
  bool isLoading = true;
  String? error;
  bool _disposed = false;

  Future<void> load() async {
    try {
      final loaded = await _service.loadPreviewPhoto(_reportId);
      if (_disposed) return;
      photo = loaded;
    } catch (failure) {
      if (_disposed) return;
      error = failure is ReportFailure
          ? failure.message
          : 'Foto belum dapat dimuat.';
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
