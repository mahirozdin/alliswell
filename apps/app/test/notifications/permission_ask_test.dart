import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alliswell/src/core/kv/local_kv.dart';
import 'package:alliswell/src/features/devices/device_registry.dart';
import 'package:alliswell/src/features/devices/providers.dart';
import 'package:alliswell/src/features/tasks/providers.dart';
import 'package:alliswell/src/notifications/gateway.dart';
import 'package:alliswell/src/notifications/gateway_local.dart';
import 'package:alliswell/src/notifications/providers.dart';
import 'package:alliswell/src/sync/db/database.dart';
import 'package:alliswell/src/sync/providers.dart';

import '../support/fake_notifications.dart';
import '../support/sync_overrides.dart';

/// OPH-500 — when the permission prompts open, outside the scheduler itself:
/// what the phone's gateway remembers, and which devices ask without an alarm.
class _MemoryKv implements LocalKv {
  final Map<String, String> values = {};

  @override
  Future<String?> get(String key) async => values[key];

  @override
  Future<void> set(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);

  @override
  Future<void> removeWhere(bool Function(String key) test) async =>
      values.removeWhere((key, _) => test(key));
}

void main() {
  group('the phone gateway', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const plugin = MethodChannel('dexterous.com/flutter/local_notifications');
    const runner = MethodChannel('alliswell/alarmkit');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<String> calls;
    late _MemoryKv kv;
    late bool enabled;
    Map<String, Object?>? launch;

    void on(TargetPlatform platform) {
      debugDefaultTargetPlatformOverride = platform;
      if (platform == TargetPlatform.android) {
        AndroidFlutterLocalNotificationsPlugin.registerWith();
      } else {
        IOSFlutterLocalNotificationsPlugin.registerWith();
      }
    }

    setUp(() {
      calls = [];
      kv = _MemoryKv();
      enabled = false;
      launch = null;
      messenger.setMockMethodCallHandler(plugin, (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'initialize' => true,
          'getNotificationAppLaunchDetails' => launch,
          'pendingNotificationRequests' => <Object?>[],
          'areNotificationsEnabled' => enabled,
          'canScheduleExactNotifications' => enabled,
          'requestNotificationsPermission' ||
          'requestExactAlarmsPermission' ||
          'requestPermissions' => enabled,
          'checkPermissions' => <String, Object?>{
            'isEnabled': enabled,
            'isSoundEnabled': enabled,
            'isAlertEnabled': enabled,
          },
          _ => null,
        };
      });
      messenger.setMockMethodCallHandler(
        runner,
        (call) async => switch (call.method) {
          'isSupported' => true,
          'isAuthorized' => false,
          _ => null,
        },
      );
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(plugin, null);
      messenger.setMockMethodCallHandler(runner, null);
    });

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      test('${platform.name}: off means nothing until it was asked', () async {
        on(platform);
        final gateway = LocalNotificationsGateway(kv: kv);
        final before = await gateway.alarmSupport();
        expect(before.worstProblem, isNull);
        expect(before.notAskedYet, isTrue);

        expect(await gateway.requestPermissions(), isFalse);
        final after = await gateway.alarmSupport();
        expect(after.worstProblem, AlarmProblem.notificationsOff);
        expect(after.notAskedYet, isFalse);
      });
    }

    test('an app killed under the open prompt was not answered', () async {
      on(TargetPlatform.android);
      messenger.setMockMethodCallHandler(
        plugin,
        (call) async => throw PlatformException(code: 'gone'),
      );
      final gateway = LocalNotificationsGateway(kv: kv);
      await expectLater(gateway.requestPermissions(), throwsA(anything));
      expect(kv.values, isEmpty, reason: 'the next launch asks again');
    });

    test('a cold-start tap arrives with no permission asked', () async {
      on(TargetPlatform.android);
      launch = {
        'notificationLaunchedApp': true,
        'notificationResponse': {
          'notificationId': 1,
          'notificationResponseType': 0,
          'payload': '{"taskId":"T1"}',
        },
      };
      final gateway = LocalNotificationsGateway(kv: kv);
      final taps = <NotificationEvent>[];
      gateway.events.listen(taps.add);
      await gateway.initialize();
      await Future<void>.delayed(Duration.zero);

      expect(taps.single.payload, '{"taskId":"T1"}');
      expect(calls.where((c) => c.startsWith('request')), isEmpty);
    });
  });

  // The extension notifies a team's members about each other's work; such a
  // device may never hold an alarm of its own.
  for (final team in [false, true]) {
    test('an account with no alarms is asked only in a team ($team)', () async {
      final gateway = FakeNotificationsGateway();
      final container = ProviderContainer(
        overrides: [
          ...syncTestOverrides(notificationsGateway: gateway),
          taskScopeProvider.overrideWith(
            (ref) async => TaskScope.workspace('W'),
          ),
          ringsUrgentStoreProvider.overrideWithValue(
            RingsUrgentStore(kv: _MemoryKv()),
          ),
        ],
      );
      addTearDown(container.dispose);
      if (team) {
        final db = container.read(databaseProvider);
        await db
            .into(db.memberProfiles)
            .insert(
              MemberProfilesCompanion.insert(
                id: 'M1',
                workspaceId: 'W',
                userId: 'U1',
                colorRgb: '#112233',
              ),
            );
      }
      final sub = container.listen(notificationSchedulerProvider, (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(gateway.permissionRequests, team ? 1 : 0);
    });
  }
}
