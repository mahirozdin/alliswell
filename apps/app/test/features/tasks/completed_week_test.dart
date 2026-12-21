import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alliswell/src/app.dart';
import 'package:alliswell/src/core/day_boundary.dart';
import 'package:alliswell/src/core/kv/local_kv.dart';
import 'package:alliswell/src/core/retry.dart';
import 'package:alliswell/src/features/auth/data/secret_store.dart';
import 'package:alliswell/src/features/auth/data/token_storage.dart';
import 'package:alliswell/src/features/auth/providers.dart';
import 'package:alliswell/src/features/tasks/data/completed_counts.dart';
import 'package:alliswell/src/features/tasks/data/task.dart';
import 'package:alliswell/src/features/tasks/providers.dart';
import 'package:alliswell/src/i18n/i18n.dart';
import 'package:alliswell/src/router.dart';

import '../auth/test_support.dart';
import '../projects/fake_api.dart';
import '../../support/sync_overrides.dart';

/// OPH-505 (DESIGN §20 C4): Completed opens with what this week and the last
/// one held. Weeks start on Monday, as Home's calendar draws them.
Task _done(DateTime? at, {DateTime? due, String status = 'completed'}) => Task(
  id: '$at',
  workspaceId: 'W1',
  title: '$at',
  status: status,
  priority: 'none',
  timezone: 'Europe/Istanbul',
  isUrgent: false,
  requiresAcknowledgement: false,
  sortOrder: 0,
  revision: 1,
  dueAt: due,
  completedAt: at?.toUtc(),
);

