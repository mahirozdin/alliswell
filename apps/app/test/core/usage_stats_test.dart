import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alliswell/src/core/firebase/firebase_bootstrap.dart';
import 'package:alliswell/src/core/firebase/usage_providers.dart';
import 'package:alliswell/src/core/firebase/usage_stats.dart';
import 'package:alliswell/src/features/home/home_create.dart';
import 'package:alliswell/src/features/notes/providers.dart';
import 'package:alliswell/src/features/tasks/providers.dart';
import 'package:alliswell/src/features/workspaces/workspaces.dart';
import 'package:alliswell/src/notifications/providers.dart';

import '../support/fake_notifications.dart';
import '../support/fake_usage.dart';
import '../support/sync_overrides.dart';

/// OPH-508 (ADR-0075 §6) — four events without content, and a switch that
/// means it.
void main() {
  late FakeUsageAnalytics analytics;
  late MemoryKv kv;

  setUp(() {
    analytics = FakeUsageAnalytics();
    kv = MemoryKv();
  });

  /// One app run: a fresh start on the same device.
  Future<UsageStats> run() => UsageStats.start(analytics, kv: kv);

  test('each event as it is sent: a name and at most one word', () async {
    final usage = await run();
    await usage.firstRunChoice('alarm');
    await usage.firstItemCreated(userId: 'U1', kind: 'note');
    await usage.notifPermission(granted: false);
    await usage.todayDone(DateTime(2026, 12, 22, 18));
    expect(analytics.events, [
      'first_run_choice(kind=alarm)',
      'first_item_created(kind=note)',
      'notif_permission(result=denied)',
      'today_done',
    ]);
  });

  test('a value outside the list is never sent', () async {
    final usage = await run();
    await usage.firstRunChoice('dentist at 3');
    await usage.firstItemCreated(userId: 'U1', kind: 'project');
    expect(analytics.events, isEmpty);
  });

  test('every first-run choice has a value of its own', () {
    expect(UsageEvent.firstRunChoice.allowed, {
      for (final item in HomeFirstItem.values) item.name,
    });
  });

  group('the switch', () {
    test('off: nothing is sent, at once, not even an event already on its '
        'way', () async {
      final usage = await run();
      final item = usage.firstItemCreated(userId: 'U1', kind: 'task');
      final off = usage.setEnabled(false);
      expect(usage.enabled, isFalse, reason: 'before anything is awaited');
      await (item, off, usage.firstRunChoice('task')).wait;
      await usage.todayDone(DateTime(2026, 12, 22));
      await usage.notifPermission(granted: true);
      expect(analytics.calls, ['enabled=false']);
    });

    test('off stays off after a restart, before the first event', () async {
      await (await run()).setEnabled(false);
      analytics.calls.clear();

      final next = await run();
      expect(next.enabled, isFalse);
      expect(analytics.calls, ['enabled=false'], reason: 'the first call');
      await next.firstRunChoice('task');
      expect(analytics.events, isEmpty);
    });

    test('never touched: on, and the SDK is left as it is', () async {
      expect((await run()).enabled, isTrue);
      expect(analytics.calls, isEmpty);
    });

    test('back on: events flow again, also after a restart', () async {
      final usage = await run();
      await usage.setEnabled(false);
      await usage.setEnabled(true);
      await usage.firstRunChoice('task');
      expect(analytics.calls, [
        'enabled=false',
        'enabled=true',
        'first_run_choice(kind=task)',
      ]);
      expect((await run()).enabled, isTrue);
    });

    test('an SDK that fails breaks nothing, and off is still off', () async {
      analytics = FakeUsageAnalytics(broken: true);
      final usage = await run();
      await usage.firstRunChoice('task');
      await usage.setEnabled(false);
      final next = await run();
      expect(next.enabled, isFalse);
    });
  });

  group('first_item_created', () {
    test('once per account, across restarts and accounts', () async {
      final usage = await run();
      await (
        usage.firstItemCreated(userId: 'U1', kind: 'task'),
        usage.firstItemCreated(userId: 'U1', kind: 'task'),
      ).wait;
      final next = await run();
      await next.firstItemCreated(userId: 'U1', kind: 'note');
      await next.firstItemCreated(userId: 'U2', kind: 'alarm');
      expect(analytics.events, [
        'first_item_created(kind=task)',
        'first_item_created(kind=alarm)',
      ]);
    });

    test(
      'a first item made while off is not replaced by a later one',
      () async {
        final usage = await run();
        await usage.setEnabled(false);
        await usage.firstItemCreated(userId: 'U1', kind: 'task');
        await usage.setEnabled(true);
        await usage.firstItemCreated(userId: 'U1', kind: 'note');
        expect(analytics.events, isEmpty);
      },
    );

    Future<ProviderContainer> signedIn(UsageStats? usage) async {
      final container = ProviderContainer(
        overrides: [
          ...syncTestOverrides(),
          currentUserIdProvider.overrideWithValue('U1'),
          usageStatsProvider.overrideWithValue(usage),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    for (final (body, kind) in [
      ({'title': 'Dentist'}, 'task'),
      ({'title': 'Dentist', 'isUrgent': true}, 'alarm'),
    ]) {
      test(
        'a task made here is reported as "$kind", without its title',
        () async {
          final container = await signedIn(await run());
          await container.read(taskStoreProvider).create('W1', body);
          await container.read(taskStoreProvider).create('W1', body);
          await pumpEventQueue();
          expect(analytics.events, ['first_item_created(kind=$kind)']);
        },
      );
    }

    test('a note written here is; a note that came from a file is not, and '
        'does not use up the first', () async {
      final container = await signedIn(await run());
      final notes = container.read(noteStoreProvider);
      await notes.create('W1', {'title': 'From a file'}, imported: true);
      await pumpEventQueue();
      expect(analytics.events, isEmpty);
      await notes.create('W1', {'title': 'Mine'});
      await pumpEventQueue();
      expect(analytics.events, ['first_item_created(kind=note)']);
    });

    test('a build without Analytics creates as before', () async {
      final container = await signedIn(null);
      await container.read(taskStoreProvider).create('W1', {'title': 'x'});
      await container.read(noteStoreProvider).create('W1', {'title': 'x'});
    });
  });

  group('notif_permission', () {
    test('an answer is sent once, and again only when it changed', () async {
      final usage = await run();
      await usage.notifPermission(granted: false);
      final next = await run();
      await next.notifPermission(granted: false);
      await next.notifPermission(granted: true);
      expect(analytics.events, [
        'notif_permission(result=denied)',
        'notif_permission(result=granted)',
      ]);
    });

    test(
      'sent when the prompt is answered, with what the OS then allows',
      () async {
        final gateway = FakeNotificationsGateway();
        final container = ProviderContainer(
          overrides: [
            ...syncTestOverrides(notificationsGateway: gateway),
            usageStatsProvider.overrideWithValue(await run()),
          ],
        );
        addTearDown(container.dispose);
        final prompts = container.read(alarmPermissionPromptsProvider);
        expect(analytics.events, isEmpty, reason: 'nobody was asked yet');
        await prompts.once();
        await pumpEventQueue();
        expect(analytics.events, ['notif_permission(result=granted)']);
      },
    );
  });

  test('today_done: once a day, on the local calendar', () async {
    final usage = await run();
    await (
      usage.todayDone(DateTime(2026, 12, 22, 9)),
      usage.todayDone(DateTime(2026, 12, 22, 9)),
    ).wait;
    await (await run()).todayDone(DateTime(2026, 12, 22, 23, 59));
    expect(analytics.events, ['today_done']);
    await usage.todayDone(DateTime(2026, 12, 23, 0, 1));
    expect(analytics.events, ['today_done', 'today_done']);
  });

  group('where there is no Analytics', () {
    test('a build without a Firebase config has no statistics', () async {
      AwFirebase.resetForTest();
      addTearDown(AwFirebase.resetForTest);
      expect(await AwFirebase.bootstrap(), isFalse);
      expect(AwFirebase.usage, isNull);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(usageStatsSwitchProvider), isNull);
    });

    test('the web app never creates it, whatever the build carries', () async {
      final usage = await AwFirebase.wireUsage(
        isWeb: true,
        analytics: () => fail('Analytics was touched in a browser'),
        kv: kv,
      );
      expect(usage, isNull);
    });

    test('a phone build that has it does', () async {
      final usage = await AwFirebase.wireUsage(
        isWeb: false,
        analytics: () => analytics,
        kv: kv,
      );
      expect(usage?.enabled, isTrue);
    });
  });
}
