import 'dart:async';

import 'package:ecospot/models/push_notice.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/notification_provider.dart';
import 'package:ecospot/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_provider_test.dart' show FakeAuthService;

const first = '00000000-0000-0000-0000-000000000001';
const second = '00000000-0000-0000-0000-000000000002';
const report = '10000000-0000-0000-0000-000000000001';
PushNotice notice(String recipient, [String event = 'status:1']) => PushNotice(
  id: '$recipient:$event',
  reportId: report,
  recipientId: recipient,
  title: 'Status laporan',
  body: 'Laporan diperbarui.',
);

class FakePush implements PushService {
  @override
  bool available = true;
  bool allowed = true;
  Object? failure;
  String? token = 'initial-token';
  Completer<String?>? tokenRequest;
  PushNotice? initial;
  final refreshed = StreamController<String>.broadcast(sync: true);
  final foreground = StreamController<PushNotice>.broadcast(sync: true);
  final opened = StreamController<PushNotice>.broadcast(sync: true);
  @override
  Stream<String> get tokenChanges => refreshed.stream;
  @override
  Stream<PushNotice> get foregroundMessages => foreground.stream;
  @override
  Stream<PushNotice> get openedMessages => opened.stream;
  @override
  Future<PushNotice?> initialMessage() async => initial;
  @override
  Future<bool> requestPermission() async => allowed;
  @override
  Future<String?> getToken() async {
    if (failure != null) throw failure!;
    return tokenRequest?.future ?? token;
  }

  Future<void> dispose() async {
    await refreshed.close();
    await foreground.close();
    await opened.close();
  }
}

class FakeTokens implements NotificationTokenService {
  final writes = <String>[];
  Completer<void>? pending;
  @override
  Future<void> saveNotificationToken(String userId, String token) async {
    writes.add('$userId:$token');
    await pending?.future;
  }
}

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeAuthService service;
  late AuthProvider auth;
  late FakePush push;
  late FakeTokens tokens;
  late NotificationProvider notifications;
  Future<void> start({String? id = first}) async {
    service = FakeAuthService(id: id);
    auth = AuthProvider(service);
    await auth.initialize();
    notifications = NotificationProvider(push, tokens, auth);
    await settle();
  }

  setUp(() {
    push = FakePush();
    tokens = FakeTokens();
  });
  tearDown(() async {
    notifications.dispose();
    auth.dispose();
    await service.events.close();
    await push.dispose();
  });
  test(
    'restored session saves token and refresh writes newest token',
    () async {
      await start();
      push.refreshed.add('fresh-token');
      await settle();
      expect(tokens.writes, ['$first:initial-token', '$first:fresh-token']);
      expect(notifications.message, contains('aktif'));
    },
  );
  test('permission denied leaves app usable and can be retried', () async {
    push.allowed = false;
    await start();
    expect(tokens.writes, isEmpty);
    expect(auth.status, AuthStatus.ready);
    expect(notifications.message, contains('Izin'));
    push.allowed = true;
    await notifications.enable();
    expect(tokens.writes, ['$first:initial-token']);
  });
  test('unconfigured Firebase and token error use friendly messages', () async {
    push.available = false;
    await start();
    expect(notifications.message, contains('belum dikonfigurasi'));
    push.available = true;
    push.failure = StateError('raw private details');
    await notifications.enable();
    expect(notifications.message, isNot(contains('raw')));
    expect(auth.status, AuthStatus.ready);
  });
  test(
    'logout waits pending token write and ignores refresh during logout',
    () async {
      tokens.pending = Completer<void>();
      await start();
      final logout = auth.signOut();
      await settle();
      expect(service.id, first);
      push.refreshed.add('must-not-save');
      tokens.pending!.complete();
      await logout;
      await settle();
      expect(service.id, isNull);
      expect(tokens.writes, ['$first:initial-token']);
      push.refreshed.add('signed-out');
      await settle();
      expect(tokens.writes.length, 1);
    },
  );
  test('pending getToken cannot save after logout starts', () async {
    push.tokenRequest = Completer<String?>();
    await start();
    final logout = auth.signOut();
    push.tokenRequest!.complete('late-token');
    await logout;
    expect(tokens.writes, isEmpty);
  });
  test('failed logout resumes token updates for existing session', () async {
    await start();
    service.failLogout = true;
    await auth.signOut();
    await settle();
    push.refreshed.add('after-failed-logout');
    await settle();
    expect(auth.status, AuthStatus.ready);
    expect(tokens.writes.last, '$first:after-failed-logout');
  });
  test(
    'account switch during token request saves only current account',
    () async {
      push.tokenRequest = Completer<String?>();
      await start();
      service.id = second;
      service.events.add(second);
      await settle();
      push.tokenRequest!.complete('current-token');
      await settle();
      await settle();
      expect(tokens.writes, ['$second:current-token']);
    },
  );
  test('terminated tap waits for login, then consumed once', () async {
    push.initial = notice(first);
    await start(id: null);
    expect(notifications.takeOpen(), isNull);
    service.id = first;
    service.events.add(first);
    await settle();
    expect(notifications.takeOpen()?.reportId, report);
    push.opened.add(notice(first));
    expect(notifications.takeOpen(), isNull);
  });
  test(
    'old-account taps and foreground ignored, current foreground opens detail',
    () async {
      await start();
      push.opened.add(notice(second));
      push.foreground.add(notice(second));
      expect(notifications.pendingOpen, isNull);
      expect(notifications.foreground, isNull);
      push.foreground.add(notice(first));
      notifications.open(notifications.foreground!);
      expect(notifications.takeOpen()?.reportId, report);
      await auth.signOut();
      expect(notifications.pendingOpen, isNull);
      expect(notifications.foreground, isNull);
    },
  );
  test(
    'invalid IDs and missing recipient rejected before navigation',
    () async {
      await start();
      expect(PushNotice.parse({'report_id': report, 'event_id': 'x'}), isNull);
      expect(
        PushNotice.parse({
          'report_id': '../bad',
          'recipient_id': first,
          'event_id': 'x',
        }),
        isNull,
      );
      expect(
        PushNotice.parse({
          'report_id': report,
          'recipient_id': first,
          'event_id': 'x',
        })?.reportId,
        report,
      );
    },
  );
}