void main() {
  // Wednesday; its week is 13–19 July, the one before it 6–12.
  final now = DateTime(2026, 7, 15, 14, 30);

  group('completedWeeks', () {
    test('the edges are Monday 00:00 and Sunday’s last second, local', () {
      final weeks = completedWeeks([
        _done(DateTime(2026, 7, 5, 23, 59, 59)), // the week before last
        _done(DateTime(2026, 7, 6)),
        _done(DateTime(2026, 7, 12, 23, 59, 59)),
        _done(DateTime(2026, 7, 13)),
        _done(DateTime(2026, 7, 15, 14)),
        _done(DateTime(2026, 7, 19, 23, 59, 59)),
        _done(DateTime(2026, 7, 20)), // next week
      ], now);
      expect(weeks, (thisWeek: 3, lastWeek: 2));
    });

    test('Monday belongs to the week it opens, Sunday to the one it ends', () {
      final tasks = [_done(DateTime(2026, 7, 12, 12))];
      expect(completedWeeks(tasks, DateTime(2026, 7, 12, 23, 59)), (
        thisWeek: 1,
        lastWeek: 0,
      ));
      expect(completedWeeks(tasks, DateTime(2026, 7, 13)), (
        thisWeek: 0,
        lastWeek: 1,
      ));
    });

    test('the completion decides, never the due date or its absence', () {
      expect(
        completedWeeks([
          _done(DateTime(2026, 7, 14)),
          _done(DateTime(2026, 7, 14, 1), due: DateTime(2026, 5, 1)),
          _done(DateTime(2026, 5, 1), due: DateTime(2026, 7, 14)),
          _done(null, due: DateTime(2026, 7, 14)),
        ], now),
        (thisWeek: 2, lastWeek: 0),
      );
    });

    test('a cancelled or reopened task is not counted', () {
      expect(
        completedWeeks([
          _done(DateTime(2026, 7, 14), status: 'cancelled'),
          _done(DateTime(2026, 7, 14), status: 'open'),
        ], now),
        (thisWeek: 0, lastWeek: 0),
      );
    });

    // Proves something only where the clock really moves: run with
    // TZ=Europe/Berlin (25 October) and TZ=America/New_York (8 March).
    test('a week a clock change makes 167 or 169 hours long still starts at '
        'Monday 00:00', () {
      for (final monday in [DateTime(2026, 10, 19), DateTime(2026, 3, 2)]) {
        DateTime day(int d, [int h = 0, int m = 0]) =>
            DateTime(monday.year, monday.month, monday.day + d, h, m);
        final weeks = completedWeeks([
          _done(day(-1, 23, 30)),
          _done(day(0)),
          _done(day(6, 23, 30)),
          _done(day(7)),
          _done(day(13, 23, 30)),
          _done(day(14)),
        ], day(8, 12));
        expect(weeks, (thisWeek: 2, lastWeek: 2), reason: '$monday');
        // And from inside the changed week itself.
        expect(
          completedWeeks([
            _done(day(-1, 23, 30)),
            _done(day(6, 23, 30)),
          ], day(6)),
          (thisWeek: 1, lastWeek: 1),
          reason: '$monday',
        );
      }
    });
  });

  test('awStartOfWeek is Monday, across a month and a year', () {
    expect(awStartOfWeek(DateTime(2026, 7, 13)), DateTime(2026, 7, 13));
    expect(awStartOfWeek(DateTime(2026, 7, 19, 23)), DateTime(2026, 7, 13));
    expect(awStartOfWeek(DateTime(2027, 1, 1, 9)), DateTime(2026, 12, 28));
  });

  group('the line on Completed', () {
    final line = find.byKey(const Key('completed-weeks'));

    Future<ProviderContainer> open(WidgetTester tester, FakeApi api) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = InMemorySecretStore();
      await TokenStorage(store).save(fakeSession());
      await tester.pumpWidget(
        ProviderScope(
          retry: awRetry,
          overrides: [
            ...syncTestOverrides(),
            secretStoreProvider.overrideWithValue(store),
            apiClientProvider.overrideWithValue(
              fakeDio(FakeHttpClientAdapter(api.handle)),
            ),
            nowProvider.overrideWithValue(() => now),
          ],
          child: const AllisWellApp(),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AllisWellApp)),
      );
      container.read(routerProvider).push('/settings/completed');
      await tester.pumpAndSettle();
      return container;
    }

    void seed(FakeApi api, DateTime at, int count) {
      for (var i = 0; i < count; i++) {
        api.seedTask(
          title: '$at $i',
          status: 'completed',
          completedAt: at.toUtc().toIso8601String(),
          // The fake's own ids collide past nine rows (TSK1/TSK10, padRight).
        )['id'] = 'TSK${api.tasks.length.toString().padLeft(23, '0')}';
      }
    }

    setUp(() async {
      AwI18n.instance.setActiveCached(const Locale('en'));
      await localKv.remove('alliswell_home_view');
    });
    tearDown(() => AwI18n.instance.setActiveCached(const Locale('en')));

    for (final (lang, text) in const [
      ('en', 'This week 60 · last week 3'),
      ('tr', 'Bu hafta 60 · geçen hafta 3'),
    ]) {
      testWidgets('"$text": first on the screen, past one page of rows', (
        tester,
      ) async {
        AwI18n.instance.setActiveCached(Locale(lang));
        final api = FakeApi();
        seed(api, DateTime(2026, 7, 14, 9), 60); // more than a page (50)
        seed(api, DateTime(2026, 7, 8, 9), 3);
        seed(api, DateTime(2026, 6, 1, 9), 2);
        await open(tester, api);
        // Dio decodes a body this long in an isolate, in real time.
        for (var i = 0; i < 200 && find.text(text).evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pumpAndSettle();
        }
        expect(tester.widget<Text>(line).data, text);
        expect(
          tester.getTopLeft(line).dy,
          lessThan(tester.getTopLeft(find.text('completed.scope'.tr())).dy),
        );
      });
    }

    testWidgets('reopening a task takes it out of the week', (tester) async {
      final api = FakeApi();
      seed(api, DateTime(2026, 7, 14, 9), 2);
      final container = await open(tester, api);
      expect(tester.widget<Text>(line).data, 'This week 2 · last week 0');
      await container
          .read(taskStoreProvider)
          .reopen(api.tasks.first['id'] as String);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(line).data, 'This week 1 · last week 0');
    });

    testWidgets('an empty archive keeps its empty state, with no zeros', (
      tester,
    ) async {
      await open(tester, FakeApi());
      expect(find.text('Nothing completed yet'), findsOneWidget);
      expect(line, findsNothing);
    });
  });
}
