import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/foundation.dart';

import '../kv/local_kv.dart';
import 'usage_stats.dart';

/// Firebase, as an **optional** dependency (ADR-0025).
///
/// AllisWell's source is public and its credentials are not: the platform config
/// files (`google-services.json`, `GoogleService-Info.plist`) are gitignored, so
/// on a fresh clone — and on every self-hoster's machine — they simply are not
/// there. Everything in this file is therefore written to *degrade*, never to
/// throw: `Firebase.initializeApp()` fails, [isConfigured] stays false, and the
/// rest of the app never learns Firebase exists.
///
/// Note what this does NOT do: initialise from a generated `firebase_options.dart`.
/// That file embeds the project's identifiers in Dart, which would put them back
/// in the repository — the exact thing being avoided. On Android, iOS and macOS
/// the native SDK reads its own config file; on web the values come from
/// `--dart-define`, so a build that does not pass them simply has no Firebase.
class AwFirebase {
  AwFirebase._();

  static bool _configured = false;
  static bool _attempted = false;

  /// True once Firebase initialised successfully. False on a build with no
  /// config file, which is a supported state and not an error.
  static bool get isConfigured => _configured;

  /// The usage statistics, or null where there is no Analytics (OPH-508).
  /// Read through `usageStatsProvider`; this file is the only one that may
  /// touch the plugin (`npm run check:analytics-events`).
  static UsageStats? get usage => _usage;
  static UsageStats? _usage;

  /// Initialise Firebase and wire crash + performance reporting.
  ///
  /// Returns whether Firebase came up. Safe to call more than once; safe to call
  /// on a platform with no config. Never throws.
  ///
  /// [collectionEnabled] is the BUILD's choice and covers all three collectors
  /// (docs/FIREBASE.md §3). The person's own switch is Analytics only and lives
  /// in [UsageStats].
  static Future<bool> bootstrap({
    FirebaseOptions? options,
    bool collectionEnabled = true,
  }) async {
    if (_attempted) return _configured;
    _attempted = true;

    try {
      // On web the SDK cannot discover anything by itself, so absent options
      // mean absent Firebase — an explicit skip, not a caught failure.
      if (kIsWeb && options == null) return false;
      await Firebase.initializeApp(options: options);
      _configured = true;
    } on Object catch (error) {
      // A missing config file lands here (`FirebaseException`/`PlatformException`,
      // and on some platforms a plain `Exception`), which is the ordinary state
      // for a fork. Anything else lands here too — a broken Firebase must not be
      // able to stop the app from starting.
      debugPrint(
        'AllisWell: Firebase not configured — continuing without it ($error)',
      );
      return false;
    }

    await _wireCrashlytics(collectionEnabled: collectionEnabled);
    await _wireAnalytics(collectionEnabled: collectionEnabled);
    await _wirePerformance(collectionEnabled: collectionEnabled);
    return true;
  }

  static Future<void> _wireCrashlytics({
    required bool collectionEnabled,
  }) async {
    try {
      final crashlytics = FirebaseCrashlytics.instance;
      // Crashlytics is unsupported on web and Linux/Windows; the plugin throws
      // rather than no-ops on those, so the whole block is guarded.
      await crashlytics.setCrashlyticsCollectionEnabled(collectionEnabled);

      // Framework errors: keep the console output in debug (losing the red
      // screen makes UI work miserable) and report in release.
      final previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        previousOnError?.call(details);
        if (!kDebugMode) crashlytics.recordFlutterFatalError(details);
      };

      // Everything the framework does not catch — async gaps, isolate errors.
      PlatformDispatcher.instance.onError = (error, stack) {
        crashlytics.recordError(error, stack, fatal: true);
        return true;
      };
    } on Object catch (error) {
      debugPrint('AllisWell: Crashlytics unavailable ($error)');
    }
  }

  static Future<void> _wireAnalytics({required bool collectionEnabled}) async {
    try {
      if (!collectionEnabled) {
        if (kIsWeb) return;
        await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(false);
        return;
      }
      _usage = await wireUsage(
        isWeb: kIsWeb,
        analytics: () => _FirebaseUsageAnalytics(FirebaseAnalytics.instance),
      );
    } on Object catch (error) {
      debugPrint('AllisWell: Analytics unavailable ($error)');
    }
  }

  /// The browser never gets Analytics, not even with Firebase options built in
  /// (ADR-0075 §6): there [analytics] is not so much as created.
  @visibleForTesting
  static Future<UsageStats?> wireUsage({
    required bool isWeb,
    required UsageAnalytics Function() analytics,
    LocalKv? kv,
  }) async => isWeb ? null : UsageStats.start(analytics(), kv: kv);

  static Future<void> _wirePerformance({
    required bool collectionEnabled,
  }) async {
    try {
      await FirebasePerformance.instance.setPerformanceCollectionEnabled(
        collectionEnabled,
      );
    } on Object catch (error) {
      debugPrint('AllisWell: Performance monitoring unavailable ($error)');
    }
  }

  /// Test seam: forget that bootstrap ran.
  @visibleForTesting
  static void resetForTest() {
    _configured = false;
    _attempted = false;
    _usage = null;
  }
}

/// The plugin behind [UsageStats]: collection on or off, and an event from the
/// fixed list. No screen reporting (a route holds ids), no user id or property.
class _FirebaseUsageAnalytics implements UsageAnalytics {
  _FirebaseUsageAnalytics(this._analytics);

  final FirebaseAnalytics _analytics;

  @override
  Future<void> setEnabled(bool enabled) =>
      _analytics.setAnalyticsCollectionEnabled(enabled);

  @override
  Future<void> logEvent(String name, Map<String, Object>? parameters) =>
      _analytics.logEvent(name: name, parameters: parameters);
}
