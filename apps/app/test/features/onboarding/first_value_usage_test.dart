import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alliswell/src/app.dart';
import 'package:alliswell/src/core/firebase/usage_providers.dart';
import 'package:alliswell/src/core/firebase/usage_stats.dart';
import 'package:alliswell/src/core/retry.dart';
import 'package:alliswell/src/features/auth/data/secret_store.dart';
import 'package:alliswell/src/features/auth/data/token_storage.dart';
import 'package:alliswell/src/features/auth/providers.dart';
import 'package:alliswell/src/i18n/i18n.dart';
import 'package:alliswell/src/notifications/alarm_overlay.dart'
    show alarmClockProvider;

import '../../support/fake_notifications.dart';
import '../../support/fake_usage.dart';
import '../../support/sync_overrides.dart';
import '../auth/test_support.dart';
import '../projects/fake_api.dart';

/// Epic 39 as one path through the whole app: the first-run choice, the first
/// alarm's permission prompt, the finished day — and what of it is counted
/// (OPH-500, 501, 504, 508).
void main() {
  late FakeUsageAnalytics analytics;
  late FakeNotificationsGateway gateway;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AwI18n.instance.setActiveCached(const Locale('en'));
    analytics = FakeUsageAnalytics();
    gateway = FakeNotificationsGateway();
  });
  tearDown(() => AwI18n.instance.setActiveCached(const Locale('en')));

  Future<void> pump(
    WidgetTester tester,
    FakeApi api, {
    bool withAnalytics = true,
    Size size = const Size(390, 844),
    DateTime Function()? clock,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = InMemorySecretStore();
    await TokenStorage(store).save(fakeSession());
    final usage = withAnalytics
        ? await UsageStats.start(analytics, kv: MemoryKv())
        : null;
    await tester.pumpWidget(
      ProviderScope(
        retry: awRetry,
        overrides: [
          ...syncTestOverrides(notificationsGateway: gateway),
          secretStoreProvider.overrideWithValue(store),
          apiClientProvider.overrideWithValue(
            fakeDio(FakeHttpClientAdapter(api.handle)),
          ),
          usageStatsProvider.overrideWithValue(usage),
          if (clock != null) alarmClockProvider.overrideWithValue(clock),
        ],
        child: const AllisWellApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('the first alarm: no prompt until it is saved, then one, and '
      'the alarm is on the OS', (tester) async {
    await pump(tester, FakeApi());
    await tapKey(tester, 'home-first-alarm');
    expect(gateway.permissionRequests, 0);
    expect(analytics.events, ['first_run_choice(kind=alarm)']);

    await tester.enterText(
      find.byKey(const Key('task-sheet-title')),
      'Look up',
    );
    await tester.pumpAndSettle();
    await tapKey(tester, 'task-sheet-create');

    expect(gateway.permissionRequests, 1);
    expect(gateway.scheduled.values.where((n) => n.urgent), isNotEmpty);
    expect(analytics.events, [
      'first_run_choice(kind=alarm)',
      'first_item_created(kind=alarm)',
      'notif_permission(result=granted)',
    ]);
  });

  for (final kind in const ['task', 'note']) {
    testWidgets('the $kind choice is counted by its name alone', (
      tester,
    ) async {
      await pump(tester, FakeApi());
      await tapKey(tester, 'home-first-$kind');
      expect(analytics.events, ['first_run_choice(kind=$kind)']);
      expect(gateway.permissionRequests, 0);
    });
  }

  testWidgets('tasks that came from the server are nobody\'s first item', (
    tester,
  ) async {
    await pump(tester, FakeApi()..seedTask(title: 'From the phone'));
    expect(find.text('From the phone'), findsOneWidget);
    expect(analytics.events, isEmpty);
  });

  group('today_done', () {
    String iso(DateTime at) => at.toUtc().toIso8601String();
    DateTime lastMinute([int days = 0]) {
      final now = DateTime.now();
      return DateTime(now.year, now.month, now.day + days, 23, 59, 59);
    }

    testWidgets('when the line is there, once', (tester) async {
      await pump(
        tester,
        FakeApi()..seedTask(
          title: 'Done',
          status: 'completed',
          dueAt: iso(lastMinute()),
          completedAt: iso(DateTime.now()),
        ),
      );
      expect(find.byKey(const Key('home-day-done')), findsOneWidget);
      await tapKey(tester, 'home-section-today'); // a rebuild
      expect(analytics.events, ['today_done']);
    });

    testWidgets('a late task finished today that leaves Home empty is a '
        'finished day too', (tester) async {
      await pump(
        tester,
        FakeApi()..seedTask(
          title: 'Late',
          status: 'completed',
          dueAt: iso(lastMinute(-3)),
          completedAt: iso(DateTime.now()),
        ),
      );
      expect(find.byKey(const Key('home-empty-done')), findsOneWidget);
      expect(analytics.events, ['today_done']);
    });

    testWidgets('not with work left, and not on a day nothing was done', (
      tester,
    ) async {
      await pump(
        tester,
        FakeApi()
          ..seedTask(
            title: 'Done',
            status: 'completed',
            dueAt: iso(lastMinute()),
            completedAt: iso(DateTime.now()),
          )
          ..seedTask(title: 'Left', dueAt: iso(lastMinute())),
      );
      expect(find.text('Left'), findsOneWidget);
      expect(analytics.events, isEmpty);
    });
  });

  group('Settings ▸ About ▸ Usage statistics', () {
    final row = find.byKey(const Key('settings-usage-stats'));

    Future<void> openAbout(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.settings_outlined).first);
      await tester.pumpAndSettle();
      final about = find.byType(AboutListTile);
      await tester.ensureVisible(about);
      await tester.pumpAndSettle();
      await tester.tap(about);
      await tester.pumpAndSettle();
      expect(find.byType(AboutDialog), findsOneWidget);
    }

    testWidgets('off stops it there and then', (tester) async {
      await pump(tester, FakeApi());
      await openAbout(tester);
      expect(tester.widget<SwitchListTile>(row).value, isTrue);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(row).value, isFalse);
      expect(analytics.calls, ['enabled=false']);
    });

    testWidgets('a build without Analytics has no switch', (tester) async {
      await pump(tester, FakeApi(), withAnalytics: false);
      await openAbout(tester);
      expect(row, findsNothing);
    });

    for (final lang in const ['en', 'tr']) {
      testWidgets('$lang, 360 px at 2.0 text: fits, and is a whole target', (
        tester,
      ) async {
        AwI18n.instance.setActiveCached(Locale(lang));
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pump(tester, FakeApi(), size: const Size(360, 740));
        await openAbout(tester);
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getSize(row).height, greaterThanOrEqualTo(44));
      });
    }
  });
}
