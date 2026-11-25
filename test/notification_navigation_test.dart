import 'package:ecospot/core/router/notification_app.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/notification_provider.dart';
import 'package:ecospot/screens/report/detail_screen.dart';
import 'package:ecospot/services/report_read_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'auth_provider_test.dart' show FakeAuthService;
import 'notification_provider_test.dart'
    show FakePush, FakeTokens, first, notice, report;
import 'report_read_provider_test.dart' show FakeReadService;

void main() {
  Future<(FakePush, AuthProvider, FakeReadService)> start(
    WidgetTester tester, {
    bool terminated = false,
  }) async {
    final service = FakeAuthService(id: first);
    final auth = AuthProvider(service);
    await auth.initialize();
    final push = FakePush();
    if (terminated) push.initial = notice(first);
    final notifications = NotificationProvider(push, FakeTokens(), auth);
    final read = FakeReadService()..failDetail = true;
    addTearDown(() async {
      notifications.dispose();
      auth.dispose();
      await service.events.close();
      await push.dispose();
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: notifications),
          Provider<ReportReadService>.value(value: read),
        ],
        child: const NotificationApp(home: Scaffold(body: Text('Beranda'))),
      ),
    );
    await tester.pumpAndSettle();
    return (push, auth, read);
  }

  testWidgets(
    'cold-start tap pushes protected detail with correct ID after navigator ready',
    (tester) async {
      final (_, _, read) = await start(tester, terminated: true);
      final page = tester.widget<ReportDetailPage>(
        find.byType(ReportDetailPage),
      );
      expect(page.reportId, report);
      expect(page.viewerId, first);
      expect(read.detailCalls, 1);
    },
  );
  testWidgets(
    'background tap opens detail; duplicate delivery does not push another route',
    (tester) async {
      final (push, _, read) = await start(tester);
      push.opened.add(notice(first));
      await tester.pumpAndSettle();
      expect(find.byType(ReportDetailPage), findsOneWidget);
      push.opened.add(notice(first));
      await tester.pumpAndSettle();
      expect(read.detailCalls, 1);
    },
  );
  testWidgets('foreground offers Buka action which opens protected detail', (
    tester,
  ) async {
    final (push, _, read) = await start(tester);
    push.foreground.add(notice(first));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.byType(ReportDetailPage), findsNothing);
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ReportDetailPage>(find.byType(ReportDetailPage)).reportId,
      report,
    );
    expect(read.detailCalls, 1);
  });
}
