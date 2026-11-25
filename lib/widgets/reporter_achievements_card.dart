import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/reporter_stats.dart';
import '../providers/reporter_stats_provider.dart';
import '../services/reporter_stats_service.dart';

class ReporterAchievementsCard extends StatefulWidget {
  const ReporterAchievementsCard({
    super.key,
    required this.viewerId,
    this.service,
  });
  final String viewerId;
  final ReporterStatsService? service;

  @override
  State<ReporterAchievementsCard> createState() =>
      _ReporterAchievementsCardState();
}

class _ReporterAchievementsCardState extends State<ReporterAchievementsCard>
    with WidgetsBindingObserver {
  late ReporterStatsProvider _state;

  void _load() {
    _state = ReporterStatsProvider(widget.service, widget.viewerId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_state.refresh());
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didUpdateWidget(covariant ReporterAchievementsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewerId != widget.viewerId ||
        oldWidget.service != widget.service) {
      _state.dispose();
      _load();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_state.refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider.value(
    value: _state,
    child: const _AchievementsContent(),
  );
}

class _AchievementsContent extends StatelessWidget {
  const _AchievementsContent();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ReporterStatsProvider>();
    final stats = state.stats;
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.emoji_events_outlined, color: colors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Prestasi Pelapor',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Muat ulang prestasi',
                  onPressed: state.isLoading ? null : state.refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (state.isLoading)
              const LinearProgressIndicator(
                semanticsLabel: 'Memuat prestasi pelapor',
              ),
            if (state.error != null)
              Text(state.error!, style: TextStyle(color: colors.error)),
            if (stats != null) ...[
              Text(
                '${stats.totalPoints} poin',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text('${stats.verifiedReports} laporan terverifikasi'),
              const SizedBox(height: 12),
              for (final badge in ReporterBadge.values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        switch (badge) {
                          ReporterBadge.first => Icons.flag_outlined,
                          ReporterBadge.active =>
                            Icons.workspace_premium_outlined,
                          ReporterBadge.guardian => Icons.eco_outlined,
                        },
                        color: stats.earnedBadges.contains(badge)
                            ? colors.primary
                            : colors.onSurfaceVariant.withValues(alpha: .55),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          badge.label,
                          style: TextStyle(
                            color: stats.earnedBadges.contains(badge)
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                            fontWeight: stats.earnedBadges.contains(badge)
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                      if (stats.earnedBadges.contains(badge))
                        Icon(
                          Icons.check_circle_outline,
                          color: colors.primary,
                          semanticLabel: 'Diraih',
                        )
                      else
                        Icon(
                          Icons.lock_outline,
                          color: colors.onSurfaceVariant.withValues(alpha: .55),
                          semanticLabel: 'Belum diraih',
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                stats.nextBadge == null
                    ? 'Semua lencana telah diraih.'
                    : 'Kurang ${stats.remainingReports} laporan lagi untuk ${stats.nextBadge!.label}',
              ),
            ],
          ],
        ),
      ),
    );
  }
}
