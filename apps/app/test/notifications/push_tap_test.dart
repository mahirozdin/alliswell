import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alliswell/src/app.dart';
import 'package:alliswell/src/core/firebase/push_messaging.dart';
import 'package:alliswell/src/core/kv/local_kv.dart';
import 'package:alliswell/src/core/retry.dart';
import 'package:alliswell/src/features/auth/data/auth_api.dart';
import 'package:alliswell/src/features/auth/data/secret_store.dart';
import 'package:alliswell/src/features/auth/data/token_storage.dart';
import 'package:alliswell/src/features/auth/providers.dart';
import 'package:alliswell/src/features/devices/providers.dart';
import 'package:alliswell/src/i18n/i18n.dart';
import 'package:alliswell/src/notifications/alarm_log.dart';
import 'package:alliswell/src/notifications/gateway.dart';
import 'package:alliswell/src/notifications/gateway_local.dart';
import 'package:alliswell/src/notifications/providers.dart';
import 'package:alliswell/src/router.dart';
import 'package:alliswell/src/sync/providers.dart';

import '../features/auth/test_support.dart';
import '../features/projects/fake_api.dart';
import '../support/sync_overrides.dart';

const _task = '01J0000000000000000000TASK';

/// The real gateway's queue with no plugin behind it.
class _QueueGateway extends LocalNotificationsGateway {
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> requestPermissions() async => true;
  @override
  Future<AlarmSupport> alarmSupport() async => const AlarmSupport(
    notificationsEnabled: true,
    criticalAlertsEnabled: false,
  );
  @override
  Future<Set<int>> pendingIds() async => {};
  @override
  Future<void> cancelAll() async {}
  @override
  Future<List<ActiveAlarmNotification>> activeNotifications() async => const [];
}

class _Fcm implements FirebaseMessaging {
  _Fcm(this.initial);

  final RemoteMessage? initial;

  @override
  Future<RemoteMessage?> getInitialMessage() async => initial;
  @override
  Future<String?> getToken({
    String? vapidKey,
    String? serviceWorkerScriptPath,
  }) async => null;
  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
  @override
  Future<void> deleteToken() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('unexpected ${invocation.memberName}');
}

/// A log that takes its time, like the first write into a cold database.
class _SlowLog extends AlarmLog {
  _SlowLog(super.db);

  @override
  Future<void> record({
    required String event,
    required String lane,
    String? kind,
    int? slotIndex,
    bool urgent = false,
    String? sound,
    String? level,
    DateTime? fireAt,
    String? taskId,
    String? reminderId,
    String? detail,
    DateTime? at,
  }) => Future<void>.delayed(const Duration(milliseconds: 300));
}

RemoteMessage _push(Map<String, dynamic> data, {String id = 'm1'}) =>
    RemoteMessage(messageId: id, data: data);

/// OPH-503 — a tap on the server's visible push, through the whole app.
void main() {
  late StreamController<RemoteMessage> opened;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AwI18n.instance.setActiveCached(const Locale('en'));
    await localKv.removeWhere((_) => true);
    opened = StreamController<RemoteMessage>.broadcast(sync: true);
  });
  tearDown(() => opened.close());

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    required bool signedIn,
    RemoteMessage? launchedBy,
    bool slowLog = false,
  }) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = InMemorySecretStore();
    if (signedIn) await TokenStorage(store).save(fakeSession());
    final api = FakeApi();
    await tester.pumpWidget(
      ProviderScope(
        retry: awRetry,
        overrides: [
          ...syncTestOverrides(notificationsGateway: _QueueGateway()),
          pushMessagingProvider.overrideWithValue(
            AwPushMessaging(
              plugin: _Fcm(launchedBy),
              opened: opened.stream,
              isWeb: false,
              isConfigured: () => true,
              platformId: 'android',
            ),
          ),
          if (slowLog)
            alarmLogProvider.overrideWith(
              (ref) => _SlowLog(ref.watch(databaseProvider)),
            ),
          secretStoreProvider.overrideWithValue(store),
          authApiProvider.overrideWith(
            (ref) => AuthApi(
              fakeDio(
                FakeHttpClientAdapter(
                  (options, body) async =>
                      options.path == '/api/v1/auth/providers'
                      ? jsonBody(200, {'google': false, 'apple': false})
                      : jsonBody(200, sessionJson()),
                ),
              ),
            ),
          ),
          apiClientProvider.overrideWithValue(
            fakeDio(FakeHttpClientAdapter(api.handle)),
          ),
        ],
        child: const AllisWellApp(),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(AllisWellApp)));
  }

  /// Every location on the stack, the shell's own first.
  List<String> stack(ProviderContainer container) => [
    for (final m
        in container
            .read(routerProvider)
            .routerDelegate
            .currentConfiguration
            .matches)
      m.matchedLocation,
  ];

  testWidgets('cold start, signed in: the task is open, once', (tester) async {
    final container = await pumpApp(
      tester,
      signedIn: true,
      launchedBy: _push({'taskId': _task}),
    );
    expect(stack(container).where((l) => l == '/tasks/$_task'), hasLength(1));
  });

  // A stored setting that differs from its default arrives after the first
  // build and rebuilds the scheduler while it is handling the launch tap.
  testWidgets('cold start with private notifications on: the tap is not lost', (
    tester,
  ) async {
    await localKv.set('notification_privacy', 'true');
    final container = await pumpApp(
      tester,
      signedIn: true,
      launchedBy: _push({'taskId': _task}),
    );
    expect(container.read(notificationPrivacyProvider), isTrue);
    expect(stack(container).where((l) => l == '/tasks/$_task'), hasLength(1));
  });

  testWidgets('cold start, signed out: the task opens after the sign-in', (
    tester,
  ) async {
    final container = await pumpApp(
      tester,
      signedIn: false,
      launchedBy: _push({'taskId': _task}),
    );
    expect(find.text('Sign in to your account'), findsOneWidget);

    await tester.runAsync(
      () => container
          .read(authControllerProvider.notifier)
          .login(email: 'mahir@example.com', password: 'correct horse battery'),
    );
    await tester.pumpAndSettle();
    expect(stack(container).where((l) => l == '/tasks/$_task'), hasLength(1));
  });

  testWidgets('a setting changed while the tap is handled: still opens', (
    tester,
  ) async {
    final container = await pumpApp(tester, signedIn: true, slowLog: true);
    opened.add(_push({'taskId': _task}));
    await container.read(notificationPrivacyProvider.notifier).set(true);
    await tester.pump(); // the rebuild
    await tester.pump(const Duration(seconds: 1)); // the log write
    await tester.pumpAndSettle();
    expect(stack(container).where((l) => l == '/tasks/$_task'), hasLength(1));
  });

  testWidgets(
    'the app already open: a task, then Home for a push without one',
    (tester) async {
      final container = await pumpApp(tester, signedIn: true);
      opened.add(_push({'taskId': _task}));
      await tester.pumpAndSettle();
      expect(stack(container).last, '/tasks/$_task');

      opened.add(_push({'taskId': 'not an id'}, id: 'm2'));
      await tester.pumpAndSettle();
      // Home itself, not a second Home on top of the task.
      expect(stack(container), hasLength(1));
      expect(
        container
            .read(routerProvider)
            .routerDelegate
            .currentConfiguration
            .uri
            .path,
        '/home',
      );
    },
  );
}
