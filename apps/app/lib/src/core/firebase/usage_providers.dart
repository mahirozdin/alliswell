import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_bootstrap.dart';
import 'usage_stats.dart';

/// This build's usage statistics, or null where there is no Analytics: the web
/// app, a self-hosted build, a fork, a desktop without Firebase.
final usageStatsProvider = Provider<UsageStats?>((_) => AwFirebase.usage);

/// What a store tells after an item was made by hand (`first_item_created`),
/// or null when nobody is counting: no Analytics here, or no account.
void Function(String kind)? firstItemReporter(
  UsageStats? usage,
  String? userId,
) => usage == null || userId == null
    ? null
    : (kind) => unawaited(usage.firstItemCreated(userId: userId, kind: kind));

/// Settings ▸ About ▸ "Usage statistics" (OPH-508); null hides the switch.
class UsageStatsSwitch extends Notifier<bool?> {
  @override
  bool? build() => ref.watch(usageStatsProvider)?.enabled;

  Future<void> set(bool value) async {
    final usage = ref.read(usageStatsProvider);
    if (usage == null) return;
    state = value;
    await usage.setEnabled(value);
  }
}

final usageStatsSwitchProvider = NotifierProvider<UsageStatsSwitch, bool?>(
  UsageStatsSwitch.new,
);
