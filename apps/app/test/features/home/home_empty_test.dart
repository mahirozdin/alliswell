import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:alliswell/src/app.dart';
import 'package:alliswell/src/core/quick_parse.dart';
import 'package:alliswell/src/core/retry.dart';
import 'package:alliswell/src/features/auth/data/secret_store.dart';
import 'package:alliswell/src/features/auth/data/token_storage.dart';
import 'package:alliswell/src/features/auth/providers.dart';
import 'package:alliswell/src/features/ee/providers.dart';
import 'package:alliswell/src/features/home/home_create.dart';
import 'package:alliswell/src/features/import/ui/import_wizard_screen.dart';
import 'package:alliswell/src/features/notes/ui/note_editor_screen.dart';
import 'package:alliswell/src/features/tasks/ui/task_create_sheet.dart';
import 'package:alliswell/src/i18n/i18n.dart';
import 'package:alliswell/src/notifications/alarm_overlay.dart'
    show alarmClockProvider;
import 'package:alliswell/src/router.dart';

import '../auth/test_support.dart';
import '../projects/fake_api.dart';
import '../../support/sync_overrides.dart';

/// OPH-404 (U-28, A-12, research `ux-core-screens.md` §4.1; DESIGN §50):
/// Home empty for somebody who has never added a task is not Home empty for
/// somebody who finished everything. The first is asked what to add first
/// (OPH-501, ADR-0074), each answer opening a real creation; the second
/// gets "all caught up" — and no beach umbrella.
void main() {
  setUp(() => AwI18n.instance.setActiveCached(const Locale('en')));

  Future<void> pump(
    WidgetTester tester,
    FakeApi api, {
    Size size = const Size(390, 844),
    List<Override> more = const [],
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
          ...more,
        ],
        child: const AllisWellApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  final firstRun = find.byKey(const Key('home-empty-first-run'));
  final done = find.byKey(const Key('home-empty-done'));

  final task = find.byKey(const Key('home-first-task'));
  final alarm = find.byKey(const Key('home-first-alarm'));
  final note = find.byKey(const Key('home-first-note'));
  final quickField = find.descendant(
    of: find.byKey(const Key('home-quick-add')),
    matching: find.byType(EditableText),
  );

  Override only(Set<String> granted) =>
      canProvider.overrideWith((ref, id) => granted.contains(id));

  testWidgets('a new account: "No tasks yet", the one question with three '
      'answers, and a way to move in', (tester) async {
    await pump(tester, FakeApi());

    expect(firstRun, findsOneWidget);
    expect(done, findsNothing);
    expect(find.text('No tasks yet'), findsOneWidget);
    expect(
      find.text(
        'What should we add first? Pick one, or type in the box above.',
      ),
      findsOneWidget,
    );
    for (final (choice, label) in [
      (task, 'Task'),
      (alarm, 'Alarm'),
      (note, 'Note'),
    ]) {
      expect(find.descendant(of: choice, matching: find.text(label)), findsOne);
    }
    expect(find.byIcon(Icons.beach_access_outlined), findsNothing);

    // The import link opens the Todoist / TickTick wizard (DESIGN §37).
    expect(find.text('Move in from Todoist or TickTick'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('home-empty-import')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-empty-import')));
    await tester.pumpAndSettle();
    expect(find.byType(ImportWizardScreen), findsOneWidget);
  });

  // OPH-501 (ADR-0074): each choice starts a real creation and saves nothing.
  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets(
      'Task (${size.width.toInt()} px): the quick-add field, focused, '
      'holding an example to edit',
      (tester) async {
        final api = FakeApi();
        await pump(tester, api, size: size);
        EditableText field() => tester.widget<EditableText>(quickField);
        expect(field().focusNode.hasFocus, isFalse);

        await tester.ensureVisible(task);
        await tester.pumpAndSettle();
        await tester.tap(task);
        await tester.pumpAndSettle();

        expect(field().focusNode.hasFocus, isTrue);
        expect(field().controller.text, 'tomorrow 3pm dentist #health');
        // Read as it is typed: the date and the tag are chips already.
        expect(find.byKey(const Key('quick-add-token-due')), findsOneWidget);
        expect(find.byKey(const Key('quick-add-token-tag-0')), findsOneWidget);
        expect(api.tasks, isEmpty);
        expect(firstRun, findsOneWidget);
      },
    );
  }

  testWidgets('Task never replaces what is already typed', (tester) async {
    await pump(tester, FakeApi());
    await tester.enterText(quickField, 'buy milk');
    await tester.pumpAndSettle();
    await tester.ensureVisible(task);
    await tester.pumpAndSettle();
    await tester.tap(task);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(quickField).controller.text, 'buy milk');
  });

  for (final lang in const ['en', 'tr']) {
    test('the $lang example is one the offline parser reads', () {
      AwI18n.instance.setActiveCached(Locale(lang));
      final parse = awParseQuickAdd(
        'home.firstRunTaskExample'.tr(),
        AwQuickParseOptions(now: DateTime(2026, 12, 22, 10), language: lang),
      );
      expect(parse.title, lang == 'tr' ? 'diş hekimi' : 'dentist');
      expect(parse.dueAt, DateTime(2026, 12, 23, 15));
      expect(parse.tagNames, [lang == 'tr' ? 'sağlık' : 'health']);
    });
  }

  testWidgets('Alarm: the new-task form, urgent on, two minutes from now — '
      'tomorrow when it is 23:59 — and nothing saved before Add', (
    tester,
  ) async {
    final api = FakeApi();
    await pump(
      tester,
      api,
      more: [
        alarmClockProvider.overrideWithValue(
          () => DateTime(2031, 3, 14, 23, 59, 40),
        ),
      ],
    );
    await tester.ensureVisible(alarm);
    await tester.pumpAndSettle();
    await tester.tap(alarm);
    await tester.pumpAndSettle();

    final sheet = tester.widget<TaskCreateSheet>(find.byType(TaskCreateSheet));
    expect(sheet.initialDue, DateTime(2031, 3, 15, 0, 1));
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('task-sheet-urgent'), skipOffstage: false),
          )
          .value,
      isTrue,
    );
    expect(api.tasks, isEmpty);

    await tester.enterText(
      find.byKey(const Key('task-sheet-title')),
      'Look up',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('task-sheet-create')));
    await tester.pumpAndSettle();
    final saved = api.tasks.single;
    expect(saved['isUrgent'], isTrue);
    expect(
      DateTime.parse(saved['dueAt'] as String).toLocal(),
      DateTime(2031, 3, 15, 0, 1),
    );
    // "An hour before" is already past: saved, it would greet the first alarm
    // with a missed-alarm card.
    expect(saved['remindAt'], isNull);
  });

  testWidgets('Alarm: a look at the date, cancelled or accepted, brings no '
      'reminder that has already passed', (tester) async {
    final api = FakeApi();
    // The date picker reads the real clock and reaches five years.
    final real = DateTime.now();
    final tomorrow = DateTime(real.year, real.month, real.day + 1, 14);
    await pump(
      tester,
      api,
      more: [alarmClockProvider.overrideWithValue(() => tomorrow)],
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(alarm);
    await tester.enterText(
      find.byKey(const Key('task-sheet-title')),
      'Look up',
    );
    await tester.pumpAndSettle();
    final due = find.byKey(const Key('task-sheet-due'));
    final remindSet = find.byTooltip('task.clearReminder'.tr());
    await tap(due);
    await tap(find.text('Cancel').last);
    expect(remindSet, findsNothing);

    await tap(due);
    await tap(find.text('OK'));
    await tap(find.text('OK'));
    expect(remindSet, findsNothing);

    await tap(find.byKey(const Key('task-sheet-create')));
    final saved = api.tasks.single;
    expect(
      DateTime.parse(saved['dueAt'] as String).toLocal(),
      DateTime(real.year, real.month, real.day + 1, 14, 2),
    );
    expect(saved['remindAt'], isNull);
  });

  test('two minutes from now is a whole minute, and a new day or year', () {
    expect(
      awFirstAlarmTime(DateTime(2026, 12, 22, 14, 30, 59)),
      DateTime(2026, 12, 22, 14, 32),
    );
    expect(
      awFirstAlarmTime(DateTime(2026, 12, 31, 23, 59)),
      DateTime(2027, 1, 1, 0, 1),
    );
  });

  testWidgets('Note: an empty note editor, no note made', (tester) async {
    final api = FakeApi();
    await pump(tester, api);
    await tester.ensureVisible(note);
    await tester.pumpAndSettle();
    await tester.tap(note);
    await tester.pumpAndSettle();
    final editor = tester.widget<NoteEditorScreen>(
      find.byType(NoteEditorScreen),
    );
    expect(editor.noteId, isNull);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(NoteEditorScreen)),
    );
    expect(container.read(routerProvider).state.uri.path, '/notes/new');
    expect(api.notes, isEmpty);
  });

  group('a choice needs its permission', () {
    for (final (granted, shown) in [
      (<String>{'tasks.create', 'alarms.create_urgent'}, {task, alarm}),
      ({'notes.create'}, {note}),
      ({'tasks.create', 'notes.create'}, {task, note}),
      // An alarm is a task: the alarm verb alone opens nothing.
      ({'alarms.create_urgent'}, <Finder>{}),
    ]) {
      testWidgets('$granted', (tester) async {
        await pump(tester, FakeApi(), more: [only(granted)]);
        expect(firstRun, findsOneWidget);
        for (final choice in [task, alarm, note]) {
          expect(choice, shown.contains(choice) ? findsOne : findsNothing);
        }
        // With nothing to pick, nothing is asked.
        expect(
          find.textContaining('What should we add first?'),
          shown.isEmpty ? findsNothing : findsOne,
        );
        expect(find.byKey(const Key('home-empty-import')), findsOneWidget);
      });
    }
  });

  for (final lang in const ['en', 'tr']) {
    testWidgets('$lang, 360 px at 2.0 text: no overflow, 44 px targets with a '
        'name and a tap action', (tester) async {
      AwI18n.instance.setActiveCached(Locale(lang));
      final semantics = tester.ensureSemantics();
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, FakeApi(), size: const Size(360, 740));
      expect(tester.takeException(), isNull);
      for (final (choice, label) in [
        (task, lang == 'tr' ? 'Görev' : 'Task'),
        (alarm, 'Alarm'),
        (note, lang == 'tr' ? 'Not' : 'Note'),
      ]) {
        await tester.ensureVisible(choice);
        await tester.pumpAndSettle();
        final rect = tester.getRect(choice);
        expect(rect.height, greaterThanOrEqualTo(44));
        expect(rect.width, greaterThanOrEqualTo(44));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(360));
        // The word is drawn whole, on one line, inside its button.
        final text = find.descendant(of: choice, matching: find.text(label));
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: text, matching: find.byType(RichText)),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(
            paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5,
          ),
        );
        expect(
          tester.getSemantics(choice),
          matchesSemantics(
            label: label,
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            isFocusable: true,
            hasTapAction: true,
            hasFocusAction: true,
          ),
        );
      }
      semantics.dispose();
    });
  }

  testWidgets('every task finished: "All caught up", no first-run '
      'buttons', (tester) async {
    final api = FakeApi()
      ..seedTask(
        title: 'Filed last month',
        status: 'completed',
        completedAt: DateTime.now()
            .subtract(const Duration(days: 30))
            .toUtc()
            .toIso8601String(),
      );
    await pump(tester, api);

    expect(done, findsOneWidget);
    expect(firstRun, findsNothing);
    expect(find.text('All caught up'), findsOneWidget);
    expect(find.text('Nothing left open.'), findsOneWidget);
    for (final choice in [task, alarm, note]) {
      expect(choice, findsNothing);
    }
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    expect(find.byIcon(Icons.beach_access_outlined), findsNothing);
  });

  testWidgets('an idea in the Inbox is not a first run either', (tester) async {
    await pump(tester, FakeApi()..seedTask(title: 'Maybe', status: 'inbox'));
    expect(done, findsOneWidget);
    expect(firstRun, findsNothing);
  });

  testWidgets('Turkish copy (A-12)', (tester) async {
    AwI18n.instance.setActiveCached(const Locale('tr'));
    expect('home.firstRunTitle'.tr(), 'Henüz görev yok');
    expect(
      'home.firstRunAsk'.tr(),
      'İlk ne ekleyelim? Birini seç ya da yukarıdaki kutuya yaz.',
    );
    expect('home.allCaughtUp'.tr(), 'Bugünlük bu kadar');
    expect('home.allCaughtUpBody'.tr(), 'Açık görevin kalmadı.');
  });
}
