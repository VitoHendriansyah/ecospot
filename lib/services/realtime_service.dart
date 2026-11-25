import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

enum LiveConnection { connected, disconnected }

enum LiveScope { reports, detail, account }

class LiveRequest {
  const LiveRequest.reports() : scope = LiveScope.reports, reportId = null;
  const LiveRequest.account() : scope = LiveScope.account, reportId = null;
  const LiveRequest.detail(String id) : reportId = id, scope = LiveScope.detail;
  final LiveScope scope;
  final String? reportId;

  List<LiveTable> get tables => scope == LiveScope.account
      ? [const LiveTable('realtime_revision', PostgresChangeEvent.update)]
      : [
          LiveTable(
            'reports',
            PostgresChangeEvent.update,
            column: scope == LiveScope.detail ? 'id' : null,
            value: reportId,
          ),
          if (scope == LiveScope.reports)
            const LiveTable('reports', PostgresChangeEvent.insert),
          if (scope == LiveScope.detail) ...[
            LiveTable(
              'report_routing_logs',
              PostgresChangeEvent.insert,
              column: 'report_id',
              value: reportId,
            ),
            LiveTable(
              'status_logs',
              PostgresChangeEvent.insert,
              column: 'report_id',
              value: reportId,
            ),
            LiveTable(
              'comments',
              PostgresChangeEvent.insert,
              column: 'report_id',
              value: reportId,
            ),
            LiveTable(
              'comments',
              PostgresChangeEvent.update,
              column: 'report_id',
              value: reportId,
            ),
          ],
          // No report identity/data: only tells clients to reconcile access via RLS.
          const LiveTable('realtime_revision', PostgresChangeEvent.update),
        ];
}

class LiveTable {
  const LiveTable(this.table, this.event, {this.column, this.value});
  final String table;
  final PostgresChangeEvent event;
  final String? column;
  final String? value;
}

abstract interface class LiveSubscription {
  Future<void> cancel();
}

abstract interface class RealtimeService {
  LiveSubscription subscribe(
    LiveRequest request, {
    required void Function() onChange,
    required void Function(LiveConnection) onConnection,
  });
}

/// Uses the same authenticated client as REST. Payloads never become UI data.
class SupabaseRealtimeService implements RealtimeService {
  SupabaseRealtimeService(this._client);
  final SupabaseClient _client;
  int _channelId = 0;

  @override
  LiveSubscription subscribe(
    LiveRequest request, {
    required void Function() onChange,
    required void Function(LiveConnection) onConnection,
  }) {
    final viewer = _client.auth.currentUser?.id;
    if (viewer == null) throw StateError('No authenticated session');
    final channel = _client.channel('ecospot-live-${++_channelId}');
    final subscription = _SupabaseLiveSubscription(channel);
    bool valid() =>
        subscription.active && _client.auth.currentUser?.id == viewer;
    try {
      for (final table in request.tables) {
        channel.onPostgresChanges(
          event: table.event,
          schema: 'public',
          table: table.table,
          filter: table.column == null
              ? null
              : PostgresChangeFilter(
                  type: PostgresChangeFilterType.eq,
                  column: table.column!,
                  value: table.value!,
                ),
          callback: (_) {
            if (valid()) onChange();
          },
        );
      }
      channel.subscribe((status, _) {
        if (!valid()) return;
        onConnection(
          status == RealtimeSubscribeStatus.subscribed
              ? LiveConnection.connected
              : LiveConnection.disconnected,
        );
      });
      return subscription;
    } catch (_) {
      unawaited(subscription.cancel().catchError((Object _) {}));
      rethrow;
    }
  }
}

class _SupabaseLiveSubscription implements LiveSubscription {
  _SupabaseLiveSubscription(this.channel);
  final RealtimeChannel channel;
  bool active = true;
  @override
  Future<void> cancel() async {
    if (!active) return;
    active = false;
    // Also removes local channel/rejoin timers, even if server is unreachable.
    await channel.unsubscribe(const Duration(seconds: 2));
  }
}
