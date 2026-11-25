import 'package:ecospot/core/router/app_route_observer.dart';
import 'package:ecospot/services/realtime_service.dart';
import 'package:ecospot/widgets/realtime_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'realtime_controller_test.dart' show FakeRealtime;

void main() {
  testWidgets(
    'push/pop, background/resume and unmount close subscription; offline banner preserves input',
    (tester) async {
      final live = FakeRealtime();
      var reads = 0;
      await tester.pumpWidget(
        Provider<RealtimeService>.value(
          value: live,
          child: MaterialApp(
            navigatorObservers: [appRouteObserver],
            home: Builder(
              builder: (context) => Scaffold(
                body: RealtimeRefresh(
                  request: const LiveRequest.reports(),
                  viewerId: 'one',
                  refresh: () async {
                    reads++;
                  },
                  canRefresh: () => true,
                  child: Column(
                    children: [
                      const TextField(key: ValueKey('draft')),
                      FilledButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const Scaffold(body: Text('Covered page')),
                          ),
                        ),
                        child: const Text('Next'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 300));
      expect(live.active, 1);
      await tester.enterText(find.byType(TextField), 'Komentar belum dikirim');
      live.last.offline();
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller,
        isNull,
      );
      expect(find.text('Komentar belum dikirim'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Komentar belum dikirim'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(live.active, 0);
      Navigator.of(tester.element(find.text('Covered page'))).pop();
      await tester.pumpAndSettle();
      expect(live.active, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(live.active, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 300));
      expect(live.active, 1);
      expect(reads, greaterThanOrEqualTo(2));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 40));
      expect(live.active, 0);
    },
  );

  testWidgets(
    'changing viewer/report and access loss close old subscriptions',
    (tester) async {
      final live = FakeRealtime();
      final viewer = ValueNotifier('first');
      final enabled = ValueNotifier(true);
      addTearDown(viewer.dispose);
      addTearDown(enabled.dispose);
      await tester.pumpWidget(
        Provider<RealtimeService>.value(
          value: live,
          child: MaterialApp(
            navigatorObservers: [appRouteObserver],
            home: Scaffold(
              body: ValueListenableBuilder(
                valueListenable: viewer,
                builder: (_, id, _) => ValueListenableBuilder(
                  valueListenable: enabled,
                  builder: (_, value, _) => RealtimeRefresh(
                    viewerId: id,
                    request: LiveRequest.detail(id),
                    enabled: value,
                    refresh: () async {},
                    canRefresh: () => true,
                    child: const Text('Detail'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final old = live.last;
      viewer.value = 'second';
      await tester.pumpAndSettle();
      expect(old.active, isFalse);
      expect(live.active, 1);
      expect(live.last.request.reportId, 'second');
      enabled.value = false;
      await tester.pumpAndSettle();
      expect(live.active, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 40));
    },
  );
}
