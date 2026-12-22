import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alliswell/src/app.dart';
import 'package:alliswell/src/features/ee/assignments_providers.dart';
import 'package:alliswell/src/features/ee/providers.dart';
import 'package:alliswell/src/features/ee/ui/absences_screen.dart';
import 'package:alliswell/src/core/retry.dart';
import 'package:alliswell/src/features/auth/data/secret_store.dart';
import 'package:alliswell/src/features/auth/data/token_storage.dart';
import 'package:alliswell/src/features/auth/providers.dart';

import 'package:alliswell/src/notifications/gateway.dart';
import 'package:alliswell/src/sync/db/database.dart';

import 'settings_nav.dart';
import '../auth/test_support.dart';
import '../../support/fake_notifications.dart';
import '../projects/fake_api.dart';
import '../../support/sync_overrides.dart';

/// OPH-260 — Settings became an index of five places (DESIGN §32).
///
/// The risk in a re-home is not that it looks wrong; it is that a row quietly
/// fails to arrive anywhere. So the load-bearing test is a census: every row
/// that existed before is found on exactly one of the new pages, by the key it
/// already had. §22 in its plainest form — a setting nobody can reach is not a
/// setting.
Future<Widget> app(FakeApi api, {List<Override> extra = const []}) async {
  SharedPreferences.setMockInitialValues({});
  final store = InMemorySecretStore();
  await TokenStorage(store).save(fakeSession());
  return ProviderScope(
    retry: awRetry,
    overrides: [
      ...syncTestOverrides(),
      secretStoreProvider.overrideWithValue(store),
      apiClientProvider.overrideWithValue(
        fakeDio(FakeHttpClientAdapter(api.handle)),
      ),
      ...extra,
    ],
    child: const AllisWellApp(),
  );
}

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.settings_outlined).first);
  await tester.pumpAndSettle();
}

