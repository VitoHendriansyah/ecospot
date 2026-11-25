import 'dart:async';

import 'package:ecospot/core/theme/app_theme.dart';
import 'package:ecospot/main.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/reporter_stats.dart';
import 'package:ecospot/providers/reporter_stats_provider.dart';
import 'package:ecospot/services/reporter_stats_service.dart';
import 'package:ecospot/widgets/reporter_achievements_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_provider_test.dart' show FakeAuthService;

Map<String, dynamic> statsRow({
  String owner = 'warga',
  int points = 42,
  int verified = 3,
  List<String> badges = const ['pelapor_pertama'],
  String? next = 'pelapor_aktif',
  int remaining = 2,
}) => {
  'reporter_id': owner,
  'total_points': points,
  'verified_reports': verified,
  'earned_badges': badges,
  'next_badge': next,
  'remaining_reports': remaining,
};

class FakeReporterStats implements ReporterStatsService {
  ReporterStats result = ReporterStats.fromJson(statsRow());
  Completer<ReporterStats>? pending;
  Object? failure;
  int calls = 0;
  @override
  Future<ReporterStats> loadReporterStats() async {
    calls++;
    if (failure != null) throw failure!;
    return pending?.future ?? result;
  }
}

void main() {
  test('model preserves server totals, earned badges and progress without awarding locally', () {
    final stats = ReporterStats.fromJson(statsRow());
    expect(stats.totalPoints, 42);
    expect(stats.verifiedReports, 3);
    expect(stats.earnedBadges, [ReporterBadge.first]);
    expect(stats.nextBadge, ReporterBadge.active);
    expect(stats.remainingReports, 2);
    final all = ReporterStats.fromJson(
      statsRow(
        next: null,
        remaining: 0,
        badges: ReporterBadge.values.map((b) => b.code).toList(),
      ),
    );
    expect(all.earnedBadges, ReporterBadge.values);
    expect(all.nextBadge, isNull);
  });

  test(
    'provider prevents overlapping loads and retries friendly failures',
    () async {
      final fake = FakeReporterStats()..pending = Completer();
      final state = ReporterStatsProvider(fake, 'warga');
      addTearDown(state.dispose);
      final first = state.refresh();
      await state.refresh();
      expect(fake.calls, 1);
      expect(state.isLoading, isTrue);
      fake.pending!.complete(fake.result);
      await first;
      expect(state.stats, same(fake.result));
      fake.failure = const ReporterStatsFailure(
        'Prestasi belum dapat dimuat. Coba lagi.',
      );
      await state.refresh();
      expect(state.error, 'Prestasi belum dapat dimuat. Coba lagi.');
      expect(state.stats!.totalPoints, 42);
      fake.failure = null;
      fake.pending = null;
      await state.refresh();
      expect(state.error, isNull);
    },
  );

  test(
    'wrong-account result and late result after disposal cannot become visible',
    () async {
      final fake = FakeReporterStats();
      final state = ReporterStatsProvider(fake, 'other');
      await state.refresh();
      expect(state.stats, isNull);
      expect(state.error, contains('Sesi berubah'));
      state.dispose();
      fake.pending = Completer();
      final disposed = ReporterStatsProvider(fake, 'warga');
      final request = disposed.refresh();
      disposed.dispose();
      fake.pending!.complete(fake.result);
      await request;
      expect(disposed.stats, isNull);
    },
  );

  testWidgets(
    'card handles loading, retry, locked badges and all badges complete',
    (tester) async {
      final fake = FakeReporterStats()..pending = Completer();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReporterAchievementsCard(viewerId: 'warga', service: fake),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton &&
                    widget.tooltip == 'Muat ulang prestasi',
              ),
            )
            .onPressed,
        isNull,
      );
      fake.pending!.completeError(
        const ReporterStatsFailure('Koneksi terganggu. Coba lagi.'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Koneksi terganggu. Coba lagi.'), findsOneWidget);
      fake.pending = null;
      await tester.tap(find.byTooltip('Muat ulang prestasi'));
      await tester.pumpAndSettle();
      expect(find.text('42 poin'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsNWidgets(2));
      expect(
        find.text('Kurang 2 laporan lagi untuk Pelapor Aktif'),
        findsOneWidget,
      );
      fake.result = ReporterStats.fromJson(
        statsRow(
          verified: 15,
          next: null,
          remaining: 0,
          badges: ReporterBadge.values.map((b) => b.code).toList(),
        ),
      );
      await tester.tap(find.byTooltip('Muat ulang prestasi'));
      await tester.pumpAndSettle();
      expect(find.text('Semua lencana telah diraih.'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'warga achievements fit small Profile and keep logout fixed in $brightness',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final backend = FakeAuthService(id: 'warga');
        addTearDown(backend.events.close);
        final fake = FakeReporterStats();
        await tester.pumpWidget(
          EcoSpotApp(authService: backend, reporterStatsService: fake),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Profil'));
        await tester.pumpAndSettle();
        expect(fake.calls, 1);
        expect(find.text('Prestasi Pelapor'), findsOneWidget);
        expect(find.text('42 poin'), findsOneWidget);
        final logout = find.widgetWithText(OutlinedButton, 'Keluar');
        final rect = tester.getRect(logout);
        expect(
          rect.bottom,
          lessThan(tester.getTopLeft(find.byType(NavigationBar)).dy),
        );
        await tester.scrollUntilVisible(find.text('Penjaga Lingkungan'), 150);
        expect(find.text('3 laporan terverifikasi'), findsOneWidget);
        expect(find.text('Pelapor Pertama'), findsOneWidget);
        expect(find.text('Pelapor Aktif'), findsOneWidget);
        final locked = tester.widget<Icon>(
          find.byIcon(Icons.lock_outline).first,
        );
        final colorScheme = Theme.of(tester.element(logout)).colorScheme;
        expect(
          locked.color,
          colorScheme.onSurfaceVariant.withValues(alpha: .55),
        );
        await tester.scrollUntilVisible(find.text('Kebijakan data'), 150);
        await tester.tap(find.text('Kebijakan data'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Nama dan peran digunakan'), findsOneWidget);
        expect(tester.getRect(logout), rect);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final role in [UserRole.petugas, UserRole.admin]) {
    testWidgets('achievements hidden with no stats request for ${role.name}', (
      tester,
    ) async {
      final backend = FakeAuthService(id: role.name, role: role);
      addTearDown(backend.events.close);
      final fake = FakeReporterStats();
      await tester.pumpWidget(
        EcoSpotApp(authService: backend, reporterStatsService: fake),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      expect(find.text('Prestasi Pelapor'), findsNothing);
      expect(fake.calls, 0);
      expect(find.text('Tampilan'), findsOneWidget);
    });
  }
}
