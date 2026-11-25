import 'dart:async';

import 'package:ecospot/providers/live_refresh_controller.dart';
import 'package:ecospot/services/realtime_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/testing.dart';

import 'auth_service_test.dart' show clientFor;

class FakeLiveSubscription implements LiveSubscription {
  FakeLiveSubscription(this.request, this.onChange, this.onConnection);
  final LiveRequest request;
  final void Function() onChange;
  final void Function(LiveConnection) onConnection;
  bool active = true;
  int cancellations = 0;
  void change() {
    if (active) onChange();
  }

  void join() {
    if (active) onConnection(LiveConnection.connected);
  }

  void offline() {
    if (active) onConnection(LiveConnection.disconnected);
  }

  @override
  Future<void> cancel() async {
    active = false;
    cancellations++;
  }
}

class FakeRealtime implements RealtimeService {
  bool autoJoin = true;
  Object? failure;
  final subscriptions = <FakeLiveSubscription>[];
  int get active => subscriptions.where((s) => s.active).length;
  FakeLiveSubscription get last => subscriptions.last;
  @override
  LiveSubscription subscribe(
    LiveRequest request, {
    required void Function() onChange,
    required void Function(LiveConnection) onConnection,
  }) {
    if (failure != null) throw failure!;
    final subscription = FakeLiveSubscription(request, onChange, onConnection);
    subscriptions.add(subscription);
    if (autoJoin) scheduleMicrotask(subscription.join);
    return subscription;
  }
}

void main() {
  test(
    'SDK adapter rejects anonymous subscription before opening any connection',
    () async {
      final client = clientFor(
        MockClient((_) async => throw StateError('Unexpected HTTP')),
      );
      addTearDown(client.dispose);
      expect(
        () => SupabaseRealtimeService(client).subscribe(
          const LiveRequest.reports(),
          onChange: () {},
          onConnection: (_) {},
        ),
        throwsStateError,
      );
    },
  );
  test('plans filter only opened detail and never request unfiltered DELETE payloads', () {
    final list = const LiveRequest.reports().tables;
    expect(
      list.where((t) => t.table == 'reports').map((t) => t.event).toSet(),
      {PostgresChangeEvent.insert, PostgresChangeEvent.update},
    );
    final detail = const LiveRequest.detail('opened-report').tables;
    for (final table in detail.where((t) => t.table != 'realtime_revision')) {
      expect(table.value, 'opened-report');
      expect(table.column, table.table == 'reports' ? 'id' : 'report_id');
    }
    expect(
      [...list, ...detail].any(
        (t) =>
            t.event == PostgresChangeEvent.delete ||
            t.event == PostgresChangeEvent.all,
      ),
      isFalse,
    );
    expect(detail.where((t) => t.table == 'realtime_revision'), hasLength(1));
  });

  testWidgets(
    'join catches up, bursts coalesce, busy work is deferred without losing events',
    (tester) async {
      final service = FakeRealtime();
      var reads = 0;
      var busy = false;
      Completer<void>? pending;
      final controller = LiveRefreshController(
        service,
        const LiveRequest.reports(),
        refresh: () async {
          reads++;
          if (pending != null) await pending.future;
        },
        canRefresh: () => !busy,
      );
      addTearDown(controller.dispose);
      controller.start();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(reads, 1);
      busy = true;
      for (var n = 0; n < 10; n++) {
        service.last.change();
      }
      await tester.pump(const Duration(milliseconds: 300));
      expect(reads, 1);
      busy = false;
      pending = Completer();
      await tester.pump(const Duration(milliseconds: 300));
      expect(reads, 2);
      service.last.change();
      await tester.pump(const Duration(milliseconds: 300));
      expect(reads, 2);
      pending.complete();
      pending = null;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(reads, 3);
      controller.stop();
      expect(service.active, 0);
    },
  );

  testWidgets(
    'disconnect retries, reconnect catches up, old callbacks and stopped retries ignored',
    (tester) async {
      final service = FakeRealtime();
      var reads = 0;
      final controller = LiveRefreshController(
        service,
        const LiveRequest.reports(),
        refresh: () async {
          reads++;
        },
        canRefresh: () => true,
      );
      addTearDown(controller.dispose);
      controller.start();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final old = service.last;
      old.offline();
      expect(service.active, 0);
      expect(controller.message, contains('Menyambung ulang'));
      old.onChange();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(service.subscriptions, hasLength(2));
      expect(service.active, 1);
      expect(reads, 2);
      expect(controller.message, isNull);
      controller.stop();
      service.last.onChange();
      service.last.onConnection(LiveConnection.disconnected);
      await tester.pump(const Duration(seconds: 40));
      expect(service.active, 0);
      expect(service.subscriptions, hasLength(2));
      expect(reads, 2);
    },
  );

  testWidgets(
    'subscription failure retries with bounded backoff and no raw error',
    (tester) async {
      final service = FakeRealtime()..failure = StateError('private details');
      final controller = LiveRefreshController(
        service,
        const LiveRequest.reports(),
        refresh: () async {},
        canRefresh: () => true,
      );
      controller.start();
      expect(controller.message, isNot(contains('private details')));
      service.failure = null;
      await tester.pump(const Duration(seconds: 1));
      expect(service.active, 1);
      controller.dispose();
      await tester.pump(const Duration(seconds: 40));
      expect(service.active, 0);
    },
  );
}
