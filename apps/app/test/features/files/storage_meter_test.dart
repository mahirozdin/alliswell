import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alliswell/src/core/kv/local_kv.dart';
import 'package:alliswell/src/features/files/providers.dart';
import 'package:alliswell/src/features/files/ui/storage_meter.dart';
import 'package:alliswell/src/i18n/i18n.dart';
import 'package:alliswell/src/search/search_recents.dart';
import 'package:alliswell/src/theme/theme.dart';
import 'package:alliswell/src/theme/tokens.dart';

import '../projects/fake_api.dart';
import '../shell/shell_harness.dart';

/// OPH-499 (ADR-0073) — the storage meter. The owner's ask: a free person's
/// 500 MB, shown as a percentage the way a drive shows it — at the foot of the
/// sidebar on a wide window, and somewhere sensible on a phone (Settings).
const _mb = 1024 * 1024;

void main() {
  setUp(() async {
    AwI18n.instance.setActiveCached(const Locale('en'));
    await localKv.remove(kSearchRecentsKey);
  });

  final meter = find.byKey(const Key('storage-meter'));

  /// The hosted address: a personal account, no team.
  Future<FakeApi> pumpApp(
    WidgetTester tester, {
    required Size size,
    int? quota,
    int used = 0,
  }) async {
    sizeTo(tester, size);
    final api = FakeApi()
      ..storageQuotaBytes = quota
      ..storageUsedBytes = used;
    await tester.pumpWidget(
      await teamApp(api, serverUrl: 'https://api.example.com'),
    );
    await tester.pumpAndSettle();
    return api;
  }

  group('PersonalStorage', () {
    PersonalStorage of(int used, int? quota) => PersonalStorage.fromJson({
      'usedBytes': used,
      'quotaBytes': quota,
      'fileCount': 1,
    });

    test('120 MB of 500 MB is 24 %', () {
      final s = of(120 * _mb, 500 * _mb);
      expect(s.percent, 24);
      expect(s.fraction, closeTo(0.24, 1e-9));
      expect(s.isFull, isFalse);
    });

    test('rounds down: 99.6 % is not yet "100 %"', () {
      expect(of(498 * _mb, 500 * _mb).percent, 99);
      expect(of(500 * _mb, 500 * _mb).percent, 100);
      expect(of(500 * _mb, 500 * _mb).isFull, isTrue);
    });

    test('an account over the ceiling reads full, never past it', () {
      final s = of(700 * _mb, 500 * _mb);
      expect(s.fraction, 1.0);
      expect(s.percent, 100);
      expect(s.isFull, isTrue);
    });

    test('no ceiling: nothing to measure, never full', () {
      final s = of(900 * _mb, null);
      expect(s.fraction, 0);
      expect(s.isFull, isFalse);
    });

    test('a missing or empty answer is zero, not a crash', () {
      final s = PersonalStorage.fromJson(const {});
      expect(s.usedBytes, 0);
      expect(s.quotaBytes, isNull);
      expect(s.fileCount, 0);
    });
  });

  testWidgets('wide window: the meter sits at the foot of the extended rail, '
      'with the percentage and "used of total"', (tester) async {
    await pumpApp(
      tester,
      size: const Size(1440, 900),
      quota: 500 * _mb,
      used: 120 * _mb,
    );
    expect(meter, findsOneWidget);
    expect(
      find.descendant(of: find.byType(NavigationRail), matching: meter),
      findsNothing,
      reason: 'it is under the rail, not one of its scrolling items',
    );
    expect(find.text('24%'), findsOneWidget);
    expect(find.text('120\u00a0MB of 500\u00a0MB used'), findsOneWidget);
    expect(find.text('Storage'), findsOneWidget);
    // At the foot: below every destination of the rail.
    final rail = tester.getRect(find.byType(NavigationRail));
    expect(tester.getTopLeft(meter).dy, greaterThanOrEqualTo(rail.bottom));
    expect(
      tester.getSemantics(meter).label,
      'Storage: 24% used, 120\u00a0MB of 500\u00a0MB. Opens Files.',
    );
  });

  testWidgets('tapping the meter opens Files, where space is freed', (
    tester,
  ) async {
    await pumpApp(
      tester,
      size: const Size(1440, 900),
      quota: 500 * _mb,
      used: 10 * _mb,
    );
    await tester.tap(meter);
    await tester.pumpAndSettle();
    expect(appRouter().state.uri.path, '/files');
  });

  testWidgets('compact rail: a ring and the percentage; the rest is in the '
      'tooltip', (tester) async {
    await pumpApp(
      tester,
      size: const Size(1000, 800),
      quota: 500 * _mb,
      used: 250 * _mb,
    );
    expect(meter, findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('250\u00a0MB of 500\u00a0MB used'), findsNothing);
    final tooltip = tester.widget<Tooltip>(
      find.ancestor(of: meter, matching: find.byType(Tooltip)).first,
    );
    expect(tooltip.message, '250\u00a0MB of 500\u00a0MB used · 50%');
    expect(tester.getSize(meter).width, kAwRailMinWidth);
    expect(tester.getSize(meter).height, greaterThanOrEqualTo(44));
  });

  testWidgets('a server without a ceiling draws no meter anywhere', (
    tester,
  ) async {
    final api = await pumpApp(tester, size: const Size(1440, 900));
    expect(api.myStorageRequests, greaterThan(0));
    expect(meter, findsNothing);
    expect(find.text('Storage'), findsNothing);
  });

  testWidgets('phone: no rail, so the meter is the row under the account on '
      'Settings', (tester) async {
    await pumpApp(
      tester,
      size: const Size(390, 844),
      quota: 500 * _mb,
      used: 475 * _mb,
    );
    expect(meter, findsNothing, reason: 'the bottom bar has no room for it');
    appRouter().push('/settings');
    await tester.pumpAndSettle();
    expect(meter, findsOneWidget);
    expect(find.text('95%'), findsOneWidget);
    expect(find.text('475\u00a0MB of 500\u00a0MB used'), findsOneWidget);
    // Right under who you are, above the groups.
    final account = find.byKey(const Key('settings-group-account'));
    final general = find.byKey(const Key('settings-group-general'));
    expect(
      tester.getTopLeft(meter).dy,
      greaterThan(tester.getTopLeft(account).dy),
    );
    expect(
      tester.getTopLeft(meter).dy,
      lessThan(tester.getTopLeft(general).dy),
    );
    // 95 % is the error tone.
    final bar = tester.widget<LinearProgressIndicator>(
      find.descendant(
        of: meter,
        matching: find.byType(LinearProgressIndicator),
      ),
    );
    expect(bar.color, buildAwTheme(Brightness.light).colorScheme.error);
  });

  testWidgets('a full storage says so instead of the numbers', (tester) async {
    await pumpApp(
      tester,
      size: const Size(1440, 900),
      quota: 500 * _mb,
      used: 500 * _mb,
    );
    expect(find.text('100%'), findsOneWidget);
    expect(
      find.text('Storage is full. Delete files to add new ones.'),
      findsOneWidget,
    );
  });

  testWidgets('the tone: calm, then caution at 75 %, then error at 90 %', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAwTheme(Brightness.light),
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final scheme = Theme.of(context).colorScheme;
    expect(AwStorageMeter.toneFor(context, 0.5), scheme.primary);
    expect(AwStorageMeter.toneFor(context, 0.75), context.awTokens.warning);
    expect(AwStorageMeter.toneFor(context, 0.9), scheme.error);
  });
}
