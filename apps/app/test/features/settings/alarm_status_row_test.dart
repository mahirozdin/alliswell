import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alliswell/src/app.dart';
import 'package:alliswell/src/core/retry.dart';
import 'package:alliswell/src/features/auth/data/secret_store.dart';
import 'package:alliswell/src/features/auth/data/token_storage.dart';
import 'package:alliswell/src/features/auth/providers.dart';
import 'package:alliswell/src/notifications/gateway.dart';

import '../../support/fake_notifications.dart';
import '../../support/sync_overrides.dart';
import '../auth/test_support.dart';
import '../projects/fake_api.dart';
import 'settings_nav.dart';

/// A browser that has not been asked yet, and says yes when the test lets it.
///
/// Not "yes on the first ask": the scheduler asks by itself at the first alarm,
/// and that ask must not be the one that fixes it.
class _AskableBrowser extends FakeNotificationsGateway {
  bool grantOnAsk = false;
  bool allowed = false;

  @override
  Future<bool> requestPermissions() async {
    if (grantOnAsk) allowed = true;
    return allowed;
  }

  @override
  Future<AlarmSupport> alarmSupport() async => allowed
      ? const AlarmSupport(
          notificationsEnabled: true,
          criticalAlertsEnabled: false,
          webPushReady: true,
        )
      : const AlarmSupport(
          notificationsEnabled: false,
          criticalAlertsEnabled: false,
          webPushReady: false,
          webPermission: WebPermissionState.prompt,
        );
}

/// A phone nobody has asked yet (OPH-500).
class _FreshPhone extends FakeNotificationsGateway {
  @override
  Future<AlarmSupport> alarmSupport() async => permissionRequests == 0
      ? const AlarmSupport(
          notificationsEnabled: false,
          criticalAlertsEnabled: false,
          notificationsNotAsked: true,
        )
      : super.alarmSupport();
}

void main() {
  testWidgets('a phone nobody asked says so neutrally, and a tap asks — '
      'notifications and AlarmKit both', (tester) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final store = InMemorySecretStore();
    await TokenStorage(store).save(fakeSession());
    final phone = _FreshPhone();
    final alarmKit = FakeAlarmKitHost(authorized: false)..grantOnRequest = true;
    final api = FakeApi();
    await tester.pumpWidget(
      ProviderScope(
        retry: awRetry,
        overrides: [
          ...syncTestOverrides(
            notificationsGateway: phone,
            alarmKitHost: alarmKit,
          ),
          secretStoreProvider.overrideWithValue(store),
          apiClientProvider.overrideWithValue(
            fakeDio(FakeHttpClientAdapter(api.handle)),
          ),
        ],
        child: const AllisWellApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(phone.permissionRequests, 0, reason: 'no alarm yet, no prompt');
    expect(find.byKey(const Key('alarm-banner')), findsNothing);
    await openSettingsGroup(tester, kSettingsNotifications);

    final row = find.byKey(const Key('alarm-status'));
    expect(
      find.descendant(of: row, matching: find.textContaining('Not asked yet')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Icon>(find.descendant(of: row, matching: find.byType(Icon)))
          .color,
      isNull,
      reason: 'amber is for a problem',
    );

    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(phone.permissionRequests, 1);
    expect(alarmKit.authorizationRequests, 1);
    expect(
      find.descendant(of: row, matching: find.textContaining('Ready')),
      findsOneWidget,
    );
  });

  // #19 — the row probes on its own rather than through the provider the fix
  // sheet invalidates, so after "Allow notifications" it went on naming the
  // problem the sheet had just fixed.
  testWidgets('after the sheet fixes it, the Settings row says so', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final store = InMemorySecretStore();
    await TokenStorage(store).save(fakeSession());
    final browser = _AskableBrowser();
    final api = FakeApi();
    await tester.pumpWidget(
      ProviderScope(
        retry: awRetry,
        overrides: [
          ...syncTestOverrides(notificationsGateway: browser),
          secretStoreProvider.overrideWithValue(store),
          apiClientProvider.overrideWithValue(
            fakeDio(FakeHttpClientAdapter(api.handle)),
          ),
        ],
        child: const AllisWellApp(),
      ),
    );
    await tester.pumpAndSettle();
    await openSettingsGroup(tester, kSettingsNotifications);

    final row = find.byKey(const Key('alarm-status'));
    expect(
      find.descendant(
        of: row,
        matching: find.textContaining(
          'allowed notifications in this browser yet',
        ),
      ),
      findsOneWidget,
    );

    await tester.tap(row);
    await tester.pumpAndSettle();
    browser.grantOnAsk = true;
    await tester.tap(find.byKey(const Key('alarm-fix-open')));
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: row, matching: find.textContaining('Ready')),
      findsOneWidget,
    );
  });

  // OPH-428 (IOS-01): the permission is granted in the system Settings app,
  // which tells the app nothing. The return to the foreground is the signal.
  testWidgets('back from the system Settings app, the row reads it again', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final store = InMemorySecretStore();
    await TokenStorage(store).save(fakeSession());
    final browser = _AskableBrowser();
    final api = FakeApi();
    await tester.pumpWidget(
      ProviderScope(
        retry: awRetry,
        overrides: [
          ...syncTestOverrides(notificationsGateway: browser),
          secretStoreProvider.overrideWithValue(store),
          apiClientProvider.overrideWithValue(
            fakeDio(FakeHttpClientAdapter(api.handle)),
          ),
        ],
        child: const AllisWellApp(),
      ),
    );
    await tester.pumpAndSettle();
    await openSettingsGroup(tester, kSettingsNotifications);

    final row = find.byKey(const Key('alarm-status'));
    expect(
      find.descendant(of: row, matching: find.textContaining('Ready')),
      findsNothing,
    );

    // Allowed outside the app, then back.
    browser.allowed = true;
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: row, matching: find.textContaining('Ready')),
      findsOneWidget,
    );
  });
}