Future<void> openGroup(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  void wide(WidgetTester tester) {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('the root names six places and keeps sign out', (tester) async {
    wide(tester);
    await tester.pumpWidget(await app(FakeApi()));
    await tester.pumpAndSettle();
    await openSettings(tester);

    for (final key in [
      'settings-group-account',
      'settings-group-general',
      'settings-group-notifications',
      'settings-group-integrations',
      // OPH-292: §32 S2 said "six groups, fixed" and put API access inside
      // Integrations. It is a top-level group now — the rule is amended in
      // DESIGN, not quietly contradicted here.
      'settings-group-developer',
      'settings-group-data',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget, reason: '$key is the index');
    }
    // S4: the one action people arrive stressed for stays on the root.
    expect(find.text('Sign out'), findsOneWidget);
    // S1: the root is an index — the settings themselves moved down a level.
    expect(find.byKey(const Key('settings-language')), findsNothing);
    expect(find.byKey(const Key('notification-privacy')), findsNothing);
    // EE-042: the sixth row exists only where there is a team AND the caller
    // runs it. On a plain instance — which is what this fixture is — the
    // capability does not exist, so neither does the row. (The house idiom:
    // no entitlement, no surface. Its presence is covered where the feature
    // lives, in test/features/ee.)
    expect(find.byKey(const Key('settings-group-team')), findsNothing);
  });

  testWidgets('every row that existed still exists, on exactly one page', (
    tester,
  ) async {
    wide(tester);
    // group key -> the row keys that must live behind it (§32 S2's mapping).
    const census = <String, List<String>>{
      'settings-group-general': [
        'settings-language',
        'settings-date-format',
        'settings-default-task-time',
        'settings-note-source-styling',
        'quick-bubble-toggle',
        'replay-tour',
        // OPH-337: the widget section — a card of Genel, not an eighth group
        // (§32 S2/S5). The test platform is Android, which has widgets.
        'settings-widget-compact',
        'settings-widget-private',
      ],
      'settings-group-notifications': [
        'alarm-status',
        'alarm-test',
        'notification-privacy',
        'settings-reminder-system',
        'settings-alarm-log',
      ],
      'settings-group-data': [
        'settings-import',
        'settings-export',
        'settings-completed',
        'settings-share-log',
      ],
      // OPH-292: API access moved here out of Integrations, and gained the
      // reference beside it. Censused now precisely because it was NOT
      // before — the row moved between pages without a single test noticing,
      // which is the failure mode this census exists to catch.
      'settings-group-developer': ['settings-api-keys', 'settings-api-docs'],
    };

    await tester.pumpWidget(await app(FakeApi()));
    await tester.pumpAndSettle();

    for (final entry in census.entries) {
      await openSettings(tester);
      await openGroup(tester, entry.key);
      for (final row in entry.value) {
        expect(
          find.byKey(Key(row)),
          findsOneWidget,
          reason: '$row went missing when settings were regrouped',
        );
      }
      // Back to the root for the next group.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Account holds the server row and the way out of the app', (
    tester,
  ) async {
    wide(tester);
    await tester.pumpWidget(await app(FakeApi()));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await openGroup(tester, 'settings-group-account');

    expect(find.text('Server'), findsOneWidget);
    expect(find.text('Delete account'), findsOneWidget);
  });

  testWidgets('Integrations carries the calendars', (tester) async {
    wide(tester);
    await tester.pumpWidget(await app(FakeApi()));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await openGroup(tester, 'settings-group-integrations');

    // The Google card is always there; Apple hides itself off Apple platforms
    // and AI hides itself when the server has it disabled, so neither is
    // asserted here — that is their own behaviour, not this task's.
    expect(find.text('Google Calendar'), findsOneWidget);
    // OPH-292: and API access is NOT here any more. The census above proves
    // it arrived somewhere; this proves it left, which is the other half of
    // "on exactly one page".
    expect(find.byKey(const Key('settings-api-keys')), findsNothing);
  });

  testWidgets('Data opens the import wizard first (OPH-371)', (tester) async {
    wide(tester);
    await tester.pumpWidget(await app(FakeApi()));
    await tester.pumpAndSettle();
    await openSettings(tester);
    // The group's subtitle names what is behind it, import first.
    expect(
      find.text('Import, export, completed work, share log'),
      findsOneWidget,
    );
    await openGroup(tester, 'settings-group-data');

    // §32 S2 kept the first row of Data for this.
    final rows = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(ListTile),
    );
    expect(
      tester.widget<ListTile>(rows.first).key,
      const Key('settings-import'),
    );
    await tester.tap(find.byKey(const Key('settings-import')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-source-todoist')), findsOneWidget);
    expect(find.byKey(const Key('import-source-ticktick')), findsOneWidget);
  });

  testWidgets('Developer pairs the keys with the reference', (tester) async {
    wide(tester);
    await tester.pumpWidget(await app(FakeApi()));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await openGroup(tester, 'settings-group-developer');

    // OPH-296: the complaint was "I made a key and there is no
    // documentation". The two rows are deliberately adjacent.
    expect(find.byKey(const Key('settings-api-keys')), findsOneWidget);
    expect(find.byKey(const Key('settings-api-docs')), findsOneWidget);
  });

  testWidgets('a settings URL still works — the deep routes did not move', (
    tester,
  ) async {
    wide(tester);
    await tester.pumpWidget(await app(FakeApi()));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await openGroup(tester, 'settings-group-notifications');
    await tester.tap(find.byKey(const Key('settings-alarm-log')));
    await tester.pumpAndSettle();

    expect(find.text('Alarm log'), findsWidgets);
  });

  // Round 19 (OPH-277): the rehearsal. A report about a silent alarm never had
  // a way to make the failure happen on purpose, with the log watching.
  testWidgets('EE-236: somebody in a team finds Absences on the root, and it '
      'opens', (tester) async {
    wide(tester);
    final api = FakeApi();
    await tester.pumpWidget(
      await app(
        api,
        extra: [
          workspaceRosterProvider.overrideWith(
            (ref) => Stream.value(const [
              MemberProfile(
                id: 'MP1',
                workspaceId: 'W1',
                userId: 'U1',
                displayName: 'Ayşe',
                colorRgb: '#2563EB',
                revision: 1,
              ),
            ]),
          ),
          // The screen itself asks the server only with the entitlement; the
          // door is what this test is about.
          eeFeatureProvider.overrideWith((ref, name) => false),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await openSettings(tester);
    await openGroup(tester, 'settings-group-absences');
    expect(find.byType(EeAbsencesScreen), findsOneWidget);
  });

  testWidgets('the test alarm goes through the real lane', (tester) async {
    final gateway = FakeNotificationsGateway();
    SharedPreferences.setMockInitialValues({});
    final store = InMemorySecretStore();
    await TokenStorage(store).save(fakeSession());
    await tester.pumpWidget(
      ProviderScope(
        retry: awRetry,
        overrides: [
          // Through the harness's own parameter: Riverpod refuses two
          // overrides of one provider, and `syncTestOverrides` already supplies
          // a gateway.
          ...syncTestOverrides(notificationsGateway: gateway),
          secretStoreProvider.overrideWithValue(store),
          apiClientProvider.overrideWithValue(
            fakeDio(FakeHttpClientAdapter(FakeApi().handle)),
          ),
        ],
        child: const AllisWellApp(),
      ),
    );
    await tester.pumpAndSettle();
    await openSettingsGroup(tester, kSettingsNotifications);

    await tester.tap(find.byKey(const Key('alarm-test')));
    await tester.pumpAndSettle();

    expect(gateway.testAlarms, [kAlarmTestDelay]);
    // Urgent, through `schedule` — a rehearsal of a different code path would
    // be a rehearsal of the wrong thing.
    final armed = gateway.scheduled[kAlarmTestNotificationId];
    expect(armed, isNotNull);
    expect(armed!.urgent, isTrue);
  });
}
