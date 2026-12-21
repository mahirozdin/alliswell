import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alliswell/src/app.dart';
import 'package:alliswell/src/core/kv/local_kv.dart';
import 'package:alliswell/src/core/retry.dart';
import 'package:alliswell/src/features/auth/data/secret_store.dart';
import 'package:alliswell/src/features/auth/data/token_storage.dart';
import 'package:alliswell/src/features/auth/providers.dart';
import 'package:alliswell/src/features/home/task_grouping.dart';
import 'package:alliswell/src/features/tags/tags.dart';
import 'package:alliswell/src/features/tasks/data/task.dart';
import 'package:alliswell/src/features/tasks/data/task_store.dart';
import 'package:alliswell/src/features/tasks/providers.dart';
import 'package:alliswell/src/features/tasks/ui/completed_screen.dart';
import 'package:alliswell/src/i18n/i18n.dart';
import 'package:alliswell/src/search/providers.dart';
import 'package:alliswell/src/sync/db/database.dart';

import '../auth/test_support.dart';
import '../projects/fake_api.dart';
import '../../support/sync_overrides.dart';

/// OPH-504 (DESIGN §20 C6): Today says when its plan is done.
Task _task(
  String id, {
  String status = 'open',
  DateTime? due,
  DateTime? when,
  DateTime? completed,
  String? parent,
}) => Task(
  id: id,
  workspaceId: 'W1',
  title: id,
  status: status,
  priority: 'none',
  timezone: 'Europe/Istanbul',
  isUrgent: false,
  requiresAcknowledgement: false,
  sortOrder: 0,
  revision: 1,
  dueAt: due,
  startAt: when,
  completedAt: completed,
  parentTaskId: parent,
);

