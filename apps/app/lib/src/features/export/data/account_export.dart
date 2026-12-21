/// What goes into the account export, read from the replica (OPH-506,
/// ADR-0076).
///
/// Every field is named here on purpose: a column the replica gains later is
/// not exported until somebody adds it, so nothing the device keeps for itself
/// (sync state, unsent writes, the assistant's chat) can slip into the file.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show compute, kIsWeb;

import '../../../sync/db/database.dart';
import '../../notes/data/note_markdown_file.dart';
import 'export_files.dart';

/// One file of the zip.
class ExportEntry {
  const ExportEntry(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

/// Gives the event loop a turn once the current one has lasted long enough to
/// cost a frame. The web has no isolate to move the work to, so the work itself
/// has to let go.
class _Breather {
  static const _slice = Duration(milliseconds: 8);
  final _since = Stopwatch()..start();

  Future<void> breathe() async {
    if (_since.elapsed < _slice) return;
    await Future<void>.delayed(Duration.zero);
    _since.reset();
  }
}

/// Rows per query: a page is turned into objects in one go.
const _taskPage = 200;
const _notePage = 50;

const _taskColumns = [
  'id',
  'title',
  'description',
  'status',
  'priority',
  'project',
  'tags',
  'startAt',
  'dueAt',
  'remindAt',
  'scheduledStartAt',
  'scheduledEndAt',
  'estimatedMinutes',
  'isUrgent',
  'timezone',
  'checklist',
  'completedAt',
  'createdAt',
  'updatedAt',
];

/// The files of one workspace, all under [folder].
Future<List<ExportEntry>> workspaceExportEntries(
  AwDatabase db, {
  required String workspaceId,
  required String folder,
}) async {
  final breather = _Breather();

  final projects =
      await (db.select(db.projects)
            ..where((p) => p.workspaceId.equals(workspaceId))
            ..orderBy([(p) => OrderingTerm.asc(p.id)]))
          .get();
  final tags =
      await (db.select(db.tags)
            ..where((t) => t.workspaceId.equals(workspaceId))
            ..orderBy([(t) => OrderingTerm.asc(t.id)]))
          .get();
  final series = {
    for (final s in await (db.select(
      db.taskSeries,
    )..where((s) => s.workspaceId.equals(workspaceId))).get())
      s.id: {
        'rule': _json(s.ruleJson),
        'anchorAt': _iso(s.anchorAt),
        'timezone': s.timezone,
      },
  };
  final projectNames = {for (final p in projects) p.id: p.name};
  final tagNames = {for (final t in tags) t.id: t.name};

  final json = _JsonList('tasks');
  final csv = BytesBuilder(copy: false)
    // Without the mark Excel reads UTF-8 as the machine's old code page.
    ..add(utf8.encode('\uFEFF${csvRow(_taskColumns)}'));
  var after = '';
  while (true) {
    final page =
        await (db.select(db.tasks)
              ..where(
                (t) =>
                    t.workspaceId.equals(workspaceId) &
                    t.id.isBiggerThanValue(after),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(_taskPage))
            .get();
    if (page.isEmpty) break;
    after = page.last.id;
    final ids = [for (final task in page) task.id];
    final tagIds = <String, List<String>>{};
    for (final row in await (db.select(
      db.taskTagRows,
    )..where((r) => r.taskId.isIn(ids))).get()) {
      (tagIds[row.taskId] ??= []).add(row.tagId);
    }
    final checklists = <String, List<ChecklistItemRecord>>{};
    for (final item
        in await (db.select(db.checklistItems)
              ..where((c) => c.taskId.isIn(ids))
              ..orderBy([
                (c) => OrderingTerm.asc(c.sortOrder),
                (c) => OrderingTerm.asc(c.createdAt),
              ]))
            .get()) {
      (checklists[item.taskId] ??= []).add(item);
    }
    for (final t in page) {
      // A deleted project, tag or repeat leaves its id on the task; the file
      // names only what it also holds.
      final taskTags = [
        for (final id in tagIds[t.id] ?? const <String>[])
          if (tagNames.containsKey(id)) id,
      ]..sort();
      final checklist = checklists[t.id] ?? const <ChecklistItemRecord>[];
      json.add({
        'id': t.id,
        'title': t.title,
        'description': t.description,
        'status': t.status,
        'priority': t.priority,
        'colorRgb': t.colorRgb,
        'projectId': projectNames.containsKey(t.projectId) ? t.projectId : null,
        'parentTaskId': t.parentTaskId,
        'tagIds': taskTags,
        'startAt': _iso(t.startAt),
        'dueAt': _iso(t.dueAt),
        'remindAt': _iso(t.remindAt),
        'snoozedUntil': _iso(t.snoozedUntil),
        'alarmsMutedAt': _iso(t.alarmsMutedAt),
        'scheduledStartAt': _iso(t.scheduledStartAt),
        'scheduledEndAt': _iso(t.scheduledEndAt),
        'estimatedMinutes': t.estimatedMinutes,
        'actualMinutes': t.actualMinutes,
        'timezone': t.timezone,
        'isUrgent': t.isUrgent,
        'requiresAcknowledgement': t.requiresAcknowledgement,
        'seriesId': series.containsKey(t.seriesId) ? t.seriesId : null,
        'occurrenceDate': t.occurrenceDate,
        'repeat': series[t.seriesId],
        'checklist': [
          for (final c in checklist) {'title': c.title, 'isDone': c.isDone},
        ],
        'sortOrder': t.sortOrder,
        'completedAt': _iso(t.completedAt),
        'createdAt': _iso(t.createdAt),
        'updatedAt': _iso(t.updatedAt),
      });
      csv.add(
        utf8.encode(
          csvRow([
            t.id,
            t.title,
            t.description ?? '',
            t.status,
            t.priority,
            projectNames[t.projectId] ?? '',
            [for (final id in taskTags) ?tagNames[id]].join('; '),
            _iso(t.startAt) ?? '',
            _iso(t.dueAt) ?? '',
            _iso(t.remindAt) ?? '',
            _iso(t.scheduledStartAt) ?? '',
            _iso(t.scheduledEndAt) ?? '',
            '${t.estimatedMinutes ?? ''}',
            '${t.isUrgent}',
            t.timezone,
            [
              for (final c in checklist) '[${c.isDone ? 'x' : ' '}] ${c.title}',
            ].join('\n'),
            _iso(t.completedAt) ?? '',
            _iso(t.createdAt) ?? '',
            _iso(t.updatedAt) ?? '',
          ]),
        ),
      );
      await breather.breathe();
    }
  }

  final projectList = _JsonList('projects');
  for (final p in projects) {
    projectList.add({
      'id': p.id,
      'name': p.name,
      'description': p.description,
      'status': p.status,
      'colorRgb': p.colorRgb,
      'icon': p.icon,
      'startAt': _iso(p.startAt),
      'dueAt': _iso(p.dueAt),
      'isFavorite': p.isFavorite,
      'sortOrder': p.sortOrder,
      'createdAt': _iso(p.createdAt),
      'updatedAt': _iso(p.updatedAt),
    });
    await breather.breathe();
  }
  final tagList = _JsonList('tags');
  for (final t in tags) {
    tagList.add({
      'id': t.id,
      'name': t.name,
      'colorRgb': t.colorRgb,
      'icon': t.icon,
    });
    await breather.breathe();
  }

  return [
    ExportEntry('$folder/tasks.json', json.bytes()),
    ExportEntry('$folder/tasks.csv', csv.takeBytes()),
    ExportEntry('$folder/projects.json', projectList.bytes()),
    ExportEntry('$folder/tags.json', tagList.bytes()),
    ...await _notes(db, workspaceId, '$folder/notes', breather),
  ];
}

Future<List<ExportEntry>> _notes(
  AwDatabase db,
  String workspaceId,
  String folder,
  _Breather breather,
) async {
  final out = <ExportEntry>[];
  final names = ExportNames();
  var after = '';
  while (true) {
    final page =
        await (db.select(db.notes)
              ..where(
                (n) =>
                    n.workspaceId.equals(workspaceId) &
                    n.id.isBiggerThanValue(after),
              )
              ..orderBy([(n) => OrderingTerm.asc(n.id)])
              ..limit(_notePage))
            .get();
    if (page.isEmpty) return out;
    after = page.last.id;
    for (final n in page) {
      out.add(
        ExportEntry(
          '$folder/${names.take(n.title, extension: '.md', fallback: 'note')}',
          noteMarkdownBytes(n.title, n.contentMarkdown ?? ''),
        ),
      );
      await breather.breathe();
    }
  }
}

String? _iso(DateTime? at) => at?.toUtc().toIso8601String();

Object? _json(String raw) {
  try {
    return jsonDecode(raw);
  } on FormatException {
    return raw;
  }
}

/// `{"<key>": [ … ]}` built one element at a time, so a long list is never
/// encoded in a single turn. The object around the list is the shape the
/// public API's import and export use.
class _JsonList {
  _JsonList(String key) {
    _out.add(utf8.encode('{"$key": ['));
  }

  final _out = BytesBuilder(copy: false);
  var _empty = true;

  void add(Map<String, Object?> element) {
    _out.add(utf8.encode('${_empty ? '' : ','}\n${jsonEncode(element)}'));
    _empty = false;
  }

  Uint8List bytes() {
    _out.add(utf8.encode(_empty ? ']}\n' : '\n]}\n'));
    return _out.takeBytes();
  }
}

/// Above this a file is stored, not deflated, when there is no isolate:
/// `archive` deflates a file in one go, and on the web that is one long frame.
const _maxInlineDeflate = 128 * 1024;

/// Packs [entries]. Off the UI's thread where there is another one; on the web
/// file by file, giving way in between.
Future<Uint8List> zipExport(
  List<ExportEntry> entries, {
  required DateTime modified,
  bool isolate = !kIsWeb,
}) async {
  if (isolate) return compute(_zipAll, (entries, modified));
  final breather = _Breather();
  final zip = _Zip(modified);
  for (final entry in entries) {
    zip.add(entry, deflate: entry.bytes.length <= _maxInlineDeflate);
    await breather.breathe();
  }
  return zip.finish();
}

Uint8List _zipAll((List<ExportEntry>, DateTime) job) {
  final zip = _Zip(job.$2);
  for (final entry in job.$1) {
    zip.add(entry, deflate: true);
  }
  return zip.finish();
}

class _Zip {
  _Zip(DateTime modified) {
    _encoder.startEncode(_out, modified: modified);
  }

  final _out = OutputMemoryStream();
  final _encoder = ZipEncoder();

  void add(ExportEntry entry, {required bool deflate}) => _encoder.add(
    ArchiveFile.bytes(entry.name, entry.bytes)
      ..compression = deflate ? CompressionType.deflate : CompressionType.none,
  );

  Uint8List finish() {
    _encoder.endEncode();
    return _out.getBytes();
  }
}
