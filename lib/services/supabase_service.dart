import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:latlong2/latlong.dart';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_config.dart';
import '../models/profile.dart';
import '../models/report.dart';
import '../models/report_submission.dart';
import '../models/report_detail.dart';
import '../models/status_log.dart';
import 'report_read_service.dart';
import 'guest_service.dart';
import 'report_submission_service.dart';
import 'report_service.dart';
import 'auth_service.dart';
import 'notification_service.dart';
import 'admin_service.dart';
import 'officer_service.dart';
import 'report_interaction_service.dart';
import '../models/comment.dart';
import '../models/admin_report.dart';
import '../models/admin_summary.dart';
import 'admin_overview_service.dart';
import 'google_auth_service.dart';
import '../models/reporter_stats.dart';
import 'reporter_stats_service.dart';
import 'realtime_service.dart';
import 'wilayah_service.dart';
import 'scoped_workflow_service.dart';
import 'scoped_messages.dart';
import '../models/routing_log.dart';
import '../models/report_progress.dart';
import '../models/region_recap.dart';
import 'region_recap_service.dart';
import 'report_export_service.dart';
import '../models/wilayah.dart';

class SupabaseService
    implements
        WilayahService,
        ScopedWorkflowService,
        ReportHistoryReadService,
        RegionRecapService,
        RegionRecapExportService,
        AuthService,
        GoogleTokenAuthService,
        ReporterStatsService,
        AdminOverviewService,
        ReportService,
        RadiusReportService,
        ReportSubmissionService,
        ReportReadService,
        AdminService,
        OfficerService,
        ReportInteractionService,
        NotificationTokenService {
  SupabaseService({
    required this._config,
    required this._httpClient,
    this._client,
    this._clearNotificationTokenOnLogout,
  });

  late final GuestService? guestService = _client == null
      ? null
      : SupabaseGuestService(_client, _httpClient, _config);

  final AppConfig _config;
  final http.Client _httpClient;
  final SupabaseClient? _client;
  // Web never registers FCM; its logout must preserve the Android token.
  final bool? _clearNotificationTokenOnLogout;
  late final RealtimeService? realtimeService = _client == null
      ? null
      : SupabaseRealtimeService(_client);
  bool get clearNotificationTokenOnLogout =>
      _clearNotificationTokenOnLogout ?? !kIsWeb;
  SupabaseClient get _authClient =>
      _client ??
      (throw const AuthFailure('Supabase belum siap. Buka ulang aplikasi.'));

  @override
  String? get currentUserId => _authClient.auth.currentSession?.user.id;

  Future<T> _scopedRequest<T>(Future<T> Function() action) async {
    final viewer = currentUserId;
    if (viewer == null) {
      throw const AdminFailure('Sesi berakhir. Masuk kembali.');
    }
    try {
      final result = await action().timeout(AppConfig.networkTimeout);
      if (currentUserId != viewer) {
        throw const AdminFailure('Sesi berubah. Muat ulang halaman.');
      }
      return result;
    } on AdminFailure {
      rethrow;
    } on PostgrestException catch (failure) {
      throw AdminFailure(
        failure.code == 'P0001' && scopedRuleMessages.contains(failure.message)
            ? failure.message
            : 'Akses ditolak atau data wilayah belum siap. Periksa peran/cakupan lalu muat ulang.',
      );
    } catch (_) {
      throw const AdminFailure(
        'Koneksi terganggu. Muat ulang untuk memeriksa hasil tindakan sebelum mencoba lagi.',
      );
    }
  }

  @override
  Future<List<AdminReport>> loadReviewQueue() => _scopedRequest(() async {
    final result = <AdminReport>[];
    for (var offset = 0; ; offset += 200) {
      final rows = await _authClient
          .from('reports')
          .select('$_detailColumns,photos:report_photos(id,url,tipe)')
          .eq('status', 'baru')
          .order('created_at')
          .order('id')
          .range(offset, offset + 199);
      result.addAll(rows.map(AdminReport.fromJson));
      if (rows.length < 200) return result;
    }
  });

  @override
  Future<void> reviewReport(
    Report report, {
    required bool reject,
    String? reason,
  }) => _scopedRequest(() async {
    await _authClient.rpc(
      'review_report',
      params: {
        'p_report_id': report.id,
        'p_reject': reject,
        'p_reason': reason,
      },
    );
  });

  @override
  Future<void> routeReport(
    Report report, {
    required String action,
    String? targetId,
    required String reason,
    required String requestId,
  }) => _scopedRequest(() async {
    await _authClient.rpc(
      'route_report',
      params: {
        'p_report_id': report.id,
        'p_action': action,
        'p_target': targetId,
        'p_reason': reason,
        'p_request_id': requestId,
        'p_expected_version': report.routingVersion,
      },
    );
  });

  @override
  Future<List<Profile>> loadEligibleOfficers(Report report) => _scopedRequest(
    () async {
      final result = await _authClient.rpc(
        'eligible_officers',
        params: {'p_report_id': report.id},
      );
      return (result as List)
          .map((row) => Profile.fromJson(Map<String, dynamic>.from(row as Map)))
          .toList();
    },
  );

  @override
  Future<Profile> manageScopedUser(
    Profile user,
    UserRole role,
    String wilayahId,
  ) => _scopedRequest(() async {
    final result = await _authClient.rpc(
      'manage_scoped_user',
      params: {
        'p_user_id': user.id,
        'p_role': role.name,
        'p_wilayah_id': wilayahId,
        'p_expected_role': user.role.name,
        'p_expected_wilayah_id': user.wilayahId,
      },
    );
    return Profile.fromJson(Map<String, dynamic>.from(result as Map));
  });

  @override
  Future<List<Wilayah>> loadWilayah() async {
    final cacheKey = 'ecospot.wilayah.${_config.url}';
    try {
      final rows = await _authClient
          .from('wilayah')
          .select('id,nama,level,parent_id,kode_kemendagri')
          .order('kode_kemendagri')
          .timeout(AppConfig.networkTimeout);
      final result = rows.map(Wilayah.fromJson).toList();
      // Reference data only; no profile, report or token is cached here.
      try {
        final cache = await SharedPreferences.getInstance();
        await cache.setString(cacheKey, jsonEncode(rows));
      } catch (_) {
        /* Cache failure must not discard a successful server read. */
      }
      return result;
    } catch (_) {
      try {
        final cache = await SharedPreferences.getInstance();
        final cached = cache.getString(cacheKey);
        if (cached != null) {
          return (jsonDecode(cached) as List)
              .map(
                (row) =>
                    Wilayah.fromJson(Map<String, dynamic>.from(row as Map)),
              )
              .toList();
        }
      } catch (_) {
        /* Corrupt/missing cache needs an explicit online reload. */
      }
      throw const WilayahFailure(
        'Daftar wilayah belum dapat dimuat. Periksa koneksi dan setup wilayah.',
      );
    }
  }

  @override
  Future<List<String>> findWilayah(LatLng position) async {
    try {
      final result = await _authClient
          .rpc(
            'find_wilayah',
            params: {'lat': position.latitude, 'lng': position.longitude},
          )
          .timeout(AppConfig.networkTimeout);
      return (result as List)
          .map((row) => (row as Map)['id'] as String)
          .toList();
    } catch (_) {
      throw const WilayahFailure(
        'Wilayah belum dapat diperiksa. Pilih secara manual.',
      );
    }
  }

  @override
  Future<void> setReportWilayah(String reportId, String wilayahId) async {
    try {
      await _authClient
          .rpc(
            'set_report_wilayah',
            params: {'p_report_id': reportId, 'p_wilayah_id': wilayahId},
          )
          .timeout(AppConfig.networkTimeout);
    } catch (_) {
      throw const WilayahFailure(
        'Wilayah belum tersimpan. Muat ulang dan pastikan akun admin tingkat kota memiliki cakupan yang sesuai.',
      );
    }
  }

  @override
  Future<ReporterStats> loadReporterStats() async {
    try {
      final viewer = currentUserId;
      if (viewer == null) {
        throw const ReporterStatsFailure(
          'Masuk kembali untuk melihat prestasi Anda.',
        );
      }
      final rows = await _authClient
          .rpc('reporter_stats', params: const {})
          .timeout(AppConfig.networkTimeout);
      if (currentUserId != viewer) {
        throw const ReporterStatsFailure(
          'Sesi berubah. Buka kembali Profil untuk memuat prestasi Anda.',
        );
      }
      final stats = ReporterStats.fromJson(
        Map<String, dynamic>.from((rows as List).single as Map),
      );
      if (stats.reporterId != viewer) {
        throw const ReporterStatsFailure(
          'Statistik akun tidak sesuai. Silakan masuk kembali.',
        );
      }
      return stats;
    } on ReporterStatsFailure {
      rethrow;
    } on TimeoutException {
      throw const ReporterStatsFailure(
        'Koneksi terlalu lama. Coba muat ulang prestasi.',
      );
    } catch (_) {
      throw const ReporterStatsFailure(
        'Prestasi belum dapat dimuat. Periksa koneksi, lalu coba lagi.',
      );
    }
  }

  @override
  Stream<String?> get userChanges => _authClient.auth.onAuthStateChange
      .map((state) => state.session?.user.id)
      .handleError((Object error, StackTrace stack) {
        Error.throwWithStackTrace(
          AuthFailure(
            'Sesi belum dapat diperbarui. Periksa koneksi, lalu coba lagi.',
            isTransient:
                error is AuthRetryableFetchException ||
                error is http.ClientException ||
                error is TimeoutException,
          ),
          stack,
        );
      });

  Future<T> _request<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(AppConfig.networkTimeout);
    } on AuthFailure {
      rethrow;
    } on TimeoutException {
      throw const AuthFailure(
        'Koneksi terlalu lama. Periksa internet Anda, lalu coba lagi.',
        isTransient: true,
      );
    } on AuthException catch (error) {
      final message = switch (error.code) {
        'invalid_credentials' => 'Email atau kata sandi tidak sesuai',
        'user_already_exists' ||
        'email_exists' => 'Email sudah terdaftar. Silakan masuk.',
        'email_address_invalid' || 'validation_failed' =>
          'Alamat email tidak valid. Periksa kembali email Anda.',
        'weak_password' => 'Kata sandi terlalu lemah. Gunakan minimal 8 karakter dengan kombinasi yang lebih kuat.',
        'email_not_confirmed' =>
          'Email belum dikonfirmasi. Periksa kotak masuk email Anda.',
        'over_request_rate_limit' || 'over_email_send_rate_limit' =>
          'Terlalu banyak percobaan. Tunggu sebentar, lalu coba lagi.',
        'signup_disabled' =>
          'Pendaftaran belum tersedia. Silakan hubungi pengelola.',
        'provider_disabled' =>
          'Login Google belum diaktifkan. Silakan hubungi pengelola.',
        'session_not_found' ||
        'refresh_token_not_found' ||
        'refresh_token_already_used' =>
          'Sesi telah berakhir. Silakan masuk kembali.',
        _ =>
          error is AuthRetryableFetchException
              ? 'Koneksi terganggu. Periksa internet Anda, lalu coba lagi.'
              : 'Permintaan akun belum berhasil. Silakan coba lagi.',
      };
      // Older Auth responses may omit error_code.
      if (error.code == null &&
          error.message.toLowerCase().contains('invalid login credentials')) {
        throw const AuthFailure('Email atau kata sandi tidak sesuai');
      }
      if (error.code == null &&
          error.message.toLowerCase().contains('already registered')) {
        throw const AuthFailure('Email sudah terdaftar. Silakan masuk.');
      }
      throw AuthFailure(
        message,
        isTransient: error is AuthRetryableFetchException,
      );
    } on http.ClientException {
      throw const AuthFailure(
        'Koneksi terganggu. Periksa internet Anda, lalu coba lagi.',
        isTransient: true,
      );
    } on PostgrestException {
      throw const AuthFailure(
        'Data akun belum dapat dimuat. Coba lagi atau hubungi pengelola.',
      );
    } catch (_) {
      throw const AuthFailure(
        'Koneksi atau layanan belum tersedia. Silakan coba lagi.',
      );
    }
  }

  @override
  Future<void> signIn({required String email, required String password}) =>
      _request(() async {
        final response = await _authClient.auth.signInWithPassword(
          email: email,
          password: password,
        );
        if (response.session == null) {
          throw const AuthFailure(
            'Sesi masuk belum tersedia. Silakan coba lagi.',
          );
        }
      });

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) => _request(() async {
    final response = await _authClient.auth.signUp(
      email: email,
      password: password,
      data: {'nama': name},
    );
    if (response.user?.identities?.isEmpty == true) {
      throw const AuthFailure('Email sudah terdaftar. Silakan masuk.');
    }
    if (response.session == null) {
      throw const AuthFailure(
        'Akun belum dapat langsung masuk. Konfirmasikan email, lalu masuk kembali.',
      );
    }
  });

  @override
  Future<void> signInWithGoogleToken(String idToken) => _request(() async {
    if (idToken.trim().isEmpty) {
      throw const AuthFailure('Token Google belum tersedia. Coba masuk lagi.');
    }
    final response = await _authClient.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );
    if (response.session == null) {
      throw const AuthFailure('Sesi Google belum tersedia. Silakan coba lagi.');
    }
  });

  @override
  Future<Profile> loadProfile() => _request(() async {
    final client = _authClient;
    if (client.auth.currentSession?.isExpired == true) {
      await client.auth.refreshSession().timeout(AppConfig.networkTimeout);
    }
    final id = currentUserId;
    if (id == null) {
      throw const AuthFailure('Sesi telah berakhir. Silakan masuk kembali.');
    }
    final row = await client
        .from('profiles')
        .select(
          'id,nama,peran,wilayah_id,wilayah:wilayah!profiles_wilayah_id_fkey(nama,level)',
        )
        .eq('id', id)
        .maybeSingle();
    if (row == null) {
      throw const AuthFailure(
        'Profil akun belum tersedia. Coba lagi atau hubungi pengelola.',
      );
    }
    try {
      return Profile.fromJson(row);
    } catch (_) {
      throw const AuthFailure(
        'Peran akun belum dikenali. Silakan hubungi pengelola.',
      );
    }
  });

  @override
  Future<void> signOut() => _request(() async {
    final id = currentUserId;
    if (id != null && clearNotificationTokenOnLogout) {
      // NotificationProvider drains pending writes before this cleanup.
      await _authClient
          .from('profiles')
          .update({'fcm_token': null})
          .eq('id', id)
          .timeout(AppConfig.networkTimeout);
    }
    await _authClient.auth
        .signOut(scope: SignOutScope.local)
        .timeout(AppConfig.networkTimeout);
  });

  @override
  Future<void> saveNotificationToken(String userId, String token) =>
      _request(() async {
        if (currentUserId != userId || token.isEmpty) {
          throw const AuthFailure('Sesi berubah. Silakan masuk kembali.');
        }
        await _authClient
            .from('profiles')
            .update({'fcm_token': token})
            .eq('id', userId)
            .timeout(AppConfig.networkTimeout);
      });

  Future<T> _reportRequest<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(AppConfig.networkTimeout);
    } on ReportFailure {
      rethrow;
    } on TimeoutException {
      throw const ReportFailure(
        'Koneksi terlalu lama. Periksa internet Anda, lalu coba lagi.',
      );
    } on FormatException {
      throw const ReportFailure(
        'Data lokasi laporan belum valid. Silakan hubungi pengelola.',
      );
    } catch (_) {
      throw const ReportFailure(
        'Data laporan belum dapat dimuat. Periksa koneksi, lalu coba lagi.',
      );
    }
  }

  @override
  Future<List<Report>> loadMapReports() => _reportRequest(() async {
    const pageSize = 200;
    final reports = <Report>[];
    for (var offset = 0; ; offset += pageSize) {
      final rows = await _authClient
          .from('reports')
          .select(
            'id,lokasi,alamat,jenis_sampah,volume,deskripsi,status,support_count',
          )
          .neq('status', 'ditolak')
          .order('created_at')
          .order('id')
          .range(offset, offset + pageSize - 1)
          .timeout(AppConfig.networkTimeout);
      for (final row in rows) {
        // RLS may allow an admin/reporter to read rejected reports. Hide them here too.
        if (row['status'] == 'ditolak') continue;
        reports.add(Report.fromJson(row));
      }
      if (rows.length < pageSize) break;
    }
    return reports;
  });

  @override
  Future<List<Report>> loadNearbyMapReports(LatLng center, int radiusMeters) =>
      _reportRequest(() async {
        if (!center.latitude.isFinite ||
            !center.longitude.isFinite ||
            center.latitude.abs() > 90 ||
            center.longitude.abs() > 180 ||
            !const {1000, 3000, 5000}.contains(radiusMeters)) {
          throw const ReportFailure('Pilih lokasi dan radius yang valid.');
        }
        final viewer = currentUserId;
        final result = <Report>[];
        const pageSize = 200;
        for (var offset = 0; ; offset += pageSize) {
          final rows = await _authClient
              .rpc(
                'nearby_reports',
                params: {
                  'lat': center.latitude,
                  'lng': center.longitude,
                  'radius_m': radiusMeters,
                  'include_completed': true,
                },
              )
              .range(offset, offset + pageSize - 1)
              .timeout(AppConfig.networkTimeout);
          if (currentUserId != viewer) {
            throw const ReportFailure('Sesi berubah. Buka kembali Peta.');
          }
          final page = rows as List;
          result.addAll(
            page
                .map(
                  (row) =>
                      Report.fromJson(Map<String, dynamic>.from(row as Map)),
                )
                .where((r) => r.status != ReportStatus.ditolak),
          );
          if (page.length < pageSize) break;
        }
        return result;
      });

  @override
  Future<Uint8List?> loadPreviewPhoto(String reportId) =>
      _reportRequest(() async {
        final rows = await _authClient
            .from('report_photos')
            .select('url')
            .eq('report_id', reportId)
            .eq('tipe', 'sebelum')
            .order('created_at')
            .limit(1)
            .timeout(AppConfig.networkTimeout);
        if (rows.isEmpty) return null;
        final uri = Uri.tryParse(rows.first['url'] as String);
        if (uri == null ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty) {
          throw const ReportFailure('Foto laporan belum dapat ditampilkan.');
        }
        try {
          // Never attach the user's Supabase headers to photo URLs.
          final response = await _httpClient
              .get(uri)
              .timeout(AppConfig.networkTimeout);
          if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
            throw const ReportFailure(
              'Foto laporan belum dapat dimuat. Silakan coba lagi.',
            );
          }
          return response.bodyBytes;
        } catch (_) {
          throw const ReportFailure(
            'Foto laporan belum dapat dimuat. Periksa koneksi internet Anda.',
          );
        }
      });

  static const _detailColumns =
      'id,lokasi,alamat,jenis_sampah,volume,deskripsi,'
      'status,support_count,created_at,reporter_id,assigned_to,alasan_penolakan,wilayah_id,routing_version,wilayah_sumber,'
      'wilayah:wilayah!reports_wilayah_id_fkey(nama,level,parent:parent_id(nama))';

  Future<T> _interactionRequest<T>(Future<T> Function(String) action) async {
    try {
      final id = currentUserId;
      if (id == null) {
        throw const InteractionFailure('Sesi berakhir. Silakan masuk kembali.');
      }
      final result = await action(id);
      _checkInteractionSession(id);
      return result;
    } on InteractionFailure {
      rethrow;
    } on TimeoutException {
      throw const InteractionFailure(
        'Koneksi terlalu lama. Muat ulang untuk memeriksa hasil, lalu coba lagi.',
        isNetworkFailure: true,
      );
    } on http.ClientException {
      throw const InteractionFailure(
        'Koneksi terganggu. Periksa internet dan coba lagi.',
        isNetworkFailure: true,
      );
    } on PostgrestException catch (failure) {
      throw InteractionFailure(
        failure.code == '42501'
            ? 'Akses ditolak. Periksa sesi dan hak akses laporan Anda.'
            : 'Permintaan belum dapat disimpan atau dimuat. Periksa koneksi, lalu coba lagi.',
      );
    } catch (_) {
      throw const InteractionFailure(
        'Koneksi terganggu. Periksa internet dan coba lagi.',
      );
    }
  }

  void _checkInteractionSession(String id) {
    if (currentUserId != id) {
      throw const InteractionFailure(
        'Sesi berubah. Masuk ulang sebelum melanjutkan.',
      );
    }
  }

  Future<Report> _interactionReport(String reportId, String userId) async {
    _checkInteractionSession(userId);
    final row = await _authClient
        .from('reports')
        .select(_detailColumns)
        .eq('id', reportId)
        .maybeSingle()
        .timeout(AppConfig.networkTimeout);
    _checkInteractionSession(userId);
    if (row == null) {
      throw const InteractionFailure(
        'Laporan tidak ditemukan atau aksesnya tidak tersedia.',
      );
    }
    return Report.fromJson(row);
  }

  Future<bool> _hasSupported(String reportId, String userId) async {
    final rows = await _authClient
        .from('report_supports')
        .select('id')
        .eq('report_id', reportId)
        .eq('user_id', userId)
        .limit(1)
        .timeout(AppConfig.networkTimeout);
    return rows.isNotEmpty;
  }

  static const _commentColumns =
      'id,report_id,user_id,isi,created_at,author:profiles!comments_user_id_fkey(nama)';

  @override
  Future<ReportInteractionsData> loadInteractions(String reportId) =>
      _interactionRequest((id) async {
        final report = await _interactionReport(reportId, id);
        final hasSupported = await _hasSupported(reportId, id);
        final comments = <ReportComment>[];
        const size = 200;
        for (var offset = 0; ; offset += size) {
          _checkInteractionSession(id);
          final rows = await _authClient
              .from('comments')
              .select(_commentColumns)
              .eq('report_id', reportId)
              .order('created_at', ascending: false)
              .order('id', ascending: false)
              .range(offset, offset + size - 1)
              .timeout(AppConfig.networkTimeout);
          comments.addAll(rows.map(ReportComment.fromJson));
          if (rows.length < size) break;
        }
        return ReportInteractionsData(
          report: report,
          hasSupported: hasSupported,
          comments: comments,
        );
      });

  @override
  Future<SupportResult> supportReport(String reportId) =>
      _interactionRequest((id) async {
        await _interactionReport(reportId, id);
        var already = await _hasSupported(reportId, id);
        if (!already) {
          _checkInteractionSession(id);
          try {
            await _authClient
                .from('report_supports')
                .insert({'report_id': reportId, 'user_id': id})
                .retry(enabled: false)
                .timeout(AppConfig.networkTimeout);
          } on PostgrestException catch (failure) {
            if (failure.code != '23505') rethrow;
            // The unique pair protects concurrent taps, devices, and lost responses.
            already = true;
          }
        }
        final report = await _interactionReport(reportId, id);
        return SupportResult(report: report, alreadySupported: already);
      });

  @override
  Future<ReportComment> addComment({
    required String id,
    required String reportId,
    required String authorId,
    required String text,
  }) async {
    final body = text.trim();
    if (body.isEmpty || body.runes.length > 500) {
      throw const InteractionFailure(
        'Komentar wajib diisi, maksimal 500 karakter.',
      );
    }
    return _interactionRequest((userId) async {
      if (userId != authorId) {
        throw const InteractionFailure(
          'Sesi berubah. Masuk ulang sebelum mengirim komentar.',
        );
      }
      await _interactionReport(reportId, userId);
      // Keep comment ID and payload stable across uncertain responses.
      var existing = await _authClient
          .from('comments')
          .select(_commentColumns)
          .eq('id', id)
          .maybeSingle()
          .timeout(AppConfig.networkTimeout);
      if (existing == null) {
        _checkInteractionSession(userId);
        try {
          final rows = await _authClient
              .from('comments')
              .insert({
                'id': id,
                'report_id': reportId,
                'user_id': userId,
                'isi': body,
              })
              .select(_commentColumns)
              .retry(enabled: false)
              .timeout(AppConfig.networkTimeout);
          existing = rows.firstOrNull;
        } on PostgrestException catch (failure) {
          if (failure.code != '23505') rethrow;
          existing = await _authClient
              .from('comments')
              .select(_commentColumns)
              .eq('id', id)
              .maybeSingle()
              .timeout(AppConfig.networkTimeout);
        }
      }
      if (existing == null ||
          existing['report_id'] != reportId ||
          existing['user_id'] != userId ||
          existing['isi'] != body) {
        throw const InteractionFailure(
          'Komentar tersimpan belum sesuai. Muat ulang sebelum mencoba lagi.',
        );
      }
      return ReportComment.fromJson(existing);
    });
  }

  @override
  Future<List<Report>> nearbyReports(LatLng position) => _interactionRequest((
    id,
  ) async {
    if (!position.latitude.isFinite ||
        !position.longitude.isFinite ||
        position.latitude.abs() > 90 ||
        position.longitude.abs() > 180) {
      throw const InteractionFailure('Pilih lokasi laporan yang valid.');
    }
    final rows = await _authClient
        .rpc(
          'nearby_reports',
          params: {
            'lat': position.latitude,
            'lng': position.longitude,
            'radius_m': 50,
          },
        )
        .timeout(AppConfig.networkTimeout);
    return (rows as List)
        .map((row) => Report.fromJson(Map<String, dynamic>.from(row as Map)))
        .where(
          (r) =>
              r.status != ReportStatus.ditolak &&
              r.status != ReportStatus.selesai,
        )
        .toList();
  });

  Future<T> _officerRequest<T>(Future<T> Function(String) action) async {
    try {
      final id = currentUserId;
      if (id == null) {
        throw const OfficerFailure(
          'Sesi berakhir. Masuk ulang sebagai petugas.',
        );
      }
      final profile = await _authClient
          .from('profiles')
          .select('id,peran')
          .eq('id', id)
          .maybeSingle()
          .timeout(AppConfig.networkTimeout);
      if (currentUserId != id || profile?['peran'] != 'petugas') {
        throw const OfficerFailure(
          'Tindakan ini hanya tersedia untuk petugas.',
        );
      }
      return await action(id);
    } on OfficerFailure {
      rethrow;
    } on StorageException {
      throw const OfficerFailure(
        'Foto bukti belum berhasil diunggah. Status belum diubah. Periksa koneksi, lalu coba lagi.',
      );
    } on TimeoutException {
      throw const OfficerFailure(
        'Koneksi terlalu lama. Muat ulang untuk memeriksa status sebelum mencoba lagi. Foto yang dipilih tetap tersedia selama halaman ini terbuka.',
      );
    } on PostgrestException catch (failure) {
      throw OfficerFailure(switch (failure.message) {
        'Perubahan status laporan tidak diizinkan.' => 'Perubahan status ditolak database. Muat ulang tugas dan periksa statusnya.',
        _ =>
          failure.code == '42501'
              ? 'Akses ditolak. Pastikan laporan masih ditugaskan kepada Anda.'
              : 'Tugas belum dapat disimpan. Muat ulang dan periksa status serta penugasan sebelum mencoba lagi.',
      });
    } catch (_) {
      throw const OfficerFailure(
        'Koneksi terganggu. Muat ulang untuk memeriksa hasil tindakan sebelum mencoba lagi.',
      );
    }
  }

  void _checkOfficerSession(String id) {
    if (currentUserId != id) {
      throw const OfficerFailure(
        'Sesi berubah. Masuk ulang sebelum melanjutkan tugas.',
      );
    }
  }

  Future<Report> _assignedReport(String id, String officerId) async {
    _checkOfficerSession(officerId);
    final row = await _authClient
        .rpc('my_scoped_tasks', params: const {}, get: true)
        .eq('id', id)
        .eq('assigned_to', officerId)
        .select(_detailColumns)
        .maybeSingle()
        .timeout(AppConfig.networkTimeout);
    _checkOfficerSession(officerId);
    if (row == null) {
      throw const OfficerFailure(
        'Laporan tidak lagi ditugaskan kepada Anda. Muat ulang daftar tugas.',
      );
    }
    return Report.fromJson(row);
  }

  @override
  Future<List<Report>> loadAssignedReports() => _officerRequest((id) async {
    const size = 200;
    final result = <Report>[];
    for (var offset = 0; ; offset += size) {
      _checkOfficerSession(id);
      final rows = await _authClient
          .rpc('my_scoped_tasks', params: const {}, get: true)
          .eq('assigned_to', id)
          .inFilter('status', ['diverifikasi', 'diproses', 'selesai'])
          .select(_detailColumns)
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + size - 1)
          .timeout(AppConfig.networkTimeout);
      _checkOfficerSession(id);
      result.addAll(
        (rows as List)
            .map(
              (row) => Report.fromJson(Map<String, dynamic>.from(row as Map)),
            )
            .where((r) => r.assignedTo == id),
      );
      if (rows.length < size) break;
    }
    return result;
  });

  Future<Report> _changeTaskStatus(
    String reportId,
    String officerId,
    ReportStatus previous,
    ReportStatus next,
  ) async {
    _checkOfficerSession(officerId);
    final rows = await _authClient
        .from('reports')
        .update({'status': next.name})
        .eq('id', reportId)
        .eq('assigned_to', officerId)
        .eq('status', previous.name)
        .select(_detailColumns)
        .retry(enabled: false)
        .timeout(AppConfig.networkTimeout);
    _checkOfficerSession(officerId);
    if (rows.isEmpty) {
      throw const OfficerFailure(
        'Status atau penugasan sudah berubah. Muat ulang tugas sebelum mencoba lagi.',
      );
    }
    return Report.fromJson(rows.first);
  }

  @override
  Future<Report> startTask(String reportId) => _officerRequest(
    (id) => _changeTaskStatus(
      reportId,
      id,
      ReportStatus.diverifikasi,
      ReportStatus.diproses,
    ),
  );

  @override
  Future<Report> completeTask({
    required String reportId,
    required String officerId,
    required ReportPhoto photo,
    required void Function(String) onProgress,
  }) => _officerRequest((id) async {
    if (id != officerId || photo.bytes.isEmpty) {
      throw const OfficerFailure(
        'Pilih foto bukti dengan akun petugas yang sesuai.',
      );
    }
    final report = await _assignedReport(reportId, id);
    if (report.status == ReportStatus.selesai) return report;
    if (report.status != ReportStatus.diproses) {
      throw const OfficerFailure(
        'Mulai tangani laporan sebelum menyelesaikan tugas.',
      );
    }
    final bucket = _authClient.storage.from('report-photos');
    final path = '$id/$reportId/sesudah-${photo.id}.jpg';
    final url = bucket.getPublicUrl(path);
    onProgress('Mengunggah foto bukti…');
    try {
      await bucket
          .uploadBinary(
            path,
            photo.bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: false,
            ),
          )
          .timeout(AppConfig.networkTimeout);
    } on StorageException catch (failure) {
      if (failure.statusCode != '409' &&
          failure.error != 'Duplicate' &&
          !failure.message.toLowerCase().contains('already exists')) {
        rethrow;
      }
      // Retry the same immutable photo after an uncertain upload response.
      final info = await bucket.info(path).timeout(AppConfig.networkTimeout);
      if (info.size != photo.bytes.length || info.contentType != 'image/jpeg') {
        throw const OfficerFailure(
          'Foto bukti tersimpan belum sesuai. Hubungi pengelola.',
        );
      }
    }
    _checkOfficerSession(id);
    onProgress('Menyimpan foto bukti…');
    final existing = await _authClient
        .from('report_photos')
        .select('id,report_id,url,tipe')
        .eq('id', photo.id)
        .maybeSingle()
        .timeout(AppConfig.networkTimeout);
    if (existing == null) {
      _checkOfficerSession(id);
      await _authClient
          .from('report_photos')
          .insert({
            'id': photo.id,
            'report_id': reportId,
            'url': url,
            'tipe': 'sesudah',
          })
          .retry(enabled: false)
          .timeout(AppConfig.networkTimeout);
    } else if (existing['report_id'] != reportId ||
        existing['url'] != url ||
        existing['tipe'] != 'sesudah') {
      throw const OfficerFailure(
        'Data foto bukti belum sesuai. Hubungi pengelola.',
      );
    }
    onProgress('Menyelesaikan tugas…');
    return _changeTaskStatus(
      reportId,
      id,
      ReportStatus.diproses,
      ReportStatus.selesai,
    );
  });

  Future<void> _requireAdmin() async {
    final id = currentUserId;
    if (id == null) {
      throw const AdminFailure(
        'Sesi berakhir. Silakan masuk ulang sebagai admin.',
      );
    }
    final row = await _authClient
        .from('profiles')
        .select('id,peran')
        .eq('id', id)
        .maybeSingle()
        .timeout(AppConfig.networkTimeout);
    if (currentUserId != id || row?['peran'] != 'admin') {
      throw const AdminFailure(
        'Tindakan ini hanya tersedia untuk admin. Periksa kembali akun Anda.',
      );
    }
  }

  Future<T> _adminRequest<T>(Future<T> Function() action) async {
    try {
      await _requireAdmin();
      return await action().timeout(AppConfig.networkTimeout);
    } on AdminFailure {
      rethrow;
    } on TimeoutException {
      throw const AdminFailure(
        'Koneksi terlalu lama. Hasil tindakan mungkin sudah tersimpan. Muat ulang dan periksa status sebelum mencoba lagi.',
      );
    } on PostgrestException catch (failure) {
      final message = switch (failure.message) {
        'Admin tidak dapat menurunkan perannya sendiri.' =>
          'Admin tidak dapat menurunkan perannya sendiri.',
        'Hanya admin yang dapat mengubah peran.' =>
          'Perubahan peran ditolak. Silakan masuk ulang sebagai admin.',
        'Perubahan status laporan tidak diizinkan.' => 'Perubahan status ditolak oleh database. Muat ulang laporan sebelum mencoba lagi.',
        'Alasan penolakan wajib diisi.' =>
          'Penolakan ditolak: alasan wajib diisi.',
        'Penugasan hanya tersedia untuk laporan Diverifikasi dan tidak mengubah status.' =>
          'Penugasan ditolak: laporan harus tetap berstatus Diverifikasi.',
        'Pilih pengguna dengan peran Petugas.' => 'Petugas yang dipilih sudah tidak tersedia. Muat ulang daftar petugas.',
        'Hanya admin yang dapat memverifikasi atau menolak laporan.' ||
        'Anda tidak memiliki akses untuk mengubah laporan ini.' => 'Tindakan ditolak: akses admin Anda tidak tersedia. Silakan masuk ulang.',
        _ =>
          failure.code == '42501'
              ? 'Tindakan ditolak: Anda tidak memiliki akses admin untuk laporan ini.'
              : failure.code == 'P0001' &&
                    scopedRuleMessages.contains(failure.message)
              ? failure.message
              : 'Layanan admin belum dapat menyelesaikan permintaan. Muat ulang dan periksa status laporan.',
      };
      throw AdminFailure(message);
    } catch (_) {
      throw const AdminFailure(
        'Koneksi terganggu. Muat ulang untuk memeriksa hasil tindakan sebelum mencoba lagi.',
      );
    }
  }

  @override
  Future<List<AdminReport>> loadAdminReports() => _adminRequest(() async {
    const size = 200;
    final result = <AdminReport>[];
    for (var offset = 0; ; offset += size) {
      final rows = await _authClient
          .from('reports')
          .select(
            '$_detailColumns,photos:report_photos(id,url,tipe),'
            'officer:profiles!reports_assigned_to_fkey(nama)',
          )
          .inFilter('status', ['baru', 'diverifikasi', 'ditolak'])
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + size - 1)
          .timeout(AppConfig.networkTimeout);
      result.addAll(
        rows
            .map(AdminReport.fromJson)
            .where(
              (item) =>
                  item.report.status == ReportStatus.baru ||
                  item.report.status == ReportStatus.diverifikasi ||
                  item.report.status == ReportStatus.ditolak,
            ),
      );
      if (rows.length < size) break;
    }
    return result;
  });

  @override
  Future<RegionRecap> loadRegionRecap({
    String? wilayahId,
    String? groupLevel,
    RecapPeriod period = RecapPeriod.all,
    int? year,
  }) => _scopedRequest(() async {
    await _requireAdmin();
    final result = await _authClient.rpc(
      'admin_region_recap',
      params: {
        'p_wilayah_id': wilayahId,
        'p_level': groupLevel,
        'p_period': period.databaseValue,
        'p_year': year,
      },
    );
    try {
      return RegionRecap.fromJson(Map<String, dynamic>.from(result as Map));
    } catch (_) {
      throw const AdminFailure(
        'Format rekap belum sesuai. Periksa migrasi rekap lalu coba lagi.',
      );
    }
  });

  @override
  Future<RegionRecapExport> loadRegionRecapExport(
    RegionRecap selection,
  ) => _scopedRequest(() async {
    await _requireAdmin();
    final rows = <Map<String, dynamic>>[];
    for (var offset = 0; ; offset += 200) {
      final page = await _authClient
          .rpc(
            'admin_region_reports',
            params: {
              'p_wilayah_id': selection.selected.id,
              'p_level': selection.groupLevel,
              'p_period': selection.period.databaseValue,
              'p_year': selection.period == RecapPeriod.year
                  ? selection.selectedYear
                  : null,
              'p_expected_start': selection.periodStart
                  ?.toUtc()
                  .toIso8601String(),
              'p_expected_end': selection.periodEnd?.toUtc().toIso8601String(),
            },
          )
          .order('tanggal')
          .order('id')
          .range(offset, offset + 199);
      rows.addAll(
        (page as List).map((row) => Map<String, dynamic>.from(row as Map)),
      );
      if (page.length < 200) break;
    }
    if (rows.isEmpty) {
      throw const AdminFailure(
        'Belum ada data untuk diekspor. Muat ulang rekap.',
      );
    }
    final name = selection.selected.name.replaceAll(
      RegExp(r'[^a-zA-Z0-9_-]+'),
      '_',
    );
    return RegionRecapExport(
      ReportExportService.encodeRegion(rows, selection),
      'ecospot-${selection.groupLevel}-$name-${selection.period.databaseValue}${selection.period == RecapPeriod.year ? '-${selection.selectedYear}' : ''}.csv',
    );
  });

  @override
  Future<AdminSummary> loadSummary() => _adminRequest(() async {
    const size = 200;
    final result = <ExportReport>[];
    final viewer = currentUserId;
    for (var offset = 0; ; offset += size) {
      if (currentUserId != viewer) {
        throw const AdminFailure('Sesi berubah. Masuk ulang sebagai admin.');
      }
      final rows = await _authClient
          .from('reports')
          .select(
            '$_detailColumns,reporter:profiles!reports_reporter_id_fkey(nama),officer:profiles!reports_assigned_to_fkey(nama)',
          )
          .order('created_at', ascending: false)
          .order('id')
          .range(offset, offset + size - 1)
          .timeout(AppConfig.networkTimeout);
      result.addAll(rows.map(ExportReport.fromJson));
      if (rows.length < size) break;
    }
    await _requireAdmin();
    return AdminSummary(result);
  });

  @override
  Future<List<Profile>> loadUsers() => _adminRequest(() async {
    final result = <Profile>[];
    for (var offset = 0; ; offset += 200) {
      final rows = await _authClient
          .rpc('scoped_users', params: const {}, get: true)
          .order('nama')
          .order('id')
          .range(offset, offset + 199);
      result.addAll(
        (rows as List).map(
          (row) => Profile.fromJson(Map<String, dynamic>.from(row as Map)),
        ),
      );
      if (rows.length < 200) break;
    }
    await _requireAdmin();
    return result;
  });

  @override
  Future<Profile> changeRole(Profile user, UserRole role) =>
      _adminRequest(() async {
        if (user.id == currentUserId) {
          throw const AdminFailure(
            'Admin tidak dapat mengubah peran atau cakupannya sendiri.',
          );
        }
        if (user.wilayahId == null) {
          throw const AdminFailure('Pilih cakupan bersama peran pengguna.');
        }
        return manageScopedUser(user, role, user.wilayahId!);
      });

  @override
  Future<List<Profile>> loadOfficers() => _adminRequest(() async {
    const size = 200;
    final result = <Profile>[];
    for (var offset = 0; ; offset += size) {
      final rows = await _authClient
          .from('profiles')
          .select(
            'id,nama,peran,wilayah_id,wilayah:wilayah!profiles_wilayah_id_fkey(nama,level)',
          )
          .eq('peran', 'petugas')
          .order('nama', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + size - 1)
          .timeout(AppConfig.networkTimeout);
      result.addAll(
        rows
            .map(Profile.fromJson)
            .where((profile) => profile.role == UserRole.petugas),
      );
      if (rows.length < size) break;
    }
    return result;
  });

  @override
  Future<Report> verifyReport(String reportId) => _adminRequest(() async {
    final rows = await _authClient
        .from('reports')
        .update({'status': 'diverifikasi'})
        .eq('id', reportId)
        .eq('status', 'baru')
        .select(_detailColumns)
        .retry(enabled: false)
        .timeout(AppConfig.networkTimeout);
    return _changedAdminReport(rows.firstOrNull);
  });

  @override
  Future<Report> rejectReport(String reportId, String reason) async {
    if (reason.trim().isEmpty) {
      throw const AdminFailure('Alasan penolakan wajib diisi.');
    }
    return _adminRequest(() async {
      final rows = await _authClient
          .from('reports')
          .update({'status': 'ditolak', 'alasan_penolakan': reason.trim()})
          .eq('id', reportId)
          .eq('status', 'baru')
          .select(_detailColumns)
          .retry(enabled: false)
          .timeout(AppConfig.networkTimeout);
      return _changedAdminReport(rows.firstOrNull);
    });
  }

  @override
  Future<Report> assignOfficer(Report report, String officerId) async {
    if (report.status != ReportStatus.diverifikasi || officerId.isEmpty) {
      throw const AdminFailure(
        'Pilih petugas untuk laporan berstatus Diverifikasi.',
      );
    }
    if (report.assignedTo == officerId) {
      throw const AdminFailure(
        'Petugas ini sudah ditugaskan pada laporan tersebut.',
      );
    }
    return _adminRequest(() async {
      var query = _authClient
          .from('reports')
          .update({'assigned_to': officerId})
          .eq('id', report.id)
          .eq('status', 'diverifikasi');
      query = report.assignedTo == null
          ? query.isFilter('assigned_to', null)
          : query.eq('assigned_to', report.assignedTo!);
      final rows = await query
          .select(_detailColumns)
          .retry(enabled: false)
          .timeout(AppConfig.networkTimeout);
      return _changedAdminReport(rows.firstOrNull);
    });
  }

  Report _changedAdminReport(Map<String, dynamic>? row) {
    if (row == null) {
      throw const AdminFailure(
        'Laporan sudah berubah atau akses Anda tidak tersedia. Muat ulang sebelum mencoba lagi.',
      );
    }
    return Report.fromJson(row);
  }

  @override
  Future<List<Report>> loadMyReports() =>
      _reportRequest(() => _loadOwnReports(_detailColumns, Report.fromJson));

  @override
  Future<List<ReportHistoryEntry>> loadMyReportHistory() => _reportRequest(
    () => _loadOwnReports(
      '$_detailColumns,status_logs(id,report_id,status,created_at),'
      'report_routing_logs(id,aksi,from_nama,to_nama,alasan,created_at)',
      ReportHistoryEntry.fromJson,
    ),
  );

  Future<List<T>> _loadOwnReports<T>(
    String columns,
    T Function(Map<String, dynamic>) parse,
  ) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const ReportFailure('Sesi telah berakhir. Silakan masuk kembali.');
    }
    const size = 200;
    final reports = <T>[];
    for (var offset = 0; ; offset += size) {
      final rows = await _authClient
          .from('reports')
          .select(columns)
          .eq('reporter_id', userId)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(offset, offset + size - 1)
          .timeout(AppConfig.networkTimeout);
      reports.addAll(
        rows.where((row) => row['reporter_id'] == userId).map(parse),
      );
      if (rows.length < size) break;
    }
    return reports;
  }

  @override
  Future<ReportDetail> loadReportDetail(String reportId) =>
      _reportRequest(() async {
        if (currentUserId == null) {
          throw const ReportFailure(
            'Sesi telah berakhir. Silakan masuk kembali.',
          );
        }
        final row = await _authClient
            .from('reports')
            .select(_detailColumns)
            .eq('id', reportId)
            .maybeSingle()
            .timeout(AppConfig.networkTimeout);
        if (row == null) {
          throw const ReportFailure(
            'Laporan tidak ditemukan atau Anda tidak memiliki akses.',
          );
        }
        // Independent reads; the server's RLS also filters status_logs for this account.
        final result = await Future.wait([
          _authClient
              .from('report_photos')
              .select('id,url,tipe')
              .eq('report_id', reportId)
              .order('created_at', ascending: true)
              .order('id', ascending: true)
              .timeout(AppConfig.networkTimeout),
          _authClient
              .from('status_logs')
              .select(
                'id,report_id,status,diubah_oleh,catatan,created_at,'
                'actor:profiles!status_logs_diubah_oleh_fkey(nama)',
              )
              .eq('report_id', reportId)
              .order('created_at', ascending: true)
              .order('id', ascending: true)
              .timeout(AppConfig.networkTimeout),
        ]);
        return ReportDetail(
          report: Report.fromJson(row),
          photos: result[0].map(ReportPhotoInfo.fromJson).toList(),
          logs: result[1].map(StatusLog.fromJson).toList(),
          routingLogs: (row['routing_version'] as num? ?? 0) == 0
              ? []
              : (await _authClient
                        .from('report_routing_logs')
                        .select(
                          'id,aksi,from_nama,to_nama,alasan,created_at,actor:profiles!report_routing_logs_actor_id_fkey(nama)',
                        )
                        .eq('report_id', reportId)
                        .order('created_at')
                        .order('id')
                        .timeout(AppConfig.networkTimeout))
                    .map(RoutingLog.fromJson)
                    .toList(),
        );
      });

  @override
  Future<Uint8List> loadReportPhoto(String url) async {
    try {
      final uri = Uri.tryParse(url);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        throw const ReportFailure(
          'Alamat foto belum dapat digunakan. Hubungi pengelola.',
        );
      }
      // Photo URLs may use a different host. Never send session/API headers here.
      final response = await _httpClient
          .get(uri)
          .timeout(AppConfig.networkTimeout);
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        throw const ReportFailure(
          'Foto belum dapat dimuat. Silakan coba lagi.',
        );
      }
      return response.bodyBytes;
    } on ReportFailure {
      rethrow;
    } on TimeoutException {
      throw const ReportFailure(
        'Foto terlalu lama dimuat. Periksa koneksi lalu coba lagi.',
      );
    } catch (_) {
      throw const ReportFailure(
        'Foto belum dapat dimuat. Periksa koneksi internet Anda.',
      );
    }
  }

  @override
  Future<Report> submitReport(
    ReportSubmission submission, {
    required void Function(String message) onProgress,
  }) async {
    try {
      void checkSession() {
        if (currentUserId != submission.authorId) {
          throw const ReportFailure(
            'Sesi telah berubah. Masuk kembali sebelum mengirim laporan.',
          );
        }
      }

      checkSession();
      final bucket = _authClient.storage.from('report-photos');
      final photos = <Map<String, String>>[];
      for (var index = 0; index < submission.photos.length; index++) {
        checkSession();
        final photo = submission.photos[index];
        final path = submission.photoPath(photo);
        onProgress(
          'Mengunggah foto ${index + 1} dari ${submission.photos.length}…',
        );
        try {
          await bucket
              .uploadBinary(
                path,
                photo.bytes,
                fileOptions: const FileOptions(
                  contentType: 'image/jpeg',
                  upsert: false,
                ),
              )
              .timeout(AppConfig.networkTimeout);
        } on StorageException catch (failure) {
          final duplicate =
              failure.statusCode == '409' ||
              failure.error == 'Duplicate' ||
              failure.message.toLowerCase().contains('already exists');
          if (!duplicate) rethrow;
          // A previous upload may have succeeded before its response timed out.
          final info = await bucket
              .info(path)
              .timeout(AppConfig.networkTimeout);
          if (info.size != photo.bytes.length ||
              info.contentType != 'image/jpeg') {
            throw const ReportFailure(
              'Foto pengiriman belum sesuai. Hubungi pengelola.',
            );
          }
        }
        photos.add({
          'id': photo.id,
          'path': path,
          'url': bucket.getPublicUrl(path),
        });
      }
      checkSession();
      onProgress('Menyimpan laporan…');
      final result = await _authClient
          .rpc(
            'create_report_with_photos',
            params: {
              'p_id': submission.id,
              'p_lat': submission.position.latitude,
              'p_lng': submission.position.longitude,
              'p_waste_type': submission.wasteType.databaseValue,
              'p_volume': submission.volume.name,
              'p_description': submission.description,
              'p_photos': photos,
              if (submission.wilayahId != null)
                'p_wilayah_id': submission.wilayahId,
            },
          )
          .timeout(AppConfig.networkTimeout);
      return Report.fromJson(Map<String, dynamic>.from(result as Map));
    } on ReportFailure {
      rethrow;
    } on TimeoutException {
      throw const ReportFailure(
        'Koneksi terlalu lama. Tekan Coba kirim lagi untuk memeriksa dan melanjutkan pengiriman yang sama.',
        isNetworkFailure: true,
      );
    } on http.ClientException {
      throw const ReportFailure(
        'Laporan belum dapat dikirim. Periksa koneksi internet, lalu coba kirim lagi.',
        isNetworkFailure: true,
      );
    } on PostgrestException catch (failure) {
      if (failure.code == 'PGRST202' || failure.code == '42883') {
        throw const ReportFailure(
          'Layanan kirim laporan belum siap. Silakan hubungi pengelola aplikasi.',
        );
      }
      if (failure.message == 'Pilih kelurahan laporan secara manual.') {
        throw const ReportFailure(
          'Pilih wilayah draf lama di Riwayat, lalu coba kirim lagi.',
        );
      }
      throw const ReportFailure(
        'Laporan belum dapat disimpan. Periksa koneksi dan akses akun, lalu coba kirim lagi.',
      );
    } on StorageException catch (failure) {
      throw ReportFailure(
        'Foto belum dapat diunggah. Periksa koneksi, lalu coba kirim lagi. Jika tetap gagal, hubungi pengelola.',
        isNetworkFailure: ['0', '408', '504'].contains(failure.statusCode),
      );
    } catch (_) {
      throw const ReportFailure(
        'Laporan belum dapat dikirim. Periksa koneksi internet, lalu coba kirim lagi.',
      );
    }
  }

  /// Tests reachability and API key, independently of authenticated database access.
  Future<void> checkConnection() async {
    try {
      final response = await _httpClient
          .get(
            Uri.parse(_config.url).resolve('/auth/v1/settings'),
            headers: {'apikey': _config.anonKey},
          )
          .timeout(AppConfig.networkTimeout);
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const ConnectionFailure(
          'Kunci publik Supabase belum sesuai. Periksa konfigurasi aplikasi.',
        );
      }
      if (response.statusCode != 200 || jsonDecode(response.body) is! Map) {
        throw const ConnectionFailure(
          'Supabase belum dapat dihubungi. Coba lagi beberapa saat lagi.',
        );
      }
    } on ConnectionFailure {
      rethrow;
    } on TimeoutException {
      throw const ConnectionFailure(
        'Koneksi terlalu lama. Periksa internet Anda, lalu coba lagi.',
      );
    } catch (_) {
      throw const ConnectionFailure(
        'Koneksi gagal. Periksa internet dan konfigurasi Supabase, lalu coba lagi.',
      );
    }
  }
}

class ConnectionFailure implements Exception {
  const ConnectionFailure(this.message);
  final String message;
}
