import 'package:flutter/foundation.dart';

import '../kv/local_kv.dart';

/// Everything the official builds tell Analytics (OPH-508, ADR-0075 §6): four
/// events, each with at most one value from a fixed list. Never a title, a
/// text or an id.
///
/// This is one of the two sides `npm run check:analytics-events` compares; the
/// other is `scripts/analytics/allowed-events.txt`, which a person agreed to.
/// docs/PRIVACY.md describes the list, so a new line here is a new sentence
/// there.
enum UsageEvent {
  /// Which of the empty Home's three choices was tapped.
  firstRunChoice('first_run_choice', 'kind', {'task', 'alarm', 'note'}),

  /// What the account's first item made by hand on this device was.
  firstItemCreated('first_item_created', 'kind', {'task', 'alarm', 'note'}),

  /// Whether notifications are allowed, after the app asked.
  notifPermission('notif_permission', 'result', {'granted', 'denied'}),

  /// Today's plan is done; once a day.
  todayDone('today_done', null, {});

  const UsageEvent(this.eventName, this.parameter, this.allowed);

  final String eventName;
  final String? parameter;
  final Set<String> allowed;
}

/// The two things this app may ask of Analytics.
abstract interface class UsageAnalytics {
  /// Collection as a whole, the SDK's own events included. The native SDK
  /// remembers it across launches.
  Future<void> setEnabled(bool enabled);

  Future<void> logEvent(String name, Map<String, Object>? parameters);
}

/// Where the person's choice is kept; absent until they touch the switch.
const String kUsageStatsKey = 'alliswell_usage_stats';

const String _firstItemKey = 'alliswell_usage_first_item';
const String _permissionKey = 'alliswell_usage_notif_permission';
const String _todayDoneKey = 'alliswell_usage_today_done';

/// The usage statistics of a build that has Analytics. There is no instance in
/// any other build (`usageStatsProvider` is null), so nothing here asks where
/// it runs. Nothing it does can fail a caller.
class UsageStats {
  UsageStats._(this._analytics, this._kv, this._enabled);

  final UsageAnalytics _analytics;
  final LocalKv _kv;
  bool _enabled;

  /// Accounts already past their first item, and the day already reported:
  /// decided before anything is awaited, so two calls in one frame are one.
  final Set<String> _firstItemOf = {};
  String? _doneDay;

  /// Reads the person's choice BEFORE anything is sent. A choice never made is
  /// left to the SDK, whose own memory of an "off" then stands even if this
  /// store could not be read.
  static Future<UsageStats> start(
    UsageAnalytics analytics, {
    LocalKv? kv,
  }) async {
    final store = kv ?? localKv;
    final stored = await store.get(kUsageStatsKey);
    final usage = UsageStats._(analytics, store, stored != 'false');
    if (stored != null) await usage._tellSdk();
    return usage;
  }

  bool get enabled => _enabled;

  /// Off holds from this call on, not from when the SDK or the store answers.
  Future<void> setEnabled(bool value) async {
    _enabled = value;
    // Started before the store is awaited: two quick taps reach the SDK in
    // their own order.
    final told = _tellSdk();
    await _kv.set(kUsageStatsKey, '$value');
    await told;
  }

  Future<void> _tellSdk() async {
    try {
      await _analytics.setEnabled(_enabled);
    } on Object catch (error) {
      debugPrint('AllisWell: could not switch Analytics ($error)');
    }
  }

  Future<void> firstRunChoice(String kind) =>
      _send(UsageEvent.firstRunChoice, kind);

  /// Once per account on this device. Remembered while the switch is off too:
  /// a later item is not the first one because the first was not counted.
  Future<void> firstItemCreated({
    required String userId,
    required String kind,
  }) async {
    if (!_firstItemOf.add(userId)) return;
    final key = '$_firstItemKey:$userId';
    if (await _kv.get(key) != null) return;
    await _kv.set(key, 'true');
    await _send(UsageEvent.firstItemCreated, kind);
  }

  /// Sent when the answer differs from the last one sent: the app asks the OS
  /// again on every run that has an alarm, and mostly hears the same thing.
  Future<void> notifPermission({required bool granted}) async {
    if (!_enabled) return;
    final result = granted ? 'granted' : 'denied';
    if (await _kv.get(_permissionKey) == result) return;
    await _kv.set(_permissionKey, result);
    await _send(UsageEvent.notifPermission, result);
  }

  /// Once a day, [now]'s local calendar day.
  Future<void> todayDone(DateTime now) async {
    if (!_enabled) return;
    final local = now.toLocal();
    final day = '${local.year}-${local.month}-${local.day}';
    if (_doneDay == day) return;
    _doneDay = day;
    if (await _kv.get(_todayDoneKey) == day) return;
    await _kv.set(_todayDoneKey, day);
    await _send(UsageEvent.todayDone);
  }

  Future<void> _send(UsageEvent event, [String? value]) async {
    // Asked here, after every await above: an event on its way when the person
    // switched off is not sent either.
    if (!_enabled) return;
    final parameter = event.parameter;
    if (parameter == null ? value != null : !event.allowed.contains(value)) {
      return;
    }
    try {
      await _analytics.logEvent(
        event.eventName,
        parameter == null ? null : {parameter: value!},
      );
    } on Object catch (error) {
      debugPrint('AllisWell: ${event.eventName} not counted ($error)');
    }
  }
}
