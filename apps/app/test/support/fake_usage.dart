import 'package:alliswell/src/core/firebase/usage_stats.dart';
import 'package:alliswell/src/core/kv/local_kv.dart';

/// Analytics as the official builds see it, recorded (OPH-508).
class FakeUsageAnalytics implements UsageAnalytics {
  FakeUsageAnalytics({this.broken = false});

  /// The native SDK fails on every call.
  final bool broken;

  /// Every call, in order: `enabled=false`, or `name` / `name(key=value)`.
  final List<String> calls = [];

  /// The events alone.
  List<String> get events => [
    for (final call in calls)
      if (!call.startsWith('enabled=')) call,
  ];

  void _record(String call) {
    calls.add(call);
    if (broken) throw StateError('no analytics');
  }

  @override
  Future<void> setEnabled(bool enabled) async => _record('enabled=$enabled');

  @override
  Future<void> logEvent(
    String name,
    Map<String, Object>? parameters,
  ) async => _record(
    parameters == null
        ? name
        : '$name(${parameters.entries.map((e) => '${e.key}=${e.value}').join(',')})',
  );
}

/// A [LocalKv] that outlives one "app run" of a test.
class MemoryKv implements LocalKv {
  final Map<String, String> values = {};

  @override
  Future<String?> get(String key) async => values[key];

  @override
  Future<void> set(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);

  @override
  Future<void> removeWhere(bool Function(String key) test) async =>
      values.removeWhere((key, _) => test(key));
}
