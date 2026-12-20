import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/constants/app_config.dart';
import '../models/region_recap.dart';
import '../models/report.dart';
import '../models/report_detail.dart';
import '../models/routing_log.dart';
import '../models/status_log.dart';
import 'region_recap_service.dart';
import 'report_read_service.dart';
import 'report_service.dart';

class GuestDetail {
  const GuestDetail(this.detail, this.comments);
  final ReportDetail detail;
  final List<({String text, DateTime date})> comments;

  factory GuestDetail.fromJson(Map<String, dynamic> data) {
    Iterable<Map<String, dynamic>> rows(String key) =>
        (data[key] as List).map((row) => Map<String, dynamic>.from(row as Map));
    return GuestDetail(
      ReportDetail(
        report: Report.fromJson(
          Map<String, dynamic>.from(data['report'] as Map),
        ),
        photos: rows('photos')
            .map(
              (row) => ReportPhotoInfo(
                id: row['id'] as String,
                url: row['id'] as String,
                type: ReportPhotoType.values.byName(row['tipe'] as String),
              ),
            )
            .toList(),
        logs: rows('logs').map(StatusLog.fromJson).toList(),
        routingLogs: rows('routing').map(RoutingLog.fromJson).toList(),
      ),
      rows('comments')
          .map(
            (row) => (
              text: row['isi'] as String,
              date: DateTime.parse(row['created_at'] as String),
            ),
          )
          .toList(),
    );
  }
}

abstract interface class GuestService
    implements
        ReportService,
        RadiusReportService,
        ReportReadService,
        RegionRecapService {
  Future<GuestDetail> loadGuestDetail(String id);
}

class SupabaseGuestService implements GuestService {
  SupabaseGuestService(this._client, this._http, this._config);
  final SupabaseClient _client;
  final http.Client _http;
  final AppConfig _config;

  Future<T> _request<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(AppConfig.networkTimeout);
    } on ReportFailure {
      rethrow;
    } catch (_) {
      throw const ReportFailure(
        'Data publik belum dapat dimuat. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  Future<List<Report>> _mapReports({LatLng? center, int? radius}) =>
      _request(() async {
        final reports = <Report>[];
        const size = 200;
        for (var offset = 0; ; offset += size) {
          final page =
              await _client
                      .rpc(
                        'guest_map_reports',
                        params: {
                          'p_offset': offset,
                          'p_lat': center?.latitude,
                          'p_lng': center?.longitude,
                          'p_radius': radius,
                        },
                      )
                      .timeout(AppConfig.networkTimeout)
                  as List;
          reports.addAll(
            page.map(
              (row) => Report.fromJson(Map<String, dynamic>.from(row as Map)),
            ),
          );
          if (page.length < size) return reports;
        }
      });

  @override
  Future<List<Report>> loadMapReports() => _mapReports();

  @override
  Future<List<Report>> loadNearbyMapReports(LatLng center, int radiusMeters) =>
      _mapReports(center: center, radius: radiusMeters);

  @override
  Future<GuestDetail> loadGuestDetail(String id) => _request(() async {
    final data = await _client.rpc(
      'guest_report_detail',
      params: {'p_report_id': id},
    );
    if (data == null) {
      throw const ReportFailure(
        'Laporan tidak ditemukan atau tidak tersedia untuk publik.',
      );
    }
    return GuestDetail.fromJson(Map<String, dynamic>.from(data as Map));
  });

  @override
  Future<ReportDetail> loadReportDetail(String reportId) async =>
      (await loadGuestDetail(reportId)).detail;

  @override
  Future<List<Report>> loadMyReports() async => const [];

  @override
  Future<Uint8List?> loadPreviewPhoto(String reportId) async {
    final detail = await loadReportDetail(reportId);
    final photo = detail.photos
        .where((p) => p.type == ReportPhotoType.sebelum)
        .firstOrNull;
    return photo == null ? null : loadReportPhoto(photo.id);
  }

  @override
  Future<Uint8List> loadReportPhoto(String url) => _request(() async {
    final endpoint = Uri.parse(_config.url)
        .resolve('/functions/v1/guest-photo')
        .replace(queryParameters: {'id': url});
    final result = await _http.get(
      endpoint,
      headers: {'apikey': _config.anonKey},
    );
    if (result.statusCode != 200 || result.bodyBytes.isEmpty) {
      throw const ReportFailure('Foto belum dapat dimuat.');
    }
    return result.bodyBytes;
  });

  @override
  Future<RegionRecap> loadRegionRecap({
    String? wilayahId,
    String? groupLevel,
    RecapPeriod period = RecapPeriod.all,
    int? year,
  }) => _request(() async {
    final result = await _client.rpc(
      'guest_region_recap',
      params: {
        'p_wilayah_id': wilayahId,
        'p_level': groupLevel,
        'p_period': period.databaseValue,
        'p_year': year,
      },
    );
    return RegionRecap.fromJson(Map<String, dynamic>.from(result as Map));
  });
}
