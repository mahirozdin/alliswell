import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alliswell/src/features/export/data/account_export.dart';
import 'package:alliswell/src/sync/db/database.dart';

/// OPH-506 — the export's content, read from a replica.
void main() {
  late AwDatabase db;

  setUp(() => db = AwDatabase(DatabaseConnection(NativeDatabase.memory())));
  tearDown(() => db.close());

  Future<Map<String, String>> export(String workspaceId) async {
    final entries = await workspaceExportEntries(
      db,
      workspaceId: workspaceId,
      folder: 'Ev',
    );
    return {for (final e in entries) e.name: utf8.decode(e.bytes)};
  }

  Object? json(Map<String, String> files, String name) =>
      jsonDecode(files[name]!);

  Future<void> addNote(String id, String title, {String body = ''}) => db
      .into(db.notes)
      .insert(
        NotesCompanion.insert(
          id: id,
          workspaceId: 'W1',
          title: title,
          contentMarkdown: Value(body),
          contentFormat: const Value('markdown'),
        ),
      );

  test('an empty workspace exports its files, empty', () async {
    final files = await export('W1');
    expect(files.keys, [
      'Ev/tasks.json',
      'Ev/tasks.csv',
      'Ev/projects.json',
      'Ev/tags.json',
    ]);
    expect(json(files, 'Ev/tasks.json'), {'tasks': <Object>[]});
    expect(json(files, 'Ev/projects.json'), {'projects': <Object>[]});
    expect(json(files, 'Ev/tags.json'), {'tags': <Object>[]});
    expect(files['Ev/tasks.csv'], startsWith('id,title,'));
    expect('\r\n'.allMatches(files['Ev/tasks.csv']!), hasLength(1));
  });

  test('the table opens with a byte order mark', () async {
    final entries = await workspaceExportEntries(
      db,
      workspaceId: 'W1',
      folder: 'Ev',
    );
    final csv = entries.firstWhere((e) => e.name.endsWith('.csv')).bytes;
    expect(csv.take(3), [0xEF, 0xBB, 0xBF]);
  });

  test('tasks carry their checklist, tags and repeat rule; the table names '
      'the project and the tags', () async {
    await db
        .into(db.projects)
        .insert(
          ProjectsCompanion.insert(id: 'P1', workspaceId: 'W1', name: 'Bahçe'),
        );
    for (final (id, name) in [('G1', 'ev'), ('G2', '=risk')]) {
      await db
          .into(db.tags)
          .insert(
            TagsCompanion.insert(
              id: id,
              workspaceId: 'W1',
              name: name,
              slug: id,
            ),
          );
    }
    await db
        .into(db.taskSeries)
        .insert(
          TaskSeriesCompanion.insert(
            id: 'S1',
            workspaceId: 'W1',
            ruleJson: '{"freq":"weekly","interval":1}',
            templateJson: '{}',
            anchorAt: DateTime.utc(2026, 12, 1, 6),
          ),
        );
    await db
        .into(db.tasks)
        .insert(
          TasksCompanion.insert(
            id: 'T1',
            workspaceId: 'W1',
            title: '=SUM(A1), "gül"\nsula',
            projectId: const Value('P1'),
            seriesId: const Value('S1'),
            dueAt: Value(DateTime.utc(2026, 12, 22, 15)),
          ),
        );
    for (final tag in ['G2', 'G1']) {
      await db
          .into(db.taskTagRows)
          .insert(TaskTagRowsCompanion.insert(taskId: 'T1', tagId: tag));
    }
    for (final (i, title, done) in [(1, 'ikinci', false), (0, 'ilk', true)]) {
      await db
          .into(db.checklistItems)
          .insert(
            ChecklistItemsCompanion.insert(
              id: 'C$i',
              taskId: 'T1',
              title: title,
              isDone: Value(done),
              sortOrder: Value(i),
            ),
          );
    }

    final files = await export('W1');
    final task =
        ((json(files, 'Ev/tasks.json')! as Map)['tasks'] as List).single as Map;
    // JSON is data, so nothing in it is neutralised.
    expect(task['title'], '=SUM(A1), "gül"\nsula');
    expect(task['dueAt'], '2026-12-22T15:00:00.000Z');
    expect(task['projectId'], 'P1');
    expect(task['tagIds'], ['G1', 'G2']);
    expect(task['checklist'], [
      {'title': 'ilk', 'isDone': true},
      {'title': 'ikinci', 'isDone': false},
    ]);
    expect((task['repeat'] as Map)['rule'], {'freq': 'weekly', 'interval': 1});

    final csv = files['Ev/tasks.csv']!;
    expect(csv, contains('T1,"\'=SUM(A1), ""gül""\nsula",'));
    expect(csv, contains(',Bahçe,'));
    expect(csv, contains(',ev; =risk,'));
    expect(csv, contains('"[x] ilk\n[ ] ikinci"'));
    expect(csv, contains(',2026-12-22T15:00:00.000Z,'));
  });

  // The task keeps the id of a project, a tag or a repeat that was deleted;
  // GET /export/tasks leaves those out too (OPH-506).
  test('no id that points at nothing in the export', () async {
    await db
        .into(db.tasks)
        .insert(
          TasksCompanion.insert(
            id: 'T1',
            workspaceId: 'W1',
            title: 'Kaldı',
            projectId: const Value('P-deleted'),
            seriesId: const Value('S-deleted'),
          ),
        );
    await db
        .into(db.taskTagRows)
        .insert(TaskTagRowsCompanion.insert(taskId: 'T1', tagId: 'G-deleted'));
    final files = await export('W1');
    final task =
        ((json(files, 'Ev/tasks.json')! as Map)['tasks'] as List).single as Map;
    expect(task['projectId'], isNull);
    expect(task['tagIds'], isEmpty);
    expect(task['seriesId'], isNull);
    expect(task['repeat'], isNull);
  });

  test('only what belongs to the workspace, and nothing the device keeps for '
      'itself', () async {
    Future<void> task(String id, String workspace) => db
        .into(db.tasks)
        .insert(
          TasksCompanion.insert(id: id, workspaceId: workspace, title: id),
        );
    await task('MINE', 'W1');
    await task('OTHER', 'W2');
    await db
        .into(db.syncStates)
        .insert(
          SyncStatesCompanion.insert(
            workspaceId: 'W1',
            clientId: 'CLIENT-SECRET',
          ),
        );
    await db
        .into(db.aiMessages)
        .insert(
          AiMessagesCompanion.insert(
            workspaceId: 'W1',
            role: 'user',
            content: 'AI-SECRET',
            createdAt: DateTime.utc(2026),
          ),
        );

    final all = (await export('W1')).values.join();
    expect(all, contains('MINE'));
    expect(all, isNot(contains('OTHER')));
    expect(all, isNot(contains('SECRET')));
  });

  test(
    'every note is a Markdown file of its own, whatever its title',
    () async {
      await addNote('N1', 'Yayla planı', body: 'gövde');
      await addNote('N2', 'yayla Planı', body: 'ikinci');
      await addNote('N3', 'CON');
      await addNote('N4', '');
      await addNote('N5', 'Notes/README');

      final files = await export('W1');
      expect(files.keys.where((k) => k.startsWith('Ev/notes/')), [
        'Ev/notes/Yayla planı.md',
        'Ev/notes/yayla Planı (2).md',
        'Ev/notes/_CON.md',
        'Ev/notes/note.md',
        'Ev/notes/Notes README.md',
      ]);
      expect(files['Ev/notes/Yayla planı.md'], '# Yayla planı\n\ngövde\n');
    },
  );

  group('5,000 tasks', () {
    setUp(
      () => db.batch(
        (b) => b.insertAll(db.tasks, [
          for (var i = 0; i < 5000; i++)
            TasksCompanion.insert(
              id: 'T${'$i'.padLeft(5, '0')}',
              workspaceId: 'W1',
              title: 'Görev $i',
              description: Value('açıklama ' * 20),
            ),
        ]),
      ),
    );

    for (final isolate in [true, false]) {
      test('all come out and the event loop keeps turning '
          '(${isolate ? 'isolate' : 'in process, as on the web'})', () async {
        // Frames are drawn between turns of the event loop: a build that
        // never gives it one is a frozen screen however it is written.
        var turns = 0;
        var building = true;
        void turn() {
          turns++;
          if (building) Timer.run(turn);
        }

        Timer.run(turn);
        final entries = await workspaceExportEntries(
          db,
          workspaceId: 'W1',
          folder: 'Ev',
        );
        final readTurns = turns;
        final bytes = await zipExport(
          entries,
          modified: DateTime(2026, 12, 22),
          isolate: isolate,
        );
        building = false;

        expect(readTurns, greaterThan(5));
        expect(turns, greaterThan(readTurns));

        final zip = ZipDecoder().decodeBytes(bytes);
        final tasks =
            jsonDecode(utf8.decode(zip.findFile('Ev/tasks.json')!.content))
                as Map;
        expect(tasks['tasks'], hasLength(5000));
        expect(((tasks['tasks'] as List).last as Map)['title'], 'Görev 4999');
        expect(
          '\r\n'.allMatches(utf8.decode(zip.findFile('Ev/tasks.csv')!.content)),
          hasLength(5001),
        );
      });
    }
  });

  test('both ways of zipping keep Turkish names and content', () async {
    for (final isolate in [true, false]) {
      final bytes = await zipExport(
        [
          ExportEntry('Ev/notes/Işık.md', utf8.encode('şğı')),
          ExportEntry('Ev/büyük.json', Uint8List(400000)),
        ],
        modified: DateTime(2026, 12, 22, 9, 30),
        isolate: isolate,
      );
      final zip = ZipDecoder().decodeBytes(bytes, verify: true);
      expect(
        [for (final f in zip) f.name],
        ['Ev/notes/Işık.md', 'Ev/büyük.json'],
      );
      expect(utf8.decode(zip.first.content), 'şğı');
      expect(zip.last.content, hasLength(400000));
    }
  });
}
