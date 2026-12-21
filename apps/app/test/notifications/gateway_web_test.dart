import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alliswell/src/core/kv/local_kv.dart';
import 'package:alliswell/src/notifications/gateway.dart';
import 'package:alliswell/src/notifications/web/alert_cache.dart';
import 'package:alliswell/src/notifications/web/gateway_web.dart';
import 'package:alliswell/src/notifications/web/push_host.dart';
import 'package:alliswell/src/notifications/web_alert_mode.dart';

/// OPH-313 — until now `notificationsGatewayProvider` handed web the same
/// `LocalNotificationsGateway` as a phone, and every call died in a
/// `MissingPluginException` the scheduler swallowed into a `degraded` row. The
/// browser cannot schedule anything locally, and saying so is the feature.
class _FakeHost implements WebPushHost {
  _FakeHost({
    this.isSupported = true,
    this.granted = WebPushPermission.prompt,
    this.subscribeFails = false,
    this.ignoresSilence = false,
    this.answer = WebPushPermission.granted,
  });

  /// What an unanswered prompt becomes when it is asked.
  final WebPushPermission answer;

  @override
  bool isSupported;

  /// OPH-316 — Firefox plays its sound whatever a notification asks for.
  @override
  bool ignoresSilence;
  WebPushPermission granted;
  bool subscribeFails;

  WebPushSubscription? _subscription;
  final List<String> shown = [];
  String? subscribedWithKey;
  int unsubscribes = 0;

  @override
  Future<WebPushPermission> permission() async => granted;

  @override
  Future<WebPushPermission> requestPermission() async {
    if (granted == WebPushPermission.prompt) {
      granted = answer;
    }
    return granted;
  }

  @override
  Future<WebPushSubscription?> currentSubscription() async => _subscription;

  @override
  Future<WebPushSubscription?> subscribe(String applicationServerKey) async {
    subscribedWithKey = applicationServerKey;
    if (subscribeFails) return null;
    _subscription = const WebPushSubscription(
      endpoint: 'https://push.example/one',
      p256dh: 'p256dh-value',
      auth: 'auth-value',
    );
    return _subscription;
  }

  final StreamController<String> clicks = StreamController<String>.broadcast();

  @override
  Stream<String> get notificationClicks => clicks.stream;

  @override
  Future<void> unsubscribe() async {
    unsubscribes += 1;
    _subscription = null;
  }

  @override
  Future<void> showNotification(
    String title, {
    String? body,
    bool silent = true,
  }) async {
    shown.add(title);
  }
}

class _FakeCache implements AlertCache {
  final Map<String, AlertText> entries = {};
  AlertText? fallback;

  @override
  Future<void> put(String reminderId, AlertText text) async {
    entries[reminderId] = text;
  }

  @override
  Future<void> putFallback(AlertText text) async {
    fallback = text;
  }

  @override
  Future<void> clear() async => entries.clear();
}

WebNotificationsGateway _gatewayFor(
  _FakeHost host, {
  String? vapidKey = 'server-vapid-key',
  bool? serverHasPush = true,
  void Function()? onChanged,
  AlertCache? cache,
  WebAlertMode mode = WebAlertMode.silent,
}) => WebNotificationsGateway(
  host: host,
  readVapidKey: () async => vapidKey,
  serverHasPush: () async => serverHasPush,
  onSubscriptionChanged: onChanged,
  cache: cache ?? _FakeCache(),
  fallback: const AlertText(title: 'AllisWell', body: 'You have a reminder'),
  alertMode: () => mode,
);

final _planned = PlannedNotification(
  id: 11,
  title: 'Pay the invoice',
  body: 'in 10 minutes',
  fireAt: DateTime.utc(2026, 9, 20, 7, 30),
  urgent: false,
  payload: '{}',
);

/// A plan that belongs to a reminder — the only kind the worker's cache keeps.
final _plannedForReminder = PlannedNotification(
  id: 12,
  title: 'Pay the invoice',
  body: 'in 10 minutes',
  fireAt: DateTime.utc(2026, 9, 20, 7, 30),
  urgent: false,
  payload: '{}',
  reminderId: 'r1',
);

