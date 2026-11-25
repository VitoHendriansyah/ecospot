import 'package:flutter/foundation.dart';

import 'wilayah_selection.dart';
import '../services/wilayah_service.dart';

import 'package:latlong2/latlong.dart';

import '../models/report.dart';
import '../models/report_submission.dart';
import '../services/image_service.dart';
import '../services/location_service.dart';
import '../services/report_service.dart';
import '../services/report_submission_service.dart';
import '../services/report_interaction_service.dart';
import '../services/draft_store.dart';

class CreateReportProvider extends ChangeNotifier {
  CreateReportProvider({
    required this.authorId,
    required this._service,
    required this._images,
    required this._locations,
    this.interactions,
    this.drafts,
  }) {
    final service = _service;
    if (service is WilayahService) {
      wilayah = WilayahSelection(service as WilayahService)..load();
    }
  }
  WilayahSelection? wilayah;
  final String authorId;
  final ReportSubmissionService _service;
  final ImageService _images;
  final LocationService _locations;
  final ReportInteractionService? interactions;
  final DraftQueue? drafts;
  bool savedAsDraft = false;
  final List<ReportPhoto> _photos = [];
  List<ReportPhoto> get photos => List.unmodifiable(_photos);
  LatLng? position;
  WasteType? wasteType;
  WasteVolume? volume;
  String description = '';
  String? error;
  String? locationMessage;
  String progress = '';
  LocationResult location = const LocationResult();
  bool isLocating = false;
  bool isPicking = false;
  bool isSubmitting = false;
  bool get locked => isSubmitting || isPicking || _attempt != null;
  bool _disposed = false;
  int _selectionRevision = 0;
  ReportSubmission? _attempt;
  Report? _saved;
  Report? supportedReport;
  String? supportMessage;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void selectPosition(LatLng value) {
    if (locked || !validPosition(value)) return;
    _selectionRevision++;
    position = value;
    wilayah?.positionChanged(value);
    locationMessage = null;
    _notify();
  }

  static bool validPosition(LatLng? point) =>
      point != null &&
      point.latitude.isFinite &&
      point.longitude.isFinite &&
      point.latitude.abs() <= 90 &&
      point.longitude.abs() <= 180;

  Future<void> locate({bool requestPermission = false}) async {
    if (isLocating || locked) return;
    final revision = _selectionRevision;
    isLocating = true;
    _notify();
    try {
      final result = await _locations.locate(
        requestPermission: requestPermission,
      );
      if (_disposed) return;
      location = result;
      if (revision == _selectionRevision && !locked) {
        if (result.isDeviceLocation) {
          position = result.position;
          wilayah?.positionChanged(result.position);
        }
        locationMessage = result.isDeviceLocation ? null : 'Lokasi GPS belum tersedia. Ketuk peta atau geser pin untuk memilih titik sampah.';
      }
    } catch (_) {
      if (!_disposed) {
        locationMessage =
            'Lokasi belum ditemukan. Pilih titik langsung pada peta.';
      }
    } finally {
      isLocating = false;
      _notify();
    }
  }

  Future<void> openLocationSettings() async {
    if (!await _locations.openSettings(gps: location.needsGpsSettings)) {
      locationMessage = 'Pengaturan belum dapat dibuka. Anda tetap bisa memilih titik pada peta.';
      _notify();
    }
  }

  Future<void> addPhotos(PhotoSource source) async {
    if (locked || _photos.length >= 3) return;
    isPicking = true;
    error = null;
    _notify();
    try {
      final result = await _images.pick(source, 3 - _photos.length);
      if (!_disposed) _photos.addAll(result.take(3 - _photos.length));
    } catch (failure) {
      error = failure is ImageFailure
          ? failure.message
          : 'Foto belum dapat ditambahkan. Silakan coba lagi.';
    } finally {
      isPicking = false;
      _notify();
    }
  }

  void removePhoto(String id) {
    if (locked) return;
    _photos.removeWhere((photo) => photo.id == id);
    _notify();
  }

