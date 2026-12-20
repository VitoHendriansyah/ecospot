import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/constants/app_config.dart';
import 'core/router/notification_app.dart';
import 'core/router/auth_gate.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_provider.dart';
import 'services/reporter_stats_service.dart';
import 'services/realtime_service.dart';
import 'providers/notification_provider.dart';
import 'services/notification_service.dart';
import 'services/auth_service.dart';
import 'services/report_service.dart';
import 'services/location_service.dart';
import 'services/image_service.dart';
import 'services/report_submission_service.dart';
import 'services/report_read_service.dart';
import 'services/admin_service.dart';
import 'services/officer_service.dart';
import 'services/report_interaction_service.dart';
import 'services/nominatim_service.dart';
import 'core/utils/timeout_http_client.dart';
import 'providers/connection_provider.dart';
import 'screens/setup/setup_screen.dart';
import 'services/supabase_service.dart';
import 'services/draft_database.dart';
import 'services/draft_store.dart';
import 'services/connectivity_service.dart';
import 'providers/draft_provider.dart';
import 'widgets/draft_sync_lifecycle.dart';
import 'services/admin_overview_service.dart';
import 'services/report_export_service.dart';
import 'services/google_auth_service.dart';
import 'services/wilayah_service.dart';
import 'services/scoped_workflow_service.dart';
import 'services/region_recap_service.dart';
import 'services/guest_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final theme = await ThemeProvider.load();
  const config = AppConfig.fromEnvironment();
  SupabaseService? service;
  String? startupError;
  if (config.isValid) {
    final httpClient = TimeoutHttpClient();
    try {
      await Supabase.initialize(
        url: config.url,
        publishableKey: config.anonKey,
        httpClient: httpClient,
        debug: false,
        authOptions: const FlutterAuthClientOptions(
          persistSession: true,
          autoRefreshToken: true,
        ),
      ).timeout(AppConfig.networkTimeout);
      service = SupabaseService(
        config: config,
        httpClient: httpClient,
        client: Supabase.instance.client,
      );
    } catch (_) {
      httpClient.close();
      startupError =
          'Supabase belum dapat disiapkan. Periksa konfigurasi dan '
          'koneksi internet, lalu buka ulang aplikasi.';
    }
  }
  runApp(
    EcoSpotApp(
      themeProvider: theme,
      service: service,
      authService: service,
      reportService: service,
      startupError: startupError,
      pushService: await NotificationService.create(),
    ),
  );
}

class EcoSpotApp extends StatelessWidget {
  const EcoSpotApp({
    super.key,
    this.service,
    this.authService,
    this.reportService,
    this.reportReadService,
    this.adminService,
    this.officerService,
    this.interactionService,
    this.nominatimService,
    this.startupError,
    this.pushService,
    this.notificationTokenService,
    this.draftStore,
    this.networkMonitor,
    this.reportSubmissionService,
    this.adminOverviewService,
    this.csvShareService,
    this.googleAccountService,
    this.themeProvider,
    this.reporterStatsService,
    this.realtimeService,
    this.scopedWorkflowService,
    this.regionRecapService,
    this.guestService,
  });
  final SupabaseService? service;
  final ScopedWorkflowService? scopedWorkflowService;
  final RegionRecapService? regionRecapService;
  final GuestService? guestService;
  final AuthService? authService;
  final ReportService? reportService;
  final ReportReadService? reportReadService;
  final AdminService? adminService;
  final OfficerService? officerService;
  final ReportInteractionService? interactionService;
  final NominatimService? nominatimService;
  final String? startupError;
  final PushService? pushService;
  final NotificationTokenService? notificationTokenService;
  final DraftStore? draftStore;
  final NetworkMonitor? networkMonitor;
  final ReportSubmissionService? reportSubmissionService;
  final AdminOverviewService? adminOverviewService;
  final CsvShareService? csvShareService;
  final GoogleAccountService? googleAccountService;
  final ThemeProvider? themeProvider;
  final ReporterStatsService? reporterStatsService;
  final RealtimeService? realtimeService;