void main() {
  setUp(() async {
    AwI18n.instance.setActiveCached(const Locale('en'));
    await localKv.remove('alliswell_home_view');
  });
  tearDown(() => AwI18n.instance.setActiveCached(const Locale('en')));

  group('grouping', () {
    final now = DateTime(2026, 7, 14, 15);
    final done = _task(
      'done',
      status: 'completed',
      due: DateTime(2026, 7, 14, 9),
      completed: DateTime(2026, 7, 14, 10),
    );

    /// The section that carries the line, and N; null when none does.
    (HomeBucket, int)? line(
      List<Task> tasks, {
      List<Task>? completed,
      DateTime? at,
      DateTime? selectedDay,
    }) {
      final groups = groupTasksForHome(
        tasks,
        now: at ?? now,
        selectedDay: selectedDay,
        completed: completed ?? [done],
      );
      final carrying = [
        for (final g in groups)
          if (g.doneToday > 0) (g.bucket, g.doneToday),
      ];
      expect(carrying.length, lessThanOrEqualTo(1));
      return carrying.firstOrNull;
    }

    test('nothing open, one done today: Today carries it', () {
      expect(line([done]), (HomeBucket.today, 1));
    });

    test('work of other days and dateless work do not hold it back', () {
      expect(
        line([
          done,
          _task('tomorrow', due: DateTime(2026, 7, 15, 9)),
          _task('someday'),
        ]),
        (HomeBucket.today, 1),
      );
    });

    test('an open task due, or planned, today holds it back', () {
      expect(line([done, _task('a', due: DateTime(2026, 7, 14, 23))]), isNull);
      expect(line([done, _task('a', when: DateTime(2026, 7, 12))]), isNull);
    });

    test('an open overdue task holds it back: yesterday, or an hour ago', () {
      expect(line([done, _task('a', due: DateTime(2026, 7, 13, 9))]), isNull);
      expect(line([done, _task('a', due: DateTime(2026, 7, 14, 14))]), isNull);
    });

    test('an open subtask due today holds it back inside its parent too', () {
      expect(
        line([
          done,
          _task('parent', due: DateTime(2026, 7, 16, 9)),
          _task('step', due: DateTime(2026, 7, 14, 23), parent: 'parent'),
        ]),
        isNull,
      );
    });

    test('nothing completed today: no line, whatever else ended', () {
      expect(line([done], completed: const []), isNull);
      expect(
        line(
          [_task('tomorrow', due: DateTime(2026, 7, 15, 9))],
          completed: [
            _task(
              'cancelled',
              status: 'cancelled',
              completed: DateTime(2026, 7, 14, 10),
            ),
            _task('reopened', completed: DateTime(2026, 7, 14, 10)),
            _task('no stamp', status: 'completed'),
          ],
        ),
        isNull,
      );
    });

    test('N counts the local day: midnight is in, the last second before it '
        'and the next midnight are out', () {
      Task at(DateTime when) =>
          _task('$when', status: 'completed', completed: when.toUtc());
      final completed = [
        at(DateTime(2026, 7, 13, 23, 59, 59)),
        at(DateTime(2026, 7, 14)),
        at(DateTime(2026, 7, 14, 23, 59, 59)),
        at(DateTime(2026, 7, 15)),
      ];
      expect(line([done], completed: completed), (HomeBucket.today, 2));
      expect(line([done], completed: completed, at: DateTime(2026, 7, 15)), (
        HomeBucket.today,
        1,
      ));
    });

    test('an overdue task finished today leaves the list but is counted, and '
        'Today is there to say so, in its place', () {
      final groups = groupTasksForHome(
        [_task('someday'), _task('tomorrow', due: DateTime(2026, 7, 15, 9))],
        now: now,
        completed: [
          _task(
            'late',
            status: 'completed',
            due: DateTime(2026, 7, 10),
            completed: DateTime(2026, 7, 14, 10),
          ),
        ],
      );
      expect(
        [for (final g in groups) (g.bucket, g.count, g.doneToday)],
        [
          (HomeBucket.noDate, 1, 0),
          (HomeBucket.today, 0, 1),
          (HomeBucket.tomorrow, 1, 0),
        ],
      );
    });

    test('an empty Home stays empty: its own state says all is done', () {
      expect(groupTasksForHome(const [], now: now, completed: [done]), isEmpty);
    });

    test('with today selected in the calendar, that group is Today', () {
      final today = DateTime(2026, 7, 14);
      expect(line([done], selectedDay: today), (HomeBucket.selectedDay, 1));
      expect(
        line([
          done,
          _task('a', due: DateTime(2026, 7, 14, 23)),
        ], selectedDay: today),
        isNull,
      );
      // Another day selected: Today is still Today, and an overdue task the
      // selected day took is still overdue.
      expect(line([done], selectedDay: DateTime(2026, 7, 13)), (
        HomeBucket.today,
        1,
      ));
      expect(
        line([
          done,
          _task('a', due: DateTime(2026, 7, 13, 9)),
        ], selectedDay: DateTime(2026, 7, 13)),
        isNull,
      );
    });
  });

  group('the replica query', () {
    test('completed at or after the bound, late ones too; never cancelled, '
        'reopened, or another workspace’s', () async {
      final db = AwDatabase(DatabaseConnection(NativeDatabase.memory()));
      addTearDown(db.close);
      final store = TaskStore(db, () {});
      final since = DateTime(2026, 7, 14);
      Future<String> finish(
        String title,
        DateTime at, {
        String ws = 'W1',
      }) async {
        final id = await store.create(ws, {
          'title': title,
          'dueAt': DateTime(2026, 7, 1).toUtc().toIso8601String(),
        });
        await store.complete(id);
        await (db.update(db.tasks)..where((t) => t.id.equals(id))).write(
          TasksCompanion(completedAt: Value(at.toUtc())),
        );
        return id;
      }

      await finish('at midnight', since);
      await finish('later', DateTime(2026, 7, 14, 12));
      await finish('before', DateTime(2026, 7, 13, 23, 59, 59));
      await finish('elsewhere', DateTime(2026, 7, 14, 12), ws: 'W2');
      await store.reopen(await finish('reopened', DateTime(2026, 7, 14, 12)));
      final cancelled = await finish('cancelled', DateTime(2026, 7, 14, 12));
      await store.update(cancelled, {'status': 'cancelled'});

      final rows = await store
          .watchCompletedSinceIn(TaskScope.workspace('W1'), since)
          .first;
      expect(
        rows.map((t) => t.title),
        unorderedEquals(['at midnight', 'later']),
      );
    });
  });

  group('on Home', () {
    final line = find.byKey(const Key('home-day-done'));

    Future<ProviderContainer> pump(
      WidgetTester tester,
      FakeApi api, {
      Size size = const Size(390, 844),
    }) async {
      await tester.binding.setSurfaceSize(size);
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
          ],
          child: const AllisWellApp(),
        ),
      );
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(AllisWellApp)),
      );
    }

    String nowIso() => DateTime.now().toUtc().toIso8601String();
    String lastMinute([int days = 0]) {
      final now = DateTime.now();
      return DateTime(
        now.year,
        now.month,
        now.day + days,
        23,
        59,
        59,
      ).toUtc().toIso8601String();
    }

    FakeApi finished(int count) {
      final api = FakeApi();
      for (var i = 0; i < count; i++) {
        api.seedTask(
          title: 'Done $i',
          status: 'completed',
          dueAt: lastMinute(),
          completedAt: nowIso(),
        );
      }
      return api;
    }

    for (final (lang, count, text) in const [
      ('en', 1, "Today's plan is done · 1 task"),
      ('en', 2, "Today's plan is done · 2 tasks"),
      ('tr', 1, 'Bugünün planı tamam · 1 görev'),
      ('tr', 2, 'Bugünün planı tamam · 2 görev'),
    ]) {
      testWidgets('"$text", under Today\'s last row', (tester) async {
        AwI18n.instance.setActiveCached(Locale(lang));
        await pump(tester, finished(count));
        expect(
          find.descendant(of: line, matching: find.text(text)),
          findsOneWidget,
        );
        for (var i = 0; i < count; i++) {
          expect(
            tester.getTopLeft(line).dy,
            greaterThan(tester.getBottomLeft(find.text('Done $i')).dy),
          );
        }
        // It folds away with its section.
        await tester.tap(find.byKey(const Key('home-section-today')));
        await tester.pumpAndSettle();
        expect(line, findsNothing);
      });
    }

    for (final size in const [Size(390, 844), Size(1280, 800)]) {
      testWidgets('its link opens Completed (${size.width.toInt()} px)', (
        tester,
      ) async {
        await pump(tester, finished(1), size: size);
        await tester.tap(find.byKey(const Key('home-day-done-link')));
        await tester.pumpAndSettle();
        expect(find.byType(CompletedScreen), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(line, findsOneWidget);
      });
    }

    testWidgets('adding a task due today removes it; so does reopening one', (
      tester,
    ) async {
      final api = finished(1);
      final container = await pump(tester, api);
      expect(line, findsOneWidget);
      final store = container.read(taskStoreProvider);

      final id = await store.create(api.tasks.single['workspaceId'] as String, {
        'title': 'One more',
        'dueAt': lastMinute(),
      });
      await tester.pumpAndSettle();
      expect(find.text('One more'), findsOneWidget);
      expect(line, findsNothing);

      await store.delete(id);
      await tester.pumpAndSettle();
      expect(line, findsOneWidget);

      await store.reopen(api.tasks.first['id'] as String);
      await tester.pumpAndSettle();
      expect(line, findsNothing);
    });

    testWidgets('not under a tag filter, not in a search', (tester) async {
      final api = FakeApi();
      final tag = api.seedTag(name: 'home');
      api
        ..seedTask(
          title: 'Done',
          status: 'completed',
          completedAt: nowIso(),
          dueAt: lastMinute(),
          tagIds: [tag['id'] as String],
        )
        ..seedTask(
          title: 'Later',
          dueAt: lastMinute(3),
          tagIds: [tag['id'] as String],
        );
      final container = await pump(tester, api, size: const Size(1280, 800));
      expect(line, findsOneWidget);

      container.read(tagFilterProvider.notifier).toggle(tag['id'] as String);
      await tester.pumpAndSettle();
      expect(find.text('Later'), findsOneWidget);
      expect(line, findsNothing);
      container.read(tagFilterProvider.notifier).clear();
      await tester.pumpAndSettle();
      expect(line, findsOneWidget);

      container.read(homeSearchQueryProvider.notifier).set('done');
      await tester.pumpAndSettle();
      expect(line, findsNothing);
    });

    testWidgets('2.0× text on a 360 pt phone: nothing overflows and the link '
        'is a whole target', (tester) async {
      AwI18n.instance.setActiveCached(const Locale('tr'));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, finished(1), size: const Size(360, 1600));
      expect(tester.takeException(), isNull);
      expect(line, findsOneWidget);
      final link = tester.getSize(find.byKey(const Key('home-day-done-link')));
      expect(link.height, greaterThanOrEqualTo(44));
    });
  });
}
