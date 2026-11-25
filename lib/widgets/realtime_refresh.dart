import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/router/app_route_observer.dart';
import '../providers/live_refresh_controller.dart';
import '../services/realtime_service.dart';

class RealtimeRefresh extends StatefulWidget {
  const RealtimeRefresh({
    super.key,
    required this.request,
    required this.viewerId,
    required this.refresh,
    required this.canRefresh,
    required this.child,
    this.enabled = true,
  });
  final LiveRequest request;
  final String viewerId;
  final Future<void> Function() refresh;
  final bool Function() canRefresh;
  final Widget child;
  final bool enabled;
  @override
  State<RealtimeRefresh> createState() => _RealtimeRefreshState();
}

class _RealtimeRefreshState extends State<RealtimeRefresh>
    with WidgetsBindingObserver, RouteAware {
  RealtimeService? _service;
  LiveRefreshController? _controller;
  PageRoute<dynamic>? _route;
  bool _visible = true;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  void _create() {
    _controller?.dispose();
    final service = _service;
    _controller = service == null
        ? null
        : LiveRefreshController(
            service,
            widget.request,
            refresh: () => widget.refresh(),
            canRefresh: () => widget.canRefresh(),
          );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final service = context.watch<RealtimeService?>();
    if (service != _service) {
      _service = service;
      _create();
    }
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _route) {
      appRouteObserver.unsubscribe(this);
      _route = route;
      _visible = route.isCurrent;
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didUpdateWidget(covariant RealtimeRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewerId != widget.viewerId ||
        oldWidget.request.scope != widget.request.scope ||
        oldWidget.request.reportId != widget.request.reportId) {
      _create();
    } else if (oldWidget.enabled != widget.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sync();
      });
    }
  }

  void _sync() {
    if (_visible && _foreground && widget.enabled) {
      _controller?.start();
    } else {
      _controller?.stop();
    }
  }

  @override
  void didPushNext() {
    _visible = false;
    _sync();
  }

  @override
  void didPopNext() {
    _visible = true;
    _sync();
  }

  @override
  void didPush() {
    _visible = _route?.isCurrent ?? true;
  }

  @override
  void didPop() {
    _visible = false;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    appRouteObserver.unsubscribe(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return widget.child;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final message = controller.message;
        final colors = Theme.of(context).colorScheme;
        return Column(
          children: [
            if (message != null)
              Material(
                color: colors.surfaceContainerHighest,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    message,
                    style: TextStyle(color: colors.onSurface),
                  ),
                ),
              ),
            Expanded(key: const ValueKey('live-content'), child: widget.child),
          ],
        );
      },
    );
  }
}
