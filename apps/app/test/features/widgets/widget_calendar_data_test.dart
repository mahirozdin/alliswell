import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alliswell/src/features/calendar/data/external_event.dart';
import 'package:alliswell/src/features/home/task_grouping.dart';
import 'package:alliswell/src/features/tasks/data/task.dart';
import 'package:alliswell/src/features/widgets/widget_grouping.dart';
import 'package:alliswell/src/features/widgets/widget_host.dart';
import 'package:alliswell/src/features/widgets/widget_snapshot.dart';
import 'package:alliswell/src/i18n/i18n.dart';

import 'widget_app_group_fake.dart';

/// OPH-495 (WIDGETS §3.1): the calendar widget's data — `marks`, Home's
/// calendar-dot rule over this and next month, plus the two words the
/// calendar needs and the iOS-only reload of its kind.
Task _task(
  String id, {
  DateTime? dueAt,
  DateTime? startAt,
  bool done = false,
  String? projectId,
}) => Task(
  id: id,
  workspaceId: 'W1',
  title: 'Secret $id',
  status: done ? 'completed' : 'open',
  priority: 'none',
  timezone: 'Europe/Istanbul',
  isUrgent: false,
  requiresAcknowledgement: false,
  sortOrder: 0,
  revision: 1,
  dueAt: dueAt,
  startAt: startAt,
  projectId: projectId,
  completedAt: done ? DateTime(2026, 11, 29, 9) : null,
);

ExternalEvent _event(
  String id,
  DateTime start,
  DateTime end, {
  bool allDay = false,
}) => ExternalEvent(
  id: id,
  summary: 'Secret event $id',
  startsAt: start,
  endsAt: end,
  isAllDay: allDay,
  isBusy: true,
);

List<String> _keys(WidgetMarks marks) =>
    (marks.toJson()['days']! as List).cast<String>();

