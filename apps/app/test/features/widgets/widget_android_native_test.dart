import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

/// The Android list widget is drawn by RemoteViews XML and Kotlin, and no Dart
/// test can run either. This pins the claims those files must keep making:
/// the round 17 header clock (OPH-253, moved here from
/// `widget_clock_native_test.dart`) and the OPH-497 restyle (no "+" button, no
/// open-today count, no priority or project dot, a project-colored completion
/// ring with a neutral inner ring when the color fails 3:1).
///
/// Structure, not formatting: the assertions name ids, constants and remotable
/// method names, so reindenting never fails the suite.
void main() {
  const res = 'android/app/src/main/res';
  const kotlinDir = 'android/app/src/main/kotlin/com/alliswell/alliswell';
  final layout = File('$res/layout/tasks_widget.xml').readAsStringSync();
  final row = File('$res/layout/tasks_widget_row.xml').readAsStringSync();
  final provider = File('$kotlinDir/TasksWidgetProvider.kt').readAsStringSync();
  final service = File('$kotlinDir/TasksWidgetService.kt').readAsStringSync();
  final lists = File('$kotlinDir/WidgetLists.kt').readAsStringSync();
  final colors = File('$res/values/colors.xml').readAsStringSync();
  final nightColors = File('$res/values-night/colors.xml').readAsStringSync();

  /// The opening tag of the element whose id is [id].
  String element(String xml, String id) {
    final at = xml.indexOf('android:id="@+id/$id"');
    expect(at, isNot(-1), reason: '$id is missing');
    final start = xml.lastIndexOf('<', at);
    return xml.substring(start, xml.indexOf('>', at) + 1);
  }

  group('Android draws the same header (C1, C2, C5)', () {
    test('the layout carries a TextClock, not a TextView we update', () {
      // TextClock is a @RemoteView and ticks inside the launcher's host for
      // free. A TextView would need a refresh per minute (C4 forbids it).
      expect(layout, contains('<TextClock'));
      expect(layout, contains('android:id="@+id/aw_clock"'));
    });

    test('the clock is bold, in the header ink, with tabular digits', () {
      final clock = element(layout, 'aw_clock');
      expect(clock, contains('android:textStyle="bold"'));
      expect(clock, contains('@color/aw_widget_text'));
      expect(
        clock,
        contains('android:fontFeatureSettings="tnum"'),
        reason: 'without tabular figures the header jitters every minute (C2)',
      );
    });

    test('the clock hugs the trailing edge, centred on the header', () {
      expect(layout, contains('android:gravity="end"'));
      expect(layout, contains('android:gravity="center_vertical"'));
    });

    test('the provider pushes the app\'s pattern into BOTH clock slots', () {
      expect(provider, contains('"setFormat12Hour"'));
      expect(provider, contains('"setFormat24Hour"'));
      expect(provider, contains('clockFormat'));
    });
  });

  group('OPH-497: the header loses the "+" and the open count', () {
    test('no aw_open_today and no aw_add anywhere', () {
      for (final file in [layout, provider]) {
        expect(file, isNot(contains('aw_open_today')));
        expect(file, isNot(contains('aw_add')));
      }
      expect(File('$res/drawable/ic_widget_add.xml').existsSync(), isFalse);
    });

    test('the clock is as big as the day number', () {
      expect(element(layout, 'aw_clock'), contains('android:textSize="40sp"'));
      expect(element(layout, 'aw_day'), contains('android:textSize="40sp"'));
    });

    test('the weekday and month stack to the number\'s height', () {
      for (final id in ['aw_day', 'aw_weekday', 'aw_month']) {
        expect(
          element(layout, id),
          contains('android:includeFontPadding="false"'),
        );
      }
      expect(
        element(layout, 'aw_weekday'),
        contains('android:textSize="18sp"'),
      );
      expect(element(layout, 'aw_month'), contains('android:textSize="18sp"'));
    });

    // Review fix: a fixed 40sp clock measured first left the weighted
    // weekday column nothing at 180dp or with a 12-hour pattern; the stack
    // wrapped and the clock clipped.
    test('the clock autosizes and the weekday/month stay one line', () {
      final clock = element(layout, 'aw_clock');
      expect(clock, contains('android:autoSizeTextType="uniform"'));
      expect(clock, contains('android:autoSizeMinTextSize="20sp"'));
      expect(clock, contains('android:autoSizeMaxTextSize="40sp"'));
      expect(clock, contains('android:layout_weight="1"'));
      for (final id in ['aw_weekday', 'aw_month']) {
        final line = element(layout, id);
        expect(line, contains('android:maxLines="1"'), reason: id);
        expect(line, contains('android:ellipsize="end"'), reason: id);
        expect(line, contains('android:autoSizeTextType="uniform"'));
      }
      // The stack and the clock share a shortfall by weight; neither is a
      // 0dp column that only gets what the other left.
      final stack = layout.substring(
        layout.lastIndexOf('<LinearLayout', layout.indexOf('aw_weekday')),
        layout.indexOf('aw_weekday'),
      );
      expect(stack, contains('android:layout_width="wrap_content"'));
      expect(stack, contains('android:layout_weight="1"'));
    });

    test('the weekday is semibold-ish like iOS, not bold', () {
      final weekday = element(layout, 'aw_weekday');
      expect(weekday, contains('android:fontFamily="sans-serif-medium"'));
      expect(weekday, isNot(contains('android:textStyle="bold"')));
    });

    test('the outer inset is smaller, so rows get wider', () {
      expect(layout, isNot(contains('android:padding="12dp"')));
      expect(layout, contains('android:paddingStart="8dp"'));
      expect(layout, contains('android:paddingEnd="8dp"'));
    });
  });

  group('OPH-497: rows lose their dots, the ring carries the project', () {
    test('no aw_dot in the row layout or the service', () {
      expect(row, isNot(contains('aw_dot')));
      expect(service, isNot(contains('aw_dot')));
    });

    test('the check is a 28dp frame of ring, fill and inner ring', () {
      final check = element(row, 'aw_check');
      expect(check, startsWith('<FrameLayout'));
      expect(check, contains('android:layout_width="28dp"'));
      expect(check, contains('android:layout_height="28dp"'));
      for (final id in ['aw_check_ring', 'aw_check_fill', 'aw_check_inner']) {
        expect(row, contains('android:id="@+id/$id"'));
      }
      expect(element(row, 'aw_title'), contains('android:textSize="16sp"'));
    });

    test('the ring is tinted only with API 24 remotable methods', () {
      expect(service, contains('"setColorFilter"'));
      expect(service, contains('widgetRingNeedsInner'));
      // API 31+: would crash every launcher below Android 12 (minSdk 24).
      expect(service, isNot(contains('setColorStateList')));
      expect(service, isNot(contains('setImageTintList')));
      expect(service, isNot(contains('setColorInt')));
    });

    // Review fix: a ring tint int resolved in the service went stale after a
    // launcher light/dark switch. Without a project color the ring is a
    // drawable whose stroke is an @color resource the launcher resolves.
    test('a ring without a project color follows the launcher theme', () {
      for (final name in ['secondary', 'success']) {
        final drawable = File(
          '$res/drawable/widget_check_ring_$name.xml',
        ).readAsStringSync();
        expect(drawable, contains('android:color="@color/aw_widget_$name"'));
        expect(service, contains('R.drawable.widget_check_ring_$name'));
      }
      expect(service, isNot(contains('R.color.aw_widget_secondary')));
      expect(service, isNot(contains('R.color.aw_widget_success')));
      expect(service, contains('"setColorFilter", Color.TRANSPARENT'));
      expect(service, contains('widgetRingNeedsInnerInEitherTheme('));
      expect(service, contains('Configuration.UI_MODE_NIGHT_YES'));
      expect(service, contains('Configuration.UI_MODE_NIGHT_NO'));
    });

    test('the complete target is labelled for TalkBack, like iOS', () {
      expect(service, contains('setContentDescription('));
      expect(service, contains('R.id.aw_check,'));
      expect(
        service,
        contains('widgetCompleteLabel(row.title, completePattern)'),
      );
      expect(service, contains('optString("completeTask")'));
      expect(lists, contains('pattern.replace("{title}", title)'));
    });

    test('the contrast rule is WCAG\'s, in Kotlin', () {
      expect(lists, contains('const val WIDGET_RING_MIN_CONTRAST = 3.0'));
      for (final constant in ['0.2126', '0.7152', '0.0722', '0.03928']) {
        expect(lists, contains(constant));
      }
      // Color.luminance is API 26; the helper computes it itself.
      expect(lists, isNot(contains('Color.luminance')));
    });

    test('the done fill is the success token in both themes (W1)', () {
      expect(
        colors,
        contains('<color name="aw_widget_success">#FF0D7A33</color>'),
      );
      expect(
        nightColors,
        contains('<color name="aw_widget_success">#FF30D158</color>'),
      );
    });

    test('regression: the "+N" row draws no circle', () {
      // Before OPH-497 the "+N" row drew "○" and wired nothing: a circle that
      // completes nothing. Its id is empty; the check must be GONE for it.
      final branch = RegExp(
        r'if \(row\.id\.isEmpty\(\)\) \{[\s\S]*?\}',
      ).firstMatch(service);
      expect(branch, isNotNull, reason: 'the "+N" branch is missing');
      expect(
        branch!.group(0),
        contains('setViewVisibility(R.id.aw_check, View.GONE)'),
      );
      // ...and it returns before any completion fill-in can be attached.
      expect(branch.group(0), contains('return views'));
    });
  });

  group('the ring contrast rule, mirrored in Dart', () {
    // The threshold the Kotlin follows: a project color under 3:1 against the
    // widget background (W2, non-text boundary) gets a neutral inner ring.
    double channel(int c) {
      final s = c / 255;
      return s <= 0.03928 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4) * 1;
    }

    double luminance(int rgb) =>
        0.2126 * channel((rgb >> 16) & 0xFF) +
        0.7152 * channel((rgb >> 8) & 0xFF) +
        0.0722 * channel(rgb & 0xFF);

    double ratio(int a, int b) {
      final la = luminance(a), lb = luminance(b);
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    bool needsInner(int color, int bg) => ratio(color, bg) < 3.0;

    const lightBg = 0xFFFFFF, darkBg = 0x151F3C;

    test('light theme', () {
      expect(needsInner(0xFFFFFF, lightBg), isTrue); // white on white
      expect(needsInner(0x0A5CFF, lightBg), isFalse); // primary, ~5.6:1
      expect(needsInner(0xFFFF00, lightBg), isTrue); // yellow, ~1.07:1
    });

    test('dark theme', () {
      expect(needsInner(0x1A1A1A, darkBg), isTrue); // near-black on navy
      expect(needsInner(0x3E9BFF, darkBg), isFalse); // dark primary
    });

    test('the stale tint the review caught: light grey on the dark bg', () {
      // aw_widget_secondary light (#44536F) is ~2.1:1 on the dark background.
      expect(ratio(0x44536F, darkBg), lessThan(3.0));
    });

    test('either theme failing shows the inner ring', () {
      bool either(int color) =>
          needsInner(color, lightBg) || needsInner(color, darkBg);
      expect(either(0xFFFF00), isTrue); // fails light only
      expect(either(0x1A1A1A), isTrue); // fails dark only
      expect(either(0xE53935), isFalse); // red: 4.2:1 light, 3.8:1 dark
    });
  });
}