  @override
  Widget build(BuildContext context) {
    final readService = reportReadService ?? service;
    final admin = adminService ?? service;
    final officer = officerService ?? service;
    final interactions = interactionService ?? service;
    final tokens = notificationTokenService ?? service;
    final submission = reportSubmissionService ?? service;
    final offlineEnabled =
        draftStore != null ||
        (!kIsWeb &&
            defaultTargetPlatform == TargetPlatform.android &&
            service != null);
    return MultiProvider(
      providers: [
        if (guestService ?? service?.guestService case final guest?)
          Provider<GuestService>.value(value: guest),
        if (regionRecapService ?? service case final recap?)
          Provider<RegionRecapService>.value(value: recap),
        if (scopedWorkflowService ?? service case final workflow?)
          Provider<ScopedWorkflowService>.value(value: workflow),
        if (service != null) Provider<WilayahService>.value(value: service!),
        if (realtimeService ?? service?.realtimeService case final live?)
          Provider<RealtimeService>.value(value: live),
        if (reporterStatsService ?? service case final statsService?)
          Provider<ReporterStatsService>.value(value: statsService),
        if (themeProvider != null)
          ChangeNotifierProvider.value(value: themeProvider!)
        else
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        if (adminOverviewService ?? service case final overview?)
          Provider<AdminOverviewService>.value(value: overview),
        if (csvShareService != null)
          Provider<CsvShareService>.value(value: csvShareService!),
        if (nominatimService != null)
          Provider<NominatimService>.value(value: nominatimService!)
        else if (reportService != null)
          Provider<NominatimService>(
            create: (_) => NominatimService(),
            dispose: (_, value) => value.dispose(),
          ),
        if (interactions != null)
          Provider<ReportInteractionService>.value(value: interactions),
        if (officer != null) ...[
          Provider<OfficerService>.value(value: officer),
          Provider<ImageService>(create: (_) => ImageService()),
        ],
        if (admin != null) Provider<AdminService>.value(value: admin),
        if (readService != null)
          Provider<ReportReadService>.value(value: readService),
        if (reportService != null) ...[
          Provider<ReportService>.value(value: reportService!),
          Provider<LocationService>(create: (_) => LocationService()),
        ],
        if (submission != null) ...[
          Provider<ReportSubmissionService>.value(value: submission),
          if (officer == null)
            Provider<ImageService>(create: (_) => ImageService()),
        ],
        ChangeNotifierProvider(
          create: (_) =>
              ConnectionProvider(service, startupError: startupError),
        ),
        if (authService != null)
          ChangeNotifierProvider(
            create: (_) => AuthProvider(
              authService!,
              google:
                  googleAccountService ??
                  (!kIsWeb && defaultTargetPlatform == TargetPlatform.android
                      ? GoogleAuthService()
                      : null),
            )..initialize(),
          ),
        if (authService != null && pushService != null && tokens != null)
          ChangeNotifierProvider(
            lazy: false,
            create: (context) => NotificationProvider(
              pushService!,
              tokens,
              context.read<AuthProvider>(),
            ),
          ),
        if (offlineEnabled && authService != null && submission != null) ...[
          Provider<DraftStore>(
            create: (_) => draftStore ?? DraftDatabase(),
            dispose: (_, value) {
              if (value is DraftDatabase) unawaited(value.close());
            },
          ),
          ChangeNotifierProvider(
            lazy: false,
            create: (context) => DraftProvider(
              context.read<DraftStore>(),
              networkMonitor ?? ConnectivityService(),
              submission,
              context.read<AuthProvider>(),
              interactions: interactions,
            ),
          ),
        ],
      ],

      child: DraftSyncLifecycle(
        child: NotificationApp(
          home: authService == null ? const SetupScreen() : const AuthGate(),
        ),
      ),
    );
  }
}