void main() {
  final now = DateTime(2026, 11, 29, 10);

  setUp(() => AwI18n.instance.setActiveCached(const Locale('en')));

  group('the window', () {
    test('Nov 29 covers Nov 1 … Dec 31', () {
      final marks = widgetMarkedDays(const [], now: now);
      expect(marks.toJson(), {
        'from': '2026-11-01',
        'to': '2026-12-31',
        'days': <String>[],
      });
    });

    test('Dec 15 crosses the year: Dec 1 … Jan 31', () {
      final marks = widgetMarkedDays(const [], now: DateTime(2026, 12, 15, 8));
      expect(marks.toJson()['from'], '2026-12-01');
      expect(marks.toJson()['to'], '2027-01-31');
    });

    test('January 31 runs to the end of February', () {
      final marks = widgetMarkedDays(const [], now: DateTime(2028, 1, 31, 23));
      expect(marks.toJson()['to'], '2028-02-29'); // a leap year
    });
  });

  group('what marks a day', () {
    test('a past open task marks; a completed one does not', () {
      final marks = widgetMarkedDays([
        _task('late', dueAt: DateTime(2026, 11, 3, 9)),
        _task('done', dueAt: DateTime(2026, 11, 29, 8), done: true),
      ], now: now);
      expect(_keys(marks), ['2026-11-03']);
    });

    test('a "when" day and a due day both mark', () {
      final marks = widgetMarkedDays([
        _task(
          'both',
          startAt: DateTime(2026, 11, 10),
          dueAt: DateTime(2026, 11, 12, 17),
        ),
        _task('whenOnly', startAt: DateTime(2026, 11, 20)),
        _task('dateless'),
      ], now: now);
      expect(_keys(marks), ['2026-11-10', '2026-11-12', '2026-11-20']);
    });

    test('a multi-day event marks each day, its end exclusive', () {
      final marks = widgetMarkedDays(
        const [],
        events: [
          _event(
            'trip',
            DateTime(2026, 11, 30, 22),
            DateTime(2026, 12, 2), // midnight: Dec 2 is NOT touched
          ),
        ],
        now: now,
      );
      expect(_keys(marks), ['2026-11-30', '2026-12-01']);
    });

    test('an all-day event marks exactly one day', () {
      final marks = widgetMarkedDays(
        const [],
        events: [
          _event(
            'holiday',
            DateTime(2026, 12, 5),
            DateTime(2026, 12, 6),
            allDay: true,
          ),
        ],
        now: now,
      );
      expect(_keys(marks), ['2026-12-05']);
    });

    test('outside the window is dropped, on both sides', () {
      final marks = widgetMarkedDays(
        [
          _task('october', dueAt: DateTime(2026, 10, 31, 12)),
          _task('january', dueAt: DateTime(2027, 1, 2, 12)),
          _task('lastDay', dueAt: DateTime(2026, 12, 31, 23, 59)),
        ],
        events: [
          // Began last month: only its days from the 1st on.
          _event('spill', DateTime(2026, 10, 31, 9), DateTime(2026, 11, 2, 9)),
        ],
        now: now,
      );
      expect(_keys(marks), ['2026-11-01', '2026-11-02', '2026-12-31']);
    });

    test("equals Home's dot set, clipped to the window", () {
      final random = Random(495);
      DateTime at() => DateTime(
        2026,
        9 + random.nextInt(6),
        1 + random.nextInt(31),
        random.nextInt(24),
        random.nextInt(60),
      );
      for (var round = 0; round < 20; round++) {
        final tasks = [
          for (var i = 0; i < 25; i++)
            _task(
              't$i',
              dueAt: random.nextBool() ? at() : null,
              startAt: random.nextInt(3) == 0 ? at() : null,
              done: random.nextInt(4) == 0,
            ),
        ];
        final events = [
          for (var i = 0; i < 10; i++)
            () {
              final start = at();
              return _event(
                'e$i',
                start,
                start.add(Duration(hours: random.nextInt(80))),
                allDay: false,
              );
            }(),
        ];
        final from = DateTime(2026, 11, 1), to = DateTime(2026, 12, 31);
        final home = {
          ...daysWithTasks(tasks),
          ...daysWithEvents(events),
        }.where((d) => !d.isBefore(from) && !d.isAfter(to)).toList()..sort();
        final marks = widgetMarkedDays(tasks, events: events, now: now);
        expect(marks.days, home, reason: 'round $round');
        expect(marks.days.toSet(), hasLength(marks.days.length));
      }
    });
  });

  group('the snapshot', () {
    final tasks = [
      _task('late', dueAt: DateTime(2026, 11, 3, 9), projectId: 'P1'),
      _task('next', dueAt: DateTime(2026, 12, 15, 12)),
    ];
    final events = [
      _event('meeting', DateTime(2026, 11, 30, 11), DateTime(2026, 11, 30, 12)),
    ];

    test('carries marks with from, to and days, and stays v6', () {
      final json =
          jsonDecode(
                jsonEncode(
                  buildWidgetSnapshot(tasks, events: events, now: now).toJson(),
                ),
              )
              as Map<String, dynamic>;
      expect(json['v'], 6);
      expect(json['marks'], {
        'from': '2026-11-01',
        'to': '2026-12-31',
        'days': ['2026-11-03', '2026-11-30', '2026-12-15'],
      });
      // Dates only: no title and no id rides along.
      final raw = jsonEncode(json['marks']);
      expect(raw, isNot(contains('Secret')));
      expect(raw, isNot(contains('late')));
    });

    test('"Private widget" leaves the marks as they are', () {
      final open = buildWidgetSnapshot(tasks, events: events, now: now);
      final hidden = buildWidgetSnapshot(
        tasks,
        events: events,
        now: now,
        hideTitles: true,
      );
      expect(hidden.marks!.toJson(), open.marks!.toJson());
    });

    test('no events (a shared or mine scope) means task days only', () {
      final snap = buildWidgetSnapshot(tasks, now: now);
      expect(_keys(snap.marks!), ['2026-11-03', '2026-12-15']);
    });

    test('an empty list still writes the field, with no days', () {
      final json = buildWidgetSnapshot(const [], now: now).toJson();
      expect(json['marks'], {
        'from': '2026-11-01',
        'to': '2026-12-31',
        'days': <String>[],
      });
    });

    test("the server's twin is the snapshot's marks", () {
      expect(
        buildWidgetServerMarks(tasks, events: events, now: now),
        buildWidgetSnapshot(tasks, events: events, now: now).marks!.toJson(),
      );
    });

    test('the calendar words: seven weekdays Monday first, and the week', () {
      final en = buildWidgetSnapshot(const [], now: now).strings;
      expect(en['calendarWeekdays']!.split(' '), [
        'Mo',
        'Tu',
        'We',
        'Th',
        'Fr',
        'Sa',
        'Su',
      ]);
      expect(en['calendarWeek'], 'Week {week}');

      AwI18n.instance.setActiveCached(const Locale('tr'));
      final tr = buildWidgetSnapshot(const [], now: now).strings;
      final days = tr['calendarWeekdays']!.split(' ');
      expect(days, hasLength(7));
      expect(days.first, 'Pt');
      expect(days.last, 'Pz'); // the owner's, not CLDR's "Pa"
      expect(tr['calendarWeek'], contains('{week}'));
    });
  });

  group('HomeWidgetHost.requestUpdate', () {
    late FakeHomeWidgetChannel plugin;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      plugin = FakeHomeWidgetChannel()..install();
    });

    tearDown(() {
      plugin.uninstall();
      debugDefaultTargetPlatformOverride = null;
    });

    List<Map> updates() => [
      for (final call in plugin.calls)
        if (call.method == 'updateWidget') call.arguments as Map,
    ];

    test('reloads the list, then the calendar, on iOS', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await const HomeWidgetHost().requestUpdate();
      final calls = updates();
      expect(calls, hasLength(2));
      expect(calls.first['ios'], kWidgetIosName);
      expect(calls.last['ios'], kWidgetIosCalendarName);
      expect(kWidgetIosCalendarName, 'AllisWellCalendarWidget');
    });

    test('reloads only the list on Android', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await const HomeWidgetHost().requestUpdate();
      final calls = updates();
      expect(calls, hasLength(1));
      expect(calls.single['android'], kWidgetAndroidProvider);
    });
  });
}