  Future<Report?> submit({
    Future<DuplicateChoice?> Function(List<Report>)? chooseDuplicate,
  }) async {
    if (isSubmitting || isPicking) return null;
    if (savedAsDraft) return null;
    if (_saved != null) return _saved;
    if (_attempt == null) {
      error = _photos.isEmpty || _photos.length > 3
          ? 'Tambahkan 1–3 foto titik sampah.'
          : !validPosition(position)
          ? 'Pilih lokasi titik sampah pada peta.'
          : wilayah != null && wilayah!.kelurahanId == null
          ? 'Pilih kelurahan laporan.'
          : wasteType == null
          ? 'Pilih jenis sampah.'
          : volume == null
          ? 'Pilih perkiraan volume sampah.'
          : description.runes.length > 300
          ? 'Deskripsi maksimal 300 karakter.'
          : null;
      if (error != null) {
        _notify();
        return null;
      }
    }
    // Keep the exact same ID/payload after an uncertain network outcome.
    isSubmitting = true;
    error = null;
    supportedReport = null;
    supportMessage = null;
    progress = 'Menyiapkan pengiriman…';
    _notify();
    ReportSubmission? pending = _attempt;
    var duplicateCheckComplete = _attempt != null;
    try {
      if (_attempt == null) {
        final candidate = ReportSubmission(
          id: newReportId(),
          authorId: authorId,
          position: position!,
          wasteType: wasteType!,
          volume: volume!,
          description: description.trim(),
          photos: _photos,
          wilayahId: wilayah?.kelurahanId,
        );
        pending = candidate;
        if (interactions != null) {
          progress = 'Memeriksa laporan dalam 50 meter…';
          _notify();
          final nearby = await interactions!.nearbyReports(candidate.position);
          if (_disposed) return null;
          if (nearby.isNotEmpty) {
            if (chooseDuplicate == null) {
              error =
                  'Ada laporan di dekat sini. Pilih dukung atau tetap kirim.';
              return null;
            }
            final choice = await chooseDuplicate(List.unmodifiable(nearby));
            if (_disposed || choice == null) return null;
            if (choice.reportId != null) {
              if (!nearby.any((r) => r.id == choice.reportId)) {
                throw const InteractionFailure(
                  'Pilih laporan dari daftar terdekat.',
                );
              }
              progress = 'Menyimpan dukungan…';
              pending = null; // A failed support is not a new-report draft.
              _notify();
              final supported = await interactions!.supportReport(
                choice.reportId!,
              );
              if (_disposed) return null;
              supportedReport = supported.report;
              supportMessage = supported.message;
              return null;
            }
          }
        }
        if (_disposed) return null;
        _attempt = candidate;
        duplicateCheckComplete = true;
      }
      final report = await _service.submitReport(
        _attempt!,
        onProgress: (message) {
          progress = message;
          _notify();
        },
      );
      _saved = report;
      return _disposed ? null : report;
    } catch (failure) {
      final networkFailure =
          failure is ReportFailure && failure.isNetworkFailure ||
          failure is InteractionFailure && failure.isNetworkFailure;
      if (networkFailure && pending != null && drafts != null) {
        try {
          progress = 'Menyimpan draf di HP…';
          _notify();
          await drafts!.enqueue(
            pending,
            duplicateCheckComplete: duplicateCheckComplete,
          );
          savedAsDraft = true;
          error = null;
          return null;
        } catch (saveFailure) {
          error = saveFailure is DraftFailure ? saveFailure.message : 'Draf belum tersimpan. Jangan tutup formulir; periksa penyimpanan HP dan coba lagi.';
          return null;
        }
      }
      error = failure is ReportFailure
          ? failure.message
          : failure is InteractionFailure
          ? failure.message
          : 'Laporan belum dapat dikirim. Periksa koneksi, lalu coba lagi.';
      return null;
    } finally {
      isSubmitting = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    wilayah?.dispose();
    super.dispose();
  }
}
