import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../i18n/i18n.dart';
import '../../../theme/tokens.dart';
import '../../../core/format.dart';
import '../providers.dart';

/// Where the meter is drawn (OPH-499, ADR-0073 §5).
enum AwStorageMeterPlacement {
  /// The foot of the extended rail on a wide window — the drive's place.
  railExtended,

  /// The foot of the compact rail: a ring and a percentage, the rest in the
  /// tooltip and the screen reader's sentence.
  railCompact,

  /// A row on the Settings index — the phone's place, since a phone has no
  /// rail and its bottom bar has no room.
  settings,
}

/// The person's storage against the instance's ceiling, as a drive shows it:
/// a bar, a percentage, and "120 MB of 500 MB used".
///
/// Drawn only when the server sets a ceiling: on an instance without one there
/// is nothing to measure against, and a bare "120 MB used" in the rail would be
/// a number nobody asked for. Tapping it opens Files, where space is freed.
class AwStorageMeter extends ConsumerWidget {
  const AwStorageMeter({super.key, required this.placement});

  final AwStorageMeterPlacement placement;

  /// The bar's tone: calm until three quarters, caution after, error from 90%.
  static Color toneFor(BuildContext context, double fraction) {
    final scheme = Theme.of(context).colorScheme;
    if (fraction >= 0.9) return scheme.error;
    if (fraction >= 0.75) return context.awTokens.warning;
    return scheme.primary;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storage = ref.watch(myStorageProvider).value;
    final quota = storage?.quotaBytes;
    if (storage == null || quota == null) return const SizedBox.shrink();

    final used = 'storage.used'.tr(
      args: {
        'used': awFormatFileSize(storage.usedBytes),
        'total': awFormatFileSize(quota),
      },
    );
    final percent = 'storage.percent'.tr(
      args: {'percent': '${storage.percent}'},
    );
    final sentence = 'storage.semantics'.tr(
      args: {
        'percent': '${storage.percent}',
        'used': awFormatFileSize(storage.usedBytes),
        'total': awFormatFileSize(quota),
      },
    );
    final tone = toneFor(context, storage.fraction);
    void open() => GoRouter.of(context).go('/files');

    final Widget body = switch (placement) {
      // The rail sits in an unbounded Row: the extended meter takes the
      // extended rail's width (NavigationRail's minExtendedWidth) and no more.
      AwStorageMeterPlacement.railExtended => SizedBox(
        width: 256,
        child: _RailExtended(
          fraction: storage.fraction,
          tone: tone,
          used: used,
          percent: percent,
          full: storage.isFull,
        ),
      ),
      AwStorageMeterPlacement.railCompact => _RailCompact(
        fraction: storage.fraction,
        tone: tone,
        percent: percent,
      ),
      AwStorageMeterPlacement.settings => _SettingsRow(
        fraction: storage.fraction,
        tone: tone,
        used: used,
        percent: percent,
        full: storage.isFull,
      ),
    };

    final tappable = Semantics(
      key: const Key('storage-meter'),
      container: true,
      button: true,
      label: sentence,
      excludeSemantics: true,
      child: InkWell(
        onTap: open,
        borderRadius: const BorderRadius.all(Radius.circular(AwRadius.m)),
        child: body,
      ),
    );
    return placement == AwStorageMeterPlacement.railCompact
        ? Tooltip(message: '$used · $percent', child: tappable)
        : tappable;
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.tone});

  final double fraction;
  final Color tone;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: fraction,
    minHeight: 6,
    color: tone,
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
    borderRadius: const BorderRadius.all(Radius.circular(AwRadius.pill)),
  );
}

class _RailExtended extends StatelessWidget {
  const _RailExtended({
    required this.fraction,
    required this.tone,
    required this.used,
    required this.percent,
    required this.full,
  });

  final double fraction;
  final Color tone;
  final String used;
  final String percent;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AwSpace.x4,
        vertical: AwSpace.x3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_outlined, size: 20, color: tone),
              const SizedBox(width: AwSpace.x2),
              Expanded(
                child: Text(
                  'storage.title'.tr(),
                  style: theme.textTheme.labelLarge,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(percent, style: theme.textTheme.labelMedium),
            ],
          ),
          const SizedBox(height: AwSpace.x2),
          _Bar(fraction: fraction, tone: tone),
          const SizedBox(height: AwSpace.x1 + 2),
          Text(full ? 'storage.full'.tr() : used, style: quiet),
        ],
      ),
    );
  }
}

class _RailCompact extends StatelessWidget {
  const _RailCompact({
    required this.fraction,
    required this.tone,
    required this.percent,
  });

  final double fraction;
  final Color tone;
  final String percent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: kAwRailMinWidth,
      height: 64,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: 28,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: fraction,
                  strokeWidth: 3,
                  color: tone,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
                Icon(Icons.cloud_outlined, size: 14, color: tone),
              ],
            ),
          ),
          const SizedBox(height: AwSpace.x1),
          Text(percent, style: theme.textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.fraction,
    required this.tone,
    required this.used,
    required this.percent,
    required this.full,
  });

  final double fraction;
  final Color tone;
  final String used;
  final String percent;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AwSpace.x4,
        vertical: AwSpace.x3,
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_outlined, color: tone),
          const SizedBox(width: AwSpace.x4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'storage.title'.tr(),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Text(percent, style: theme.textTheme.labelLarge),
                  ],
                ),
                const SizedBox(height: AwSpace.x2),
                _Bar(fraction: fraction, tone: tone),
                const SizedBox(height: AwSpace.x1 + 2),
                Text(full ? 'storage.full'.tr() : used, style: quiet),
              ],
            ),
          ),
          const SizedBox(width: AwSpace.x2),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}
