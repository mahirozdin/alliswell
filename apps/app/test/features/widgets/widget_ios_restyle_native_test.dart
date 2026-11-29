import 'package:flutter_test/flutter_test.dart';

import 'ios_widget_swift.dart';

/// OPH-497 — the owner's restyle of the iOS list widget, pinned in the Swift
/// no Dart test can run: the project color moved into the completion circle's
/// ring (the trailing project dot and the leading priority dot are gone), the
/// widget draws its own tighter inset, and the header's number and clock share
/// one size. The ring's contrast fallback is driven by
/// RunnerTests/WidgetDayPickTests.swift (`awRingNeedsNeutralInner`).
void main() {
  final swift = readIosWidgetSwift();
  final squashed = squashSwift(swift);

  String slice(String from, String to) => swift.substring(
    swift.indexOf(from),
    swift.indexOf(to, swift.indexOf(from)),
  );

  group('rows: the project color is the ring', () {
    test('no priority dot, no trailing project dot', () {
      expect(swift, isNot(contains('priorityColor')));
      final row = slice('struct AWTaskRowView', 'struct AWEventRowView');
      expect(
        row,
        isNot(contains('Circle().fill(color).frame(width: 8, height: 8)')),
      );
      expect(row, isNot(contains('frame(width: 6, height: 6)')));
    });

    test('both circle branches draw AWCheckCircle in the 28 pt frame', () {
      final row = slice('private var rowContent', 'struct AWCheckCircle');
      expect(
        'AWCheckCircle(done: row.done, ringHex: row.projectColor)'.allMatches(
          row,
        ),
        hasLength(2),
        reason: 'the button (iOS 17+) and the Link (iOS 16, server-only, done)',
      );
      expect('.frame(width: 28, height: 28)'.allMatches(row), hasLength(2));
      expect(row, contains('.contentShape(Rectangle())'));
      expect(row, contains('.buttonStyle(.plain)'));
      expect(
        row,
        contains('awCompleteLabel(title: row.title, strings: strings)'),
      );
      expect(row, isNot(contains('Image(systemName: "circle")')));
    });

    test('the ring falls back to a neutral inner ring under 3:1', () {
      final circle = slice('struct AWCheckCircle', 'struct AWEventRowView');
      expect(circle, contains('awRingNeedsNeutralInner(hex: ringHex'));
      expect(circle, contains('awSuccess'));
      expect(circle, contains('.frame(width: 20, height: 20)'));
      expect(swift, contains('let kAWRingMinContrast = 3.0'));
      expect(swift, contains('let awSuccess = awThemed('));
    });

    test('the title is a size up', () {
      expect(squashed, contains('.font(compact ? .subheadline : .callout)'));
      expect(
        squashed,
        isNot(contains('.font(compact ? .caption : .footnote)')),
      );
      expect(
        squashed,
        contains(
          '@ScaledMetric(relativeTo: .callout) private var rowTextHeight: '
          'CGFloat = 21',
        ),
        reason: 'the medium fit measures the row the title now draws',
      );
    });
  });

  group('insets: the widget draws its own', () {
    test('the configurable widget turns the system margins off', () {
      final widget = slice(
        'struct AllisWellConfigurableWidget',
        '.contentMarginsDisabled()',
      );
      expect(widget, contains('AppIntentConfiguration('));
      expect(swift, contains('.contentMarginsDisabled()'));
    });

    test('the lock screen keeps the system margins', () {
      final margins = slice(
        'struct AWAccessoryMargins',
        'struct AWWidgetRootView',
      );
      expect(margins, contains(r'@Environment(\.widgetContentMargins)'));
      expect(margins, contains('if awIsAccessory(family)'));
      expect(margins, contains('content.padding(margins)'));
      expect(swift, contains('.modifier(AWAccessoryMargins())'));
    });
  });

  group('header: one size for the day and the clock', () {
    final header = slice('struct AWDateHeader', 'struct AWTaskRowView');

    test('the day number and the clock are both 40 pt bold rounded', () {
      expect(
        '.font(.system(size: 40, weight: .bold, design: .rounded))'.allMatches(
          header,
        ),
        hasLength(2),
      );
      expect(header, contains('Text(date.day)'));
      expect(header, contains('Text(clock)'));
    });

    // Review fix: a 12-hour 40 pt clock beside "Wednesday" on a 292 pt large
    // card truncated the weekday before the clock scaled down.
    test('the clock shrinks before the weekday truncates', () {
      final clock = header.substring(header.indexOf('Text(clock)'));
      expect(clock, contains('.minimumScaleFactor(0.6)'));
      expect(clock, isNot(contains('.layoutPriority(1)')));
      expect(
        '.layoutPriority(1)'.allMatches(header),
        hasLength(2),
        reason: 'the day number and the weekday/month stack',
      );
      final stack = header.substring(
        header.indexOf('Text(date.weekday)'),
        header.indexOf('Text(clock)'),
      );
      expect('.minimumScaleFactor(0.8)'.allMatches(stack), hasLength(2));
    });

    test('no "+" and no open count', () {
      expect(header, isNot(contains('openToday')));
      expect(header, isNot(contains('AWAddLink')));
      expect(swift, isNot(contains('addLabel')));
    });
  });
}
