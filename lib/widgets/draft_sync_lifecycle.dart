import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../providers/draft_provider.dart';
import '../providers/report_history_provider.dart';
import '../providers/report_provider.dart';

class DraftSyncLifecycle extends StatefulWidget {
  const DraftSyncLifecycle({
    super.key,
    required this.child,
    this.refreshReports = false,
  });
  final Widget child;
  final bool refreshReports;
  @override
  State<DraftSyncLifecycle> createState() => _DraftSyncLifecycleState();
}

class _DraftSyncLifecycleState extends State<DraftSyncLifecycle>
    with WidgetsBindingObserver {
  DraftProvider? _drafts;
  int _completed = 0;
  @override
  void initState() {
    super.initState();
    if (!widget.refreshReports) WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final drafts = context.read<DraftProvider?>();
    if (_drafts == drafts) return;
    _drafts?.removeListener(_changed);
    _drafts = drafts;
    _completed = drafts?.completed ?? 0;
    _drafts?.addListener(_changed);
  }

  void _changed() {
    final completed = _drafts?.completed ?? 0;
    if (!widget.refreshReports || completed == _completed || !mounted) return;
    _completed = completed;
    unawaited(context.read<ReportProvider?>()?.refresh());
    unawaited(context.read<ReportHistoryProvider?>()?.refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_drafts?.resume());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _drafts?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
