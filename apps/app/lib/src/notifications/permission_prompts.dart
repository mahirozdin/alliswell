import 'dart:async';

import '../core/kv/local_kv.dart';
import 'alarm_log.dart';
import 'alarmkit.dart';
import 'gateway.dart';

/// The permission prompts of one app run (OPH-500, ADR-0074): notifications
/// (on Android with "Alarms & reminders") first, then AlarmKit.
///
/// One per app run, shared by every scheduler built in it and by Settings: a
/// scheduler rebuilt under an open prompt waits for that answer instead of
/// asking a second time.
class AlarmPermissionPrompts {
  AlarmPermissionPrompts({
    required this.gateway,
    this.alarmKit,
    this.kv,
    this.log,
    this.onAsk,
    this.onAnswered,
  });

  final NotificationsGateway gateway;
  final AlarmKitHost? alarmKit;

  /// Where "AlarmKit was asked" is kept ([kAlarmKitAskedKey]); the gateway
  /// records its own prompt. Null records nothing.
  final LocalKv? kv;

  /// Read at the moment of a failure: this outlives a session's database.
  final AlarmLog? Function()? log;

  /// Told `true` just before the prompts open and `false` once every one of
  /// them has been answered (OPH-393): the Home strip waits for the answer
  /// instead of naming the problem behind the prompt.
  final void Function(bool asking)? onAsk;

  /// Told once the notification prompt was answered, whatever the answer; the
  /// OS holds it. Never waited for.
  final void Function()? onAnswered;

  Future<void>? _run;
  Future<void>? _notifications;
  int _open = 0;

  /// Whether this app run has asked already.
  bool get asked => _run != null;

  /// Asks unless this run has; either way completes with the answer.
  Future<void> once() => _run ?? ask();

  /// [once], but completes with the notification answer alone: what the
  /// notification lane needs is known then, and AlarmKit's prompt may stay
  /// open for as long as nobody looks at the phone ([pending]).
  Future<void> notificationsOnce() {
    if (_run == null) unawaited(ask());
    return _notifications!;
  }

  /// The run that still has a prompt open, or null.
  Future<void>? get pending => _open > 0 ? _run : null;

  /// Asks now, on the person's own request. Nothing is awaited before the
  /// gateway call: Safari shows its prompt only from inside the tap.
  Future<void> ask() {
    final answered = Completer<void>();
    _notifications = answered.future;
    return _run = _ask(answered);
  }

  Future<void> _ask(Completer<void> answered) async {
    _open += 1;
    try {
      onAsk?.call(true);
      try {
        await gateway.requestPermissions();
        onAnswered?.call();
      } catch (error) {
        await log?.call()?.record(
          event: AlarmLogEvent.degraded,
          lane: AlarmLogLane.notification,
          detail: 'permission request failed: $error',
        );
      }
      answered.complete();
      // iOS 26+ takes the URGENT lane on AlarmKit (breaks through the mute
      // switch, no entitlement). Declined, urgent alarms stay on the
      // time-sensitive notification lane — degraded, never dropped. The
      // scheduler re-READS the grant on every pass (K4).
      try {
        final host = alarmKit;
        if (host != null && await host.isSupported()) {
          await host.requestAuthorization();
          await kv?.set(kAlarmKitAskedKey, 'true');
        }
      } catch (_) {
        // No lane to authorize.
      }
    } finally {
      _open -= 1;
      if (!answered.isCompleted) answered.complete();
      onAsk?.call(false);
    }
  }
}
