import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alliswell/src/features/ee/ui/new_ticket_screen.dart';
import 'package:alliswell/src/features/ee/ui/team_chip.dart';
import 'package:alliswell/src/features/workspaces/ui/workspace_switcher.dart';
import 'package:alliswell/src/features/workspaces/workspaces.dart';
import 'package:alliswell/src/i18n/i18n.dart';
import 'package:alliswell/src/widgets/tab_capsule.dart';

import 'shell_harness.dart';

/// OPH-359 — the phone shell: what floats over the content, and what the
/// content does about it.
///
///   • UI-AUDIT #10: a section's OWN floating button (the request queue's
///     "new request") sat under the glass bar — invisible, and a tap on it
///     opened Files. It must clear the bar and do its job.
///   • UI-AUDIT #58: the bar's outermost labels were clipped by the capsule's
///     corners and six of them did not fit; the empty state sat behind the
///     floating buttons; the title lost its room to the unit switcher, which
///     could only be an icon there.
void main() {
  setUp(() => AwI18n.instance.setActiveCached(const Locale('en')));

  testWidgets('UI-AUDIT #10: the queue\'s "new request" clears the bar and '
      'opens the form', (tester) async {
    sizeTo(tester, const Size(390, 844));
    await tester.pumpWidget(await teamApp(teamApi()));
    await tester.pumpAndSettle();
    appRouter().go('/tickets');
    await tester.pumpAndSettle();

    final fab = find.byKey(const Key('ticket-new'));
    expect(fab, findsOneWidget);
    final bar = tester.getRect(find.byType(AwTabCapsule));
    final button = tester.getRect(fab);
    expect(
      button.bottom,
      lessThanOrEqualTo(bar.top),
      reason: 'the button is drawn under the glass bar',
    );

    await tester.tap(fab);
    await tester.pumpAndSettle();
    expect(find.byType(EeNewTicketScreen), findsOneWidget);
    expect(appRouter().state.uri.path, '/tickets/new');
  });

  // OPH-396 (ADR-0062) replaced "only the selected label" with five
  // labelled slots: the sixth section goes behind "More".
  testWidgets('UI-AUDIT #58: six sections — five labelled slots inside the '
      'capsule\'s curve, the last one "More"', (tester) async {
    sizeTo(tester, const Size(390, 844));
    await tester.pumpWidget(await teamApp(teamApi()));
    await tester.pumpAndSettle();

    final capsule = tester.getRect(find.byType(AwTabCapsule));
    final labels = find.descendant(
      of: find.byType(AwTabCapsule),
      matching: find.byKey(const Key('tab-label')),
    );
    expect(labels, findsNWidgets(5));
    expect(
      find.descendant(
        of: find.byType(AwTabCapsule),
        matching: find.text('More'),
      ),
      findsOneWidget,
    );
    final first = tester.getRect(labels.first);
    final last = tester.getRect(labels.last);
    expect(first.left - capsule.left, greaterThanOrEqualTo(12));
    expect(capsule.right - last.right, greaterThanOrEqualTo(12));
  });

  testWidgets('UI-AUDIT #58: the empty Home says its sentence where no '
      'floating button covers it', (tester) async {
    sizeTo(tester, const Size(390, 844));
    final api = teamApi()..seedAiConnection(provider: 'anthropic');
    await tester.pumpWidget(await teamApp(api));
    await tester.pumpAndSettle();

    // OPH-501: the sentence is the question now, and its answers count too.
    final said = [
      for (final finder in [
        find.text('home.firstRunAsk'.tr()),
        for (final item in ['task', 'alarm', 'note'])
          find.byKey(Key('home-first-$item')),
      ])
        tester.getRect(finder),
    ];
    final fabs = find.byType(FloatingActionButton);
    expect(fabs, findsWidgets);
    for (final element in fabs.evaluate()) {
      final fab = tester.getRect(find.byWidget(element.widget));
      expect(
        said.any((rect) => rect.overlaps(fab)),
        isFalse,
        reason: 'the empty state sits behind a floating button',
      );
    }
  });

  testWidgets('UI-AUDIT #58: on a phone the team and the unit ride under '
      'the title, and the unit is NAMED', (tester) async {
    sizeTo(tester, const Size(390, 844));
    const units = [
      WorkspaceSummary(
        id: '01HWS00000000000000000BAKM',
        name: 'Bakım',
        slug: 'bakim',
        colorRgb: '#2563EB',
        role: 'member',
      ),
      WorkspaceSummary(
        id: '01HWS00000000000000000URTM',
        name: 'Üretim',
        slug: 'uretim',
        colorRgb: '#2563EB',
        role: 'member',
      ),
    ];
    await tester.pumpWidget(
      await teamApp(
        teamApi(),
        more: [workspacesProvider.overrideWith((ref) async => units)],
      ),
    );
    await tester.pumpAndSettle();

    final appBar = tester.widget<AppBar>(find.byType(AppBar).first);
    // The title IS the switcher: two lines, one target.
    expect(appBar.title, isA<AwWorkspaceSwitcher>());
    final title = find.byWidget(appBar.title!);
    expect(
      find.descendant(of: title, matching: find.byType(AwTeamChip)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: title, matching: find.text('Bakım')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: title, matching: find.text('nav.home'.tr())),
      findsOneWidget,
    );
    // Not in the action row any more, where it ate the title's room.
    for (final action in appBar.actions ?? const <Widget>[]) {
      expect(action, isNot(isA<AwWorkspaceSwitcher>()));
    }
    // DESIGN §5: a target a thumb can hit.
    expect(
      tester.getSize(find.byKey(const Key('workspace-switcher'))).height,
      greaterThanOrEqualTo(44),
    );
  });
}
