import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/constants/app_config.dart';
import '../models/push_notice.dart';

abstract interface class PushService {
  bool get available;
  Stream<String> get tokenChanges;
  Stream<PushNotice> get foregroundMessages;
  Stream<PushNotice> get openedMessages;
  Future<PushNotice?> initialMessage();
  Future<bool> requestPermission();
  Future<String?> getToken();
}

abstract interface class NotificationTokenService {
  Future<void> saveNotificationToken(String userId, String token);
}

class NotificationFailure implements Exception {
  const NotificationFailure(this.message);
  final String message;
}

@pragma('vm:entry-point')
Future<void> handleBackgroundNotification(RemoteMessage message) async {
  // Android displays the notification payload. Navigation waits for a tap.
  try {
    await Firebase.initializeApp().timeout(AppConfig.networkTimeout);
  } catch (_) {
    // No UI is available in the background isolate; no credentials are logged.
  }
}

class NotificationService implements PushService {
  NotificationService._(this._messaging);
  final FirebaseMessaging? _messaging;

  static Future<NotificationService> create() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return NotificationService._(null);
    }
    try {
      await Firebase.initializeApp().timeout(AppConfig.networkTimeout);
      FirebaseMessaging.onBackgroundMessage(handleBackgroundNotification);
      return NotificationService._(FirebaseMessaging.instance);
    } catch (_) {
      return NotificationService._(null);
    }
  }

  @override
  bool get available => _messaging != null;
  @override
  Stream<String> get tokenChanges =>
      _messaging?.onTokenRefresh ?? const Stream.empty();
  Stream<PushNotice> _notices(Stream<RemoteMessage> stream) => stream
      .map(
        (message) => PushNotice.parse(
          message.data,
          title: message.notification?.title,
          body: message.notification?.body,
        ),
      )
      .where((notice) => notice != null)
      .cast<PushNotice>();
  @override
  Stream<PushNotice> get foregroundMessages =>
      available ? _notices(FirebaseMessaging.onMessage) : const Stream.empty();
  @override
  Stream<PushNotice> get openedMessages => available
      ? _notices(FirebaseMessaging.onMessageOpenedApp)
      : const Stream.empty();

  Future<T> _request<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(AppConfig.networkTimeout);
    } catch (_) {
      throw const NotificationFailure(
        'Notifikasi belum dapat disiapkan. Periksa internet dan coba lagi.',
      );
    }
  }

  @override
  Future<PushNotice?> initialMessage() => _request(() async {
    final message = await _messaging?.getInitialMessage();
    return message == null
        ? null
        : PushNotice.parse(
            message.data,
            title: message.notification?.title,
            body: message.notification?.body,
          );
  });
  @override
  Future<bool> requestPermission() => _request(() async {
    final settings = await _messaging?.requestPermission();
    return settings?.authorizationStatus == AuthorizationStatus.authorized ||
        settings?.authorizationStatus == AuthorizationStatus.provisional;
  });
  @override
  Future<String?> getToken() => _request(() async => _messaging?.getToken());
}
