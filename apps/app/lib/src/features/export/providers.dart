import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/persisted_prefs.dart';
import '../../i18n/i18n.dart';
import '../../sync/providers.dart';
import '../../sync/sync_engine.dart';
import '../workspaces/workspaces.dart';
import 'data/account_export.dart';
import 'data/export_files.dart';

/// The finished file, and what it does not hold.
class AccountExport {
  const AccountExport({
    required this.bytes,
    required this.filename,
    this.stale = false,
    this.missing = const [],
  });

  final Uint8List bytes;
  final String filename;

  /// The server did not answer for at least one workspace, so its folder is
  /// what this device last received.
  final bool stale;

  /// Workspaces whose first pull never reached this device, or broke off part
  /// way, by name.
  final List<String> missing;
}

/// No workspace has fully reached this device yet: there is nothing to export.
class ExportNotReady implements Exception {
  const ExportNotReady();
}

/// How long the export waits for news about a workspace this device already
/// holds. A pull with pages still to come is not cut short — a first one would
/// leave half an account in the file.
const kExportRefreshWait = Duration(seconds: 10);

typedef ExportZipper =
    Future<Uint8List> Function(
      List<ExportEntry> entries, {
      required DateTime modified,
    });

/// Seam: `flutter test`'s fake clock never sees an isolate answer.
final exportZipperProvider = Provider<ExportZipper>((_) => zipExport);

/// Builds the account export (OPH-506, ADR-0076).
final accountExporterProvider = Provider<Future<AccountExport> Function()>(
  (ref) =>
      () => _export(ref),
);

enum _Freshness { fresh, stale, missing }

Future<AccountExport> _export(Ref ref) async {
  // Everything `/me` lists, not only what the lists show: a member's own
  // workspace is hidden from them, and it is still the person's.
  final workspaces = await ref.read(workspacesProvider.future);
  final freshness = await Future.wait([
    for (final w in workspaces) _catchUp(ref, w.id),
  ]);

  final db = ref.read(databaseProvider);
  final now = DateTime.now();
  final names = ExportNames()..take('README.txt');
  final entries = <ExportEntry>[];
  final folders = <String>[];
  final missing = <String>[];
  for (final (i, workspace) in workspaces.indexed) {
    if (freshness[i] == _Freshness.missing) {
      missing.add(workspace.name);
      continue;
    }
    final folder = names.take(workspace.name, fallback: 'workspace');
    folders.add(folder);
    entries.addAll(
      await workspaceExportEntries(
        db,
        workspaceId: workspace.id,
        folder: folder,
      ),
    );
  }
  if (folders.isEmpty) throw const ExportNotReady();

  final stale = freshness.contains(_Freshness.stale);
  final notice = exportNotice(stale: stale, missing: missing);
  final readme = 'export.readme'.tr(
    args: {
      'date': awFormatDateTime(now, format: ref.read(dateFormatProvider)),
      'folders': [for (final f in folders) '- $f'].join('\n'),
    },
  );
  final day = now.toIso8601String().substring(0, 10);
  return AccountExport(
    bytes: await ref.read(exportZipperProvider)([
      ExportEntry(
        'README.txt',
        utf8.encode(notice == null ? readme : '$readme\n$notice\n'),
      ),
      ...entries,
    ], modified: now),
    filename: 'AllisWell-$day.zip',
    stale: stale,
    missing: missing,
  );
}

/// The sentence the sheet and the README share; null when nothing is missing.
String? exportNotice({required bool stale, required List<String> missing}) {
  final lines = [
    if (stale) 'export.stale'.tr(),
    if (missing.isNotEmpty)
      'export.missing'.tr(args: {'names': missing.join(', ')}),
  ];
  return lines.isEmpty ? null : lines.join('\n');
}

/// One sync round for [workspaceId], and what the replica is worth after it.
///
/// Waiting for the round — not for `lastPulledAt`, which the first PAGE of a
/// first pull already stamps — is what keeps half an account out of the file;
/// when that round breaks off, [isFirstPullUnfinished] still knows, after a
/// restart too.
Future<_Freshness> _catchUp(Ref ref, String workspaceId) async {
  final db = ref.read(databaseProvider);
  Future<bool> held() async {
    final state = await (db.select(
      db.syncStates,
    )..where((s) => s.workspaceId.equals(workspaceId))).getSingleOrNull();
    return state?.lastPulledAt != null && !await isFirstPullUnfinished(state!);
  }

  final hadData = await held();
  final running = ref.read(runningSyncEnginesProvider);
  var engine = running
      .where((e) => e.workspaceId == workspaceId && !e.isStopped)
      .firstOrNull;
  // Only the workspaces the lists cover have an engine. The rest get one for
  // the length of this round, listed so that a sign-out stops it too.
  SyncEngine? own;
  if (engine == null) {
    engine = own = SyncEngine(
      db: db,
      api: ref.read(syncApiProvider),
      workspaceId: workspaceId,
    );
    running.add(own);
  }
  try {
    final round = engine.converge();
    var converged = false;
    if (hadData) {
      var waiting = true;
      while (waiting) {
        waiting = false;
        converged = await round.timeout(
          kExportRefreshWait,
          onTimeout: () {
            waiting = engine!.isBehind;
            return false;
          },
        );
      }
    } else {
      converged = await round;
    }
    if (!await held()) return _Freshness.missing;
    return converged ? _Freshness.fresh : _Freshness.stale;
  } finally {
    if (own != null) {
      running.remove(own);
      own.dispose();
    }
  }
}