void main() {
  // The gateway remembers whether this browser was asked (OPH-500).
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await localKv.remove(kNotificationsAskedKey);
  });

  group('asking the browser', () {
    // OPH-500: with no alarm nobody asks any more, and a browser that allowed
    // us long ago must not need one to get its lost subscription back.
    test('a lost subscription comes back without a prompt', () async {
      final host = _FakeHost(granted: WebPushPermission.granted);
      var changed = 0;
      final gateway = _gatewayFor(host, onChanged: () => changed += 1);
      unawaited(gateway.restoreSubscription());
      final support = await gateway.alarmSupport();
      expect(support.worstProblem, isNull, reason: 'no "finish setup" strip');
      expect(host.subscribedWithKey, 'server-vapid-key');
      expect(changed, 1);
    });

    test('restoring asks nobody and respects "off"', () async {
      final fresh = _FakeHost();
      await _gatewayFor(fresh).restoreSubscription();
      expect(await fresh.permission(), WebPushPermission.prompt);
      expect(fresh.subscribedWithKey, isNull);

      final off = _FakeHost(granted: WebPushPermission.granted);
      await _gatewayFor(off, mode: WebAlertMode.off).restoreSubscription();
      expect(off.subscribedWithKey, isNull);
    });

    test('a granted prompt subscribes and says who to tell', () async {
      final host = _FakeHost();
      var told = 0;
      final gateway = _gatewayFor(host, onChanged: () => told += 1);

      expect(await gateway.requestPermissions(), isTrue);
      expect(host.subscribedWithKey, 'server-vapid-key');
      expect(told, 1);
      expect(await gateway.subscription(), isNotNull);
    });

    test('a refusal is a false, not an exception', () async {
      final host = _FakeHost(granted: WebPushPermission.denied);
      expect(await _gatewayFor(host).requestPermissions(), isFalse);
      expect(host.subscribedWithKey, isNull);
    });

    test('a browser that cannot do this is not asked', () async {
      final host = _FakeHost(isSupported: false);
      expect(await _gatewayFor(host).requestPermissions(), isFalse);
      expect(host.subscribedWithKey, isNull);
    });

    test('a server with no push configured is not asked either', () async {
      // `/push/public-key` 404s on an instance with no VAPID keys (OPH-310).
      // Subscribing without one is not possible, and pretending otherwise
      // would leave a browser that thinks it is covered.
      final host = _FakeHost();
      final gateway = _gatewayFor(host, vapidKey: null);
      expect(await gateway.requestPermissions(), isFalse);
      expect(host.subscribedWithKey, isNull);
    });
  });

  group('what it admits about itself', () {
    // #19 — each of these three used to read as `notificationsOff`, whose
    // fix is a page on an iPhone: the web sheet opened `app-settings:` in a
    // new tab, and no browser knows that address.
    test(
      'a refusal reads as BLOCKED — the browser will not ask again',
      () async {
        final host = _FakeHost(granted: WebPushPermission.denied);
        final support = await _gatewayFor(host).alarmSupport();
        expect(support.notificationsEnabled, isFalse);
        expect(support.webPermission, WebPermissionState.denied);
        expect(support.worstProblem, AlarmProblem.webPermissionBlocked);
      },
    );

    // OPH-500: nothing to remind of yet, so nobody asked and nothing is wrong.
    test('a browser that was never asked is not a problem', () async {
      final support = await _gatewayFor(_FakeHost()).alarmSupport();
      expect(support.worstProblem, isNull);
      expect(support.notAskedYet, isTrue);
    });

    test('an unanswered prompt is the one refusal asking can fix', () async {
      // Safari and Firefox outside a tap: asked, and nothing was shown.
      final gateway = _gatewayFor(_FakeHost(answer: WebPushPermission.prompt));
      expect(await gateway.requestPermissions(), isFalse);
      final support = await gateway.alarmSupport();
      expect(support.notAskedYet, isFalse);
      expect(support.notificationsEnabled, isFalse);
      expect(support.webPermission, WebPermissionState.prompt);
      expect(support.worstProblem, AlarmProblem.webPermissionPrompt);
    });

    test('a browser with no web push says so rather than "off"', () async {
      final host = _FakeHost(isSupported: false);
      final support = await _gatewayFor(host).alarmSupport();
      expect(support.webPushReady, isFalse);
      expect(support.webPermission, WebPermissionState.unsupported);
      expect(support.worstProblem, AlarmProblem.webUnsupported);
    });

    test('permission without a subscription is its OWN problem', () async {
      // The dishonest outcome this guards against: permission is granted, the
      // banner is therefore quiet, and nothing can reach the browser anyway.
      // NOTIFICATIONS §3 forbids exactly that. A key lookup that could not
      // get an answer (offline, a 500) is not the server's fault either, so
      // it stays the person's "finish setup" (OPH-393).
      final host = _FakeHost(granted: WebPushPermission.granted);
      final support = await _gatewayFor(
        host,
        vapidKey: null,
        serverHasPush: null,
      ).alarmSupport();

      expect(support.notificationsEnabled, isTrue);
      expect(support.webPushServerConfigured, isNull);
      expect(support.worstProblem, AlarmProblem.webPushOff);
    });

    // ── OPH-393 (E-14): the server's gap is not the person's fault ────────
    test(
      'a 404 from /push/public-key names the server, not the person',
      () async {
        final host = _FakeHost(granted: WebPushPermission.granted);
        final support = await _gatewayFor(
          host,
          vapidKey: null,
          serverHasPush: false,
        ).alarmSupport();

        expect(support.webPushServerConfigured, isFalse);
        expect(support.worstProblem, AlarmProblem.webPushUnconfigured);
      },
    );

    test('without server keys, asking for permission fixes nothing', () async {
      // An unanswered prompt on a keyless server: "allow notifications" would
      // send the person to grant something that still delivers nothing.
      final support = await _gatewayFor(
        _FakeHost(),
        vapidKey: null,
        serverHasPush: false,
      ).alarmSupport();

      expect(support.worstProblem, AlarmProblem.webPushUnconfigured);
    });

    test('a subscribed browser never asks the server again', () async {
      var asked = 0;
      final gateway = WebNotificationsGateway(
        host: _FakeHost(),
        readVapidKey: () async => 'server-vapid-key',
        serverHasPush: () async {
          asked += 1;
          return true;
        },
        cache: _FakeCache(),
        fallback: const AlertText(title: 'AllisWell', body: 'x'),
      );
      await gateway.requestPermissions();
      final support = await gateway.alarmSupport();
      expect(support.worstProblem, isNull);
      expect(asked, 0, reason: 'a live subscription proves the keys exist');
    });

    test('a subscription the browser refused reads the same way', () async {
      final host = _FakeHost(
        granted: WebPushPermission.granted,
        subscribeFails: true,
      );
      final gateway = _gatewayFor(host);
      await gateway.requestPermissions();

      final support = await gateway.alarmSupport();
      expect(support.worstProblem, AlarmProblem.webPushOff);
    });

    test('subscribed and permitted has nothing to warn about', () async {
      final gateway = _gatewayFor(_FakeHost());
      await gateway.requestPermissions();

      final support = await gateway.alarmSupport();
      expect(support.worstProblem, isNull);
      expect(support.webPermission, isNull);
      expect(support.criticalAlertsEnabled, isFalse);
      // Web cannot answer any of the Darwin questions, and guessing would put
      // a wrong sentence in the Settings row.
      expect(support.soundEnabled, isNull);
      expect(support.timeSensitiveEnabled, isNull);
    });
  });

  group('the scheduler can drive it without falling over', () {
    test('accepts a plan and remembers the id, without an OS call', () async {
      // A `degraded` alarm-log row is written when a gateway call THROWS
      // (scheduler.dart:248-274). The web gateway schedules nothing locally —
      // the server is the clock here (ADR-0038) — so the thing that matters is
      // that the set arithmetic still converges and nothing throws.
      final gateway = _gatewayFor(_FakeHost());

      expect(await gateway.pendingIds(), isEmpty);
      await gateway.schedule(_planned);
      expect(await gateway.pendingIds(), {11});

      await gateway.cancel(11);
      expect(await gateway.pendingIds(), isEmpty);
    });

    test('every method answers instead of throwing', () async {
      // The unsupported browser is the harshest case: no Notification, no
      // service worker, nothing. It must still be drivable.
      final gateway = _gatewayFor(_FakeHost(isSupported: false));

      await expectLater(gateway.initialize(), completes);
      await expectLater(gateway.schedule(_planned), completes);
      await expectLater(gateway.cancel(11), completes);
      await expectLater(gateway.pendingIds(), completes);
      await expectLater(gateway.alarmSupport(), completes);
    });
  });

  test('a rehearsal actually shows something (OPH-277 on the web)', () async {
    final host = _FakeHost();
    final gateway = _gatewayFor(host);
    await gateway.requestPermissions();

    await gateway.scheduleTestAlarm(
      title: 'Rehearsal',
      body: 'this is what it looks like',
      after: Duration.zero,
    );
    await Future<void>.delayed(Duration.zero);

    expect(host.shown, ['Rehearsal']);
  });

  group('the text the service worker will read (OPH-314)', () {
    PlannedNotification slot(int id, String reminderId, DateTime at) =>
        PlannedNotification(
          id: id,
          title: 'Pay the invoice',
          body: 'in 10 minutes',
          fireAt: at,
          urgent: false,
          payload: '{}',
          reminderId: reminderId,
        );

    test('scheduling writes the sentence, keyed by reminder', () async {
      // The payload carries ids and never a title (ADR-0038), so the worker
      // has to find the words somewhere. The app puts them here, already
      // translated and already privacy-resolved.
      final cache = _FakeCache();
      await _gatewayFor(
        _FakeHost(),
        cache: cache,
      ).schedule(slot(1, 'r1', DateTime.utc(2026, 9, 20, 7, 30)));

      expect(cache.entries['r1']?.title, 'Pay the invoice');
      expect(cache.entries['r1']?.body, 'in 10 minutes');
    });

    test('the earliest slot of a chain is the one that wins', () async {
      // A push names the reminder, not the slot. An urgent alarm plans five of
      // them; the text that belongs to the reminder is its first alert, and
      // the order the scheduler happens to call in must not decide it.
      final cache = _FakeCache();
      final gateway = _gatewayFor(_FakeHost(), cache: cache);

      await gateway.schedule(slot(2, 'r1', DateTime.utc(2026, 9, 20, 7, 35)));
      await gateway.schedule(slot(1, 'r1', DateTime.utc(2026, 9, 20, 7, 30)));
      await gateway.schedule(slot(3, 'r1', DateTime.utc(2026, 9, 20, 7, 40)));

      expect(cache.entries['r1']?.fireAt, DateTime.utc(2026, 9, 20, 7, 30));
    });

    test('a plan with no reminder behind it writes nothing', () async {
      final cache = _FakeCache();
      await _gatewayFor(_FakeHost(), cache: cache).schedule(_planned);
      expect(cache.entries, isEmpty);
    });

    test('the fallback is there before anything needs it', () async {
      final cache = _FakeCache();
      await _gatewayFor(_FakeHost(), cache: cache).initialize();
      expect(cache.fallback?.body, 'You have a reminder');
    });
  });

  test('a click the WORKER forwarded reaches routing (OPH-314)', () async {
    // The path that actually happens: the service worker postMessages the tab,
    // the host turns it into a payload, and the gateway's event stream is what
    // `handleNotificationEvent` is already listening to.
    final host = _FakeHost();
    final gateway = _gatewayFor(host);
    final seen = <String?>[];
    gateway.events.listen((event) => seen.add(event.payload));

    host.clicks.add('{"taskId":"t9","reminderId":"r9"}');
    await Future<void>.delayed(Duration.zero);

    expect(seen, ['{"taskId":"t9","reminderId":"r9"}']);
  });

  group('OPH-316 — how loud this browser is', () {
    test(
      'writes the words silent by default, and loud only when asked',
      () async {
        final cache = _FakeCache();
        await _gatewayFor(
          _FakeHost(),
          cache: cache,
        ).schedule(_plannedForReminder);
        expect(cache.entries.values.single.silent, isTrue);

        final loudCache = _FakeCache();
        await _gatewayFor(
          _FakeHost(),
          cache: loudCache,
          mode: WebAlertMode.loud,
        ).schedule(_plannedForReminder);
        expect(loudCache.entries.values.single.silent, isFalse);
      },
    );

    test(
      'writes nothing for the worker to find when delivery is off',
      () async {
        final cache = _FakeCache();
        await _gatewayFor(
          _FakeHost(),
          cache: cache,
          mode: WebAlertMode.off,
        ).schedule(_plannedForReminder);
        expect(cache.entries, isEmpty);
      },
    );

    test(
      'off drops the subscription — the only honest way to deliver nothing',
      () async {
        final host = _FakeHost(granted: WebPushPermission.granted);
        final gateway = _gatewayFor(host);
        await gateway.requestPermissions();
        expect(await host.currentSubscription(), isNotNull);

        await gateway.applyAlertMode(WebAlertMode.off);

        expect(host.unsubscribes, 1);
        expect(await host.currentSubscription(), isNull);
      },
    );

    test(
      'coming back on re-subscribes, and staying on does not churn',
      () async {
        final host = _FakeHost(granted: WebPushPermission.granted);
        final gateway = _gatewayFor(host);
        await gateway.requestPermissions();
        await gateway.applyAlertMode(WebAlertMode.off);

        await gateway.applyAlertMode(WebAlertMode.silent);
        expect(await host.currentSubscription(), isNotNull);

        // A second helping of the same value must not ask the browser for a new
        // endpoint — the registry would then carry a different address for the
        // same tab on every toggle.
        final endpoint = (await host.currentSubscription())!.endpoint;
        await gateway.applyAlertMode(WebAlertMode.loud);
        expect((await host.currentSubscription())!.endpoint, endpoint);
        expect(host.unsubscribes, 1);
      },
    );

    test(
      'turning off a browser that never subscribed asks it nothing',
      () async {
        final host = _FakeHost();
        await _gatewayFor(host).applyAlertMode(WebAlertMode.off);
        expect(host.unsubscribes, 0);
      },
    );

    test('reports the browser that ignores the flag, without guessing', () {
      expect(_gatewayFor(_FakeHost()).ignoresSilence, isFalse);
      expect(
        _gatewayFor(_FakeHost(ignoresSilence: true)).ignoresSilence,
        isTrue,
      );
    });
  });
}
