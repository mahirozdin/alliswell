import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:alliswell/src/features/widgets/widget_host.dart';

import 'ios_widget_swift.dart';

/// OPH-496 — the iOS calendar widget ("Takvim") is drawn in Swift, which no
/// Dart test can run. `widget_calendar_data_test.dart` owns the marks; this
/// owns the claim that the native file still reads them the agreed way: the
/// same kind on both sides, the deep link, the one size, and no product rule
/// in native code (DESIGN §8 W9). Structure, not formatting — the
/// `widget_clock_native_test.dart` pattern. The pure Swift (the grid, the ISO
/// week, the labels) is driven by RunnerTests/WidgetDayPickTests.swift.
void main() {
  const calendarPath = 'ios/AllisWellWidget/AWCalendarWidget.swift';
  final calendar = File(calendarPath).readAsStringSync();
  final bundle = File(
    'ios/AllisWellWidget/AllisWellWidgetBundle.swift',
  ).readAsStringSync();
  final swift = readIosWidgetSwift();
  final model = File('ios/Shared/AWSnapshotModel.swift').readAsStringSync();

  /// [source] without its `//` comments, so a pin about code is not met (or
  /// broken) by the prose around it.
  String code(String source) => source
      .split('\n')
      .map((line) {
        final at = line.indexOf('//');
        return at < 0 ? line : line.substring(0, at);
      })
      .join('\n');

  group('the calendar widget is wired (OPH-496)', () {
    test('one kind, spelled the same in Swift and Dart', () {
      expect(kWidgetIosCalendarName, 'AllisWellCalendarWidget');
      expect(
        swift,
        contains('let kAWCalendarWidgetKind = "$kWidgetIosCalendarName"'),
        reason: 'HomeWidget.updateWidget(iOSName:) reloads this kind',
      );
      expect(
        squashSwift(calendar),
        contains('StaticConfiguration(kind: kAWCalendarWidgetKind'),
      );
    });

    test('it is in the bundle, beside the configurable widget', () {
      expect(bundle, contains('AWCalendarWidget()'));
      final block = bundle.substring(
        bundle.indexOf('if #available(iOS 17.0, *) {'),
        bundle.indexOf('}', bundle.indexOf('if #available(iOS 17.0, *) {')),
      );
      expect(block, contains('AllisWellConfigurableWidget()'));
      expect(block, contains('AWCalendarWidget()'));
      expect(calendar, contains('@available(iOS 17.0, *)'));
    });

    test('a tap opens the app on its calendar', () {
      expect(
        calendar,
        contains('.widgetURL(URL(string: "alliswell://calendar"))'),
      );
    });

    test('one size, drawn edge to edge by its own inset', () {
      expect(calendar, contains('.supportedFamilies([.systemMedium])'));
      expect(calendar, contains('.contentMarginsDisabled()'));
      expect(calendar, contains('.containerBackground(for: .widget)'));
    });

    test('a turn that stores a new view reloads the calendar too', () {
      final load = swift.substring(
        swift.indexOf('func loadAWDrawnSnapshot'),
        swift.indexOf('return turn.snapshot'),
      );
      expect(load, contains('reloadTimelines(ofKind: kWidgetKind)'));
      expect(load, contains('reloadTimelines(ofKind: kAWCalendarWidgetKind)'));
      expect(
        squashSwift(calendar),
        contains('await loadAWDrawnSnapshot(fetch: true)'),
        reason: 'the same local/server choice as the list widget',
      );
    });
  });

  group('the calendar reads the app\'s marks and words (W9)', () {
    test('it reads the snapshot\'s marks and the two strings keys', () {
      expect(code(calendar), contains('.marks'));
      expect(code(calendar), contains('awCalendarGrid('));
      expect(swift, contains('strings?["calendarWeekdays"]'));
      expect(swift, contains('strings?["calendarWeek"]'));
      expect(swift, contains('marks.days.contains(key)'));
    });

    test('native code carries no rule about which day is busy', () {
      final body = code(calendar);
      for (final word in ['buckets', 'views', 'dueAt', 'startAt', '.days']) {
        expect(
          body,
          isNot(contains(word)),
          reason:
              'the marks are Dart\'s (and the server twin\'s), never native',
        );
      }
      // The marks come from the drawn snapshot whole, not from a day or a
      // list narrowed out of it.
      expect(body, isNot(contains('forDay')));
      expect(body, isNot(contains('selecting')));
      expect(body, isNot(contains('awEntryContent')));
    });

    test('older snapshots decode: marks is optional and last', () {
      expect(model, contains('var marks: AWMarks? = nil'));
      expect(model, contains('struct AWMarks: Codable, Equatable'));
      final snapshot = model.substring(
        model.indexOf('struct AWSnapshot: Codable {'),
        model.indexOf('static let empty'),
      );
      expect(
        snapshot.trimRight().endsWith('var marks: AWMarks? = nil'),
        isTrue,
        reason: 'the last stored property, so every memberwise call compiles',
      );
    });

    test('today\'s number is onPrimary, not white (I-11)', () {
      expect(calendar, contains('awOnPrimary'));
      expect(code(calendar), isNot(contains('Color.white')));
      expect(swift, contains('awThemed(light: 0xFFFFFF, dark: 0x04234E)'));
      expect(swift, contains('awThemed(light: 0xD70015, dark: 0xFF6961)'));
    });

    // Review fixes: the cell sizes, the mark's opacity and the tinted home
    // screen come from the pure Swift RunnerTests drive — the view may not
    // carry its own numbers again.
    test('the cell reads the tested helpers, not its own numbers', () {
      final body = code(calendar);
      expect(body, contains('awCalendarDiscDiameter('));
      expect(body, contains('awCalendarNumberSize('));
      expect(body, contains('awCalendarMarkAlpha(dark: dark)'));
      expect(body, isNot(contains('dark ? 0.22')));
      expect(body, isNot(contains('min(rowHeight, columnWidth - 4, 22)')));
    });

    test('a tinted home screen still shows today\'s number', () {
      final body = code(calendar);
      expect(body, contains('@Environment(\\.widgetRenderingMode)'));
      expect(body, contains('accented: renderingMode == .accented'));
      expect(body, contains('awCalendarTodayMark(accented: accented)'));
      expect(body, contains('case .ring:'));
    });
  });
}
