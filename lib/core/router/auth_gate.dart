import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../services/location_service.dart';
import '../../services/report_service.dart';
import '../../services/report_read_service.dart';
import '../../providers/report_history_provider.dart';
import '../../screens/report/history_screen.dart';
import '../../providers/map_provider.dart';
import '../../providers/report_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/admin_provider.dart';
import '../../services/admin_service.dart';
import '../../screens/verifier/queue_screen.dart';
import '../../services/realtime_service.dart';
import '../../widgets/realtime_refresh.dart';
import '../../services/officer_service.dart';
import '../../providers/officer_provider.dart';
import '../../services/nominatim_service.dart';
import '../../providers/address_search_provider.dart';
import '../../screens/auth/login_screen.dart';
import '../../screens/guest/guest_home.dart';
import '../../services/guest_service.dart';
import '../../screens/auth/register_screen.dart';
import '../../screens/admin/dashboard_screen.dart';
import '../../screens/map/map_screen.dart';
import '../../screens/officer/tasks_screen.dart';
import '../../screens/profile/profile_screen.dart';
import '../../providers/draft_provider.dart';
import '../../screens/report/drafts_screen.dart';
import '../../widgets/draft_sync_lifecycle.dart';

/// Authenticated pages are descendants of this gate: no route can bypass it.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  bool _register = false;
  bool _guest = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final auth = context.read<AuthProvider>();
    if (state == AppLifecycleState.resumed &&
        !auth.isBusy &&
        auth.status == AuthStatus.ready) {
      unawaited(auth.reloadProfile(keepCurrentProfile: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    switch (auth.status) {
      case AuthStatus.loading:
        return const Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Memuat akun…'),
              ],
            ),
          ),
        );
      case AuthStatus.profileError:
        return Scaffold(
          appBar: AppBar(title: const Text('EcoSpot')),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    auth.error ?? 'Profil belum dapat dimuat.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: auth.isBusy ? null : auth.reloadProfile,
                    child: const Text('Coba lagi'),
                  ),
                  TextButton(
                    onPressed: auth.isBusy ? null : auth.signOut,
                    child: const Text('Keluar'),
                  ),
                  if (context.watch<DraftProvider?>() != null &&
                      auth.sessionUserId != null)
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              DraftsScreen(authorId: auth.sessionUserId!),
                        ),
                      ),
                      icon: const Icon(Icons.cloud_off_outlined),
                      label: const Text('Lihat draf tersimpan'),
                    ),
                ],
              ),
            ),
          ),
        );
      case AuthStatus.signedOut:
        final guestService = context.read<GuestService?>();
        if (_guest && guestService != null) {
          return GuestHome(
            service: guestService,
            onAuthenticate: (register) {
              auth.clearError();
              setState(() {
                _guest = false;
                _register = register;
              });
            },
          );
        }
        return _register
            ? RegisterScreen(
                onLogin: () {
                  auth.clearError();
                  setState(() => _register = false);
                },
              )
            : LoginScreen(
                onGuest: guestService == null
                    ? null
                    : () => setState(() => _guest = true),
                onRegister: () {
                  auth.clearError();
                  setState(() => _register = true);
                },
              );
      case AuthStatus.ready:
        _guest = false;
        _register = false;
        return RealtimeRefresh(
          request: const LiveRequest.account(),
          viewerId: auth.profile!.id,
          refresh: () => auth.reloadProfile(keepCurrentProfile: true),
          canRefresh: () => !auth.isBusy,
          child: RoleHome(
            key: ValueKey(
              '${auth.profile!.id}:${auth.profile!.role.name}:${auth.profile!.wilayahId}',
            ),
            role: auth.profile!.role,
          ),
        );
    }
  }
}

class RoleHome extends StatefulWidget {
  const RoleHome({super.key, required this.role});
  final UserRole role;
  @override
  State<RoleHome> createState() => _RoleHomeState();
}

class _RoleHomeState extends State<RoleHome> {
  late int _tab = widget.role == UserRole.warga ? 0 : 1;
  @override
  Widget build(BuildContext context) {
    final service = context.read<ReportService?>();
    final readService = context.read<ReportReadService?>();
    final adminService = context.read<AdminService?>();
    final hasAdmin = adminService != null && widget.role == UserRole.admin;
    final officerService = context.read<OfficerService?>();
    final hasOfficer =
        officerService != null && widget.role == UserRole.petugas;
    final searchService = context.read<NominatimService?>();
    if (service == null && readService == null && !hasAdmin && !hasOfficer) {
      return _buildScaffold(context);
    }
    return MultiProvider(
      providers: [
        if (searchService != null)
          ChangeNotifierProvider(
            create: (_) => AddressSearchProvider(searchService),
          ),
        if (service != null)
          ChangeNotifierProvider(create: (_) => ReportProvider(service)),
        if (service != null)
          ChangeNotifierProvider(
            create: (_) => MapProvider(context.read<LocationService>()),
          ),
        if (readService != null)
          ChangeNotifierProvider(
            create: (_) => ReportHistoryProvider(readService),
          ),
        if (hasAdmin)
          ChangeNotifierProvider(
            create: (context) => AdminProvider(
              adminService,
              onReportChanged: (report) =>
                  context.read<ReportProvider?>()?.applyUpdated(report),
            ),
          ),
        if (hasOfficer)
          ChangeNotifierProvider(
            create: (context) => OfficerProvider(
              officerService,
              context.read<AuthProvider>().profile!.id,
              onReportChanged: (report) =>
                  context.read<ReportProvider?>()?.applyUpdated(report),
            ),
          ),
      ],
      child: DraftSyncLifecycle(
        refreshReports: true,
        child: Builder(builder: _buildScaffold),
      ),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final secondLabel = switch (widget.role) {
      UserRole.warga => 'Riwayat',
      UserRole.petugas => 'Tugas',
      UserRole.admin => 'Antrean',
      UserRole.verifikator => 'Verifikasi',
    };
    final secondPage = switch (widget.role) {
      UserRole.warga => const HistoryScreen(),
      UserRole.petugas => const TasksScreen(),
      UserRole.admin => const AdminDashboardScreen(),
      UserRole.verifikator => const VerifierQueueScreen(),
    };
    final title = _tab == 2
        ? 'Profil'
        : _tab == 0
        ? 'Peta'
        : widget.role == UserRole.admin
        ? 'Dashboard admin'
        : secondLabel;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: switch (_tab) {
        0 => const MapScreen(),
        1 => secondPage,
        _ => const ProfileScreen(),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.map_outlined),
            label: 'Peta',
          ),
          NavigationDestination(
            icon: const Icon(Icons.assignment_outlined),
            label: secondLabel,
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
