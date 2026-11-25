import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/notification_provider.dart';
import '../../screens/report/detail_screen.dart';
import '../../services/report_read_service.dart';
import '../theme/app_theme.dart';
import 'app_route_observer.dart';

class NotificationApp extends StatefulWidget {
  const NotificationApp({super.key, required this.home});
  final Widget home;
  @override
  State<NotificationApp> createState() => _NotificationAppState();
}

class _NotificationAppState extends State<NotificationApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  bool _scheduled = false;
  String? _lastUserId;

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final notifications = context.read<NotificationProvider?>();
      final auth = context.read<AuthProvider?>();
      final read = context.read<ReportReadService?>();
      if (notifications == null || auth == null) return;
      if (auth.profile?.id != _lastUserId) {
        _lastUserId = auth.profile?.id;
        _messenger.currentState?.clearSnackBars();
      }
      final foreground = notifications.foreground;
      if (foreground != null && _messenger.currentState != null) {
        notifications.dismissForeground();
        _messenger.currentState!.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('${foreground.title}\n${foreground.body}'),
            duration: const Duration(seconds: 8),
            action: SnackBarAction(
              label: 'Buka',
              onPressed: () => notifications.open(foreground),
            ),
          ),
        );
      }
      if (read == null || _navigator.currentState == null) return;
      final notice = notifications.takeOpen();
      final profile = auth.profile;
      if (notice == null || profile == null) return;
      _navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => ReportDetailPage(
            reportId: notice.reportId,
            viewerId: profile.id,
            viewerRole: profile.role,
            service: read,
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    context.watch<NotificationProvider?>();
    context.watch<AuthProvider?>();
    _schedule();
    return MaterialApp(
      title: 'EcoSpot',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: context.watch<ThemeProvider?>()?.mode ?? ThemeMode.system,
      // Apply an explicit selection immediately, including routes/dialogs in place.
      themeAnimationDuration: Duration.zero,
      navigatorKey: _navigator,
      navigatorObservers: [appRouteObserver],
      scaffoldMessengerKey: _messenger,
      home: widget.home,
    );
  }
}
