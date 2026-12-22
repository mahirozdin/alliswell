import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alliswell/src/app.dart';
import 'package:alliswell/src/core/kv/local_kv.dart';
import 'package:alliswell/src/core/retry.dart';
import 'package:alliswell/src/features/auth/data/secret_store.dart';
import 'package:alliswell/src/features/auth/data/token_storage.dart';
import 'package:alliswell/src/features/auth/providers.dart';
import 'package:alliswell/src/features/export/data/account_export.dart';
import 'package:alliswell/src/features/export/providers.dart';
import 'package:alliswell/src/features/notes/ui/note_export.dart';
import 'package:alliswell/src/features/workspaces/workspaces.dart';
import 'package:alliswell/src/i18n/i18n.dart';
import 'package:alliswell/src/sync/db/database.dart';
import 'package:alliswell/src/sync/providers.dart';
import 'package:alliswell/src/sync/sync_api.dart';
import 'package:alliswell/src/sync/sync_engine.dart';
import 'package:alliswell/src/widgets/sheets.dart';

import '../../support/sync_overrides.dart';
import '../auth/test_support.dart';
import '../projects/fake_api.dart';

WorkspaceSummary _workspace(String id, String name, {bool owned = true}) =>
    WorkspaceSummary(
      id: id,
      name: name,
      slug: id,
      colorRgb: '#2563EB',
      role: owned ? 'owner' : 'member',
      owned: owned,
    );

Map<String, dynamic> _task(String id, String workspaceId) => {
  'id': id,
  'workspaceId': workspaceId,
  'title': id,
  'status': 'open',
  'priority': 'none',
  'timezone': 'Europe/Istanbul',
  'isUrgent': false,
  'requiresAcknowledgement': false,
  'sortOrder': 0,
  'revision': 1,
  'tagIds': <String>[],
};

/// One task a page for each workspace; the ones in [offline] never answer.
class _PagedApi implements SyncApi {
  _PagedApi(this.pages);

  final Map<String, List<String>> pages;
  final offline = <String>{};

  /// Awaited before every page after a workspace's first.
  Future<void> laterPages = Future.value();

  /// Workspaces whose connection drops once their first page is through.
  final cutOff = <String>{};

  @override
  Future<SyncPullPage> pull(
    String workspaceId, {
    required int sinceRevision,
    int? limit,
  }) async {
    if (offline.contains(workspaceId)) throw Exception('offline');
    if (sinceRevision > 0) {
      await laterPages;
      if (cutOff.contains(workspaceId)) throw Exception('dropped');
    }
    final tasks = pages[workspaceId] ?? const [];
    if (sinceRevision >= tasks.length) {
      return SyncPullPage(
        fromRevision: sinceRevision,
        toRevision: sinceRevision,
        hasMore: false,
        changes: const [],
      );
    }
    final id = tasks[sinceRevision];
    return SyncPullPage(
      fromRevision: sinceRevision,
      toRevision: sinceRevision + 1,
      hasMore: sinceRevision + 1 < tasks.length,
      changes: [
        SyncChange.fromJson({
          'entityType': 'task',
          'entityId': id,
          'operation': 'update',
          'revision': sinceRevision + 1,
          'data': _task(id, workspaceId),
        }),
      ],
    );
  }

  @override
  Future<SyncPushResponse> push({
    required String clientId,
    required String workspaceId,
    required int baseRevision,
    required List<SyncMutation> mutations,
  }) => throw UnimplementedError();
}

class _Sink implements NoteFileSink {
  final shared = <String>[];
  Uint8List? bytes;
  Object? failure;

  @override
  bool canShare(ExportFormat format) => true;

  @override
  Future<void> share(
    Uint8List bytes,
    String filename,
    ExportFormat format,
  ) async {
    if (failure case final error?) throw error;
    expect(format.mimeType, 'application/zip');
    shared.add(filename);
    this.bytes = bytes;
  }

  @override
  Future<void> print(Uint8List bytes, String name) =>
      throw UnimplementedError();

  @override
  Future<String?> saveToFiles(
    Uint8List bytes,
    String filename,
    ExportFormat format,
  ) async {
    expect(format.extension, 'zip');
    return null;
  }
}

Future<Uint8List> _inProcess(
  List<ExportEntry> entries, {
  required DateTime modified,
}) => zipExport(entries, modified: modified, isolate: false);

void main() {
  group('what the export waits for', () {
    late AwDatabase db;
    late _PagedApi api;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AwI18n.instance.setLocale(const Locale('en'));
      db = AwDatabase(DatabaseConnection(NativeDatabase.memory()));
    });
    tearDown(() => db.close());

    ProviderContainer containerFor(List<WorkspaceSummary> workspaces) {
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          syncApiProvider.overrideWithValue(api),
          workspacesProvider.overrideWith((ref) async => workspaces),
          exportZipperProvider.overrideWithValue(_inProcess),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    List<Object?> titles(Archive zip, String folder) => [
      for (final t
          in (jsonDecode(
                    utf8.decode(zip.findFile('$folder/tasks.json')!.content),
                  )
                  as Map)['tasks']
              as List)
        (t as Map)['title'],
    ];

    test('every page of a first pull, not the first one alone', () async {
      final gate = Completer<void>();
      api = _PagedApi({
        'W1': ['T1', 'T2', 'T3'],
      })..laterPages = gate.future;
      final container = containerFor([_workspace('W1', 'Ev')]);
      // The app's own engine is halfway through: one page landed.
      final engine = SyncEngine(db: db, api: api, workspaceId: 'W1');
      addTearDown(engine.dispose);
      container.read(runningSyncEnginesProvider).add(engine);
      unawaited(engine.syncNow());
      await pumpEventQueue();
      expect(await db.select(db.tasks).get(), hasLength(1));

      var done = false;
      final export = container.read(accountExporterProvider)()
        ..whenComplete(() => done = true).ignore();
      await pumpEventQueue();
      expect(done, isFalse);
      gate.complete();

      final file = await export;
      expect(titles(ZipDecoder().decodeBytes(file.bytes), 'Ev'), [
        'T1',
        'T2',
        'T3',
      ]);
      expect(file.stale, isFalse);
      expect(file.missing, isEmpty);
      expect(container.read(runningSyncEnginesProvider), {engine});
      expect(engine.isStopped, isFalse);
    });

    // The first page of a first pull already makes the workspace look like one
    // the device holds, so the bound on waiting for news must not apply to it.
    testWidgets('a first pull slower than the wait for news is not cut '
        'short', (tester) async {
      final gate = Completer<void>();
      api = _PagedApi({
        'W1': ['T1', 'T2', 'T3'],
      })..laterPages = gate.future;
      final container = containerFor([_workspace('W1', 'Ev')]);
      final engine = SyncEngine(db: db, api: api, workspaceId: 'W1');
      addTearDown(engine.dispose);
      container.read(runningSyncEnginesProvider).add(engine);
      unawaited(engine.syncNow());
      await tester.pump(const Duration(milliseconds: 100));
      expect(await db.select(db.tasks).get(), hasLength(1));

      AccountExport? file;
      unawaited(
        container.read(accountExporterProvider)().then((f) => file = f),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(kExportRefreshWait * 3);
      await tester.pump(const Duration(milliseconds: 100));
      expect(file, isNull, reason: 'two of the three tasks are still out');

      gate.complete();
      for (var i = 0; i < 20 && file == null; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(titles(ZipDecoder().decodeBytes(file!.bytes), 'Ev'), [
        'T1',
        'T2',
        'T3',
      ]);
      expect(file!.stale, isFalse);
    });

    testWidgets('a workspace that is up to date does not wait for a silent '
        'server', (tester) async {
      api = _PagedApi({
        'W1': ['T1'],
      });
      final container = containerFor([_workspace('W1', 'Ev')]);
      final engine = SyncEngine(db: db, api: api, workspaceId: 'W1');
      addTearDown(engine.dispose);
      container.read(runningSyncEnginesProvider).add(engine);
      await engine.syncNow();
      api.laterPages = Completer<void>().future;

      AccountExport? file;
      unawaited(
        container.read(accountExporterProvider)().then((f) => file = f),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(kExportRefreshWait);
      for (var i = 0; i < 20 && file == null; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(titles(ZipDecoder().decodeBytes(file!.bytes), 'Ev'), ['T1']);
      expect(file!.stale, isTrue);
      // The unanswered request keeps its deadline until the engine goes, and
      // Flutter 3.44 counts pending timers before it runs the tear-downs.
      engine.dispose();
    });

    test('every workspace gets a folder of its own, the hidden one of a '
        'member included', () async {
      api = _PagedApi({
        'W1': ['OWN'],
        'W2': ['A'],
        'W3': ['B'],
      });
      final container = containerFor([
        _workspace('W1', "Ada's Space"),
        _workspace('W2', 'Şube', owned: false),
        _workspace('W3', 'şube', owned: false),
      ]);
      final file = await container.read(accountExporterProvider)();
      final zip = ZipDecoder().decodeBytes(file.bytes);
      expect(titles(zip, "Ada's Space"), ['OWN']);
      expect(titles(zip, 'Şube'), ['A']);
      expect(titles(zip, 'şube (2)'), ['B']);
      // The engines it made for them are gone again.
      expect(container.read(runningSyncEnginesProvider), isEmpty);
      expect(
        file.filename,
        matches(RegExp(r'^AllisWell-\d{4}-\d\d-\d\d\.zip$')),
      );

      final readme = utf8.decode(zip.findFile('README.txt')!.content);
      expect(readme, contains('- şube (2)'));
      expect(readme, contains('Attached files and pictures are not included'));
    });

    test('offline, what the device holds comes out and says how old it '
        'is', () async {
      api = _PagedApi({
        'W1': ['T1'],
      });
      final container = containerFor([_workspace('W1', 'Ev')]);
      await container.read(accountExporterProvider)();
      api.offline.add('W1');

      final file = await container.read(accountExporterProvider)();
      final zip = ZipDecoder().decodeBytes(file.bytes);
      expect(titles(zip, 'Ev'), ['T1']);
      expect(file.stale, isTrue);
      expect(
        utf8.decode(zip.findFile('README.txt')!.content),
        contains('The server could not be reached.'),
      );
    });

    test('a workspace that never arrived is named, not left out in '
        'silence', () async {
      api = _PagedApi({
        'W1': ['T1'],
      })..offline.add('W2');
      final container = containerFor([
        _workspace('W1', 'Ev'),
        _workspace('W2', 'Depo'),
      ]);
      final file = await container.read(accountExporterProvider)();
      expect(file.missing, ['Depo']);
      final zip = ZipDecoder().decodeBytes(file.bytes);
      expect(zip.findFile('Depo/tasks.json'), isNull);
      expect(
        utf8.decode(zip.findFile('README.txt')!.content),
        contains('has not reached this device yet: Depo'),
      );
    });

    test('a first pull cut off after its first page is left out and named, '
        'after a restart too', () async {
      api = _PagedApi({
        'W1': ['T1'],
        'W2': ['A', 'B', 'C'],
      })..cutOff.add('W2');
      final workspaces = [_workspace('W1', 'Ev'), _workspace('W2', 'Depo')];

      void leavesDepoOut(AccountExport file) {
        expect(file.missing, ['Depo']);
        final zip = ZipDecoder().decodeBytes(file.bytes);
        expect(titles(zip, 'Ev'), ['T1']);
        expect(zip.findFile('Depo/tasks.json'), isNull);
        expect(
          utf8.decode(zip.findFile('README.txt')!.content),
          contains('has not reached this device yet: Depo'),
        );
      }

      leavesDepoOut(
        await containerFor(workspaces).read(accountExporterProvider)(),
      );
      expect(
        (await db.select(db.tasks).get()).map((t) => t.id),
        contains('A'),
        reason: 'one page of Depo did land',
      );

      // The app is closed and opened again with no connection at all: only
      // what the device wrote down can say that Depo is a third of itself.
      api.offline.addAll(['W1', 'W2']);
      leavesDepoOut(
        await containerFor(workspaces).read(accountExporterProvider)(),
      );

      // The rest arrives, and from then on being offline is only being stale.
      api.offline.clear();
      api.cutOff.clear();
      final whole = await containerFor(
        workspaces,
      ).read(accountExporterProvider)();
      expect(whole.missing, isEmpty);
      expect(whole.stale, isFalse);
      api.offline.addAll(['W1', 'W2']);
      final offline = await containerFor(
        workspaces,
      ).read(accountExporterProvider)();
      expect(offline.missing, isEmpty);
      expect(offline.stale, isTrue);
      expect(titles(ZipDecoder().decodeBytes(offline.bytes), 'Depo'), [
        'A',
        'B',
        'C',
      ]);
    });

    test('half of the only workspace is not an export', () async {
      api = _PagedApi({
        'W1': ['T1', 'T2'],
      })..cutOff.add('W1');
      await expectLater(
        containerFor([_workspace('W1', 'Ev')]).read(accountExporterProvider)(),
        throwsA(isA<ExportNotReady>()),
      );
    });

    // Whoever held everything still holds it when the news about it is cut.
    test('a finished workspace whose later round is cut off is stale, not '
        'missing', () async {
      final tasks = ['T1'];
      api = _PagedApi({'W1': tasks});
      final workspaces = [_workspace('W1', 'Ev')];
      await containerFor(workspaces).read(accountExporterProvider)();
      tasks.addAll(['T2', 'T3', 'T4']);
      final gate = Completer<void>();
      api.laterPages = gate.future;
      final engine = SyncEngine(db: db, api: api, workspaceId: 'W1');
      addTearDown(engine.dispose);
      unawaited(engine.syncNow());
      await pumpEventQueue();
      // T2 lands, then the line goes dead.
      api.laterPages = Completer<void>().future;
      gate.complete();
      await pumpEventQueue();
      engine.dispose();
      expect(await db.select(db.tasks).get(), hasLength(2));

      api.offline.add('W1');
      final file = await containerFor(
        workspaces,
      ).read(accountExporterProvider)();
      expect(file.missing, isEmpty);
      expect(file.stale, isTrue);
    });

    // SharedPreferences are cached per isolate: this one still reads "cut off"
    // after a background turn has pulled the rest.
    test('a first pull that another isolate finished counts as '
        'finished', () async {
      api = _PagedApi({
        'W1': ['T1', 'T2'],
      })..cutOff.add('W1');
      final workspaces = [_workspace('W1', 'Ev')];
      final engine = SyncEngine(db: db, api: api, workspaceId: 'W1');
      addTearDown(engine.dispose);
      await engine.syncNow();
      final key = '${kFirstPullPrefix}W1';
      final left = await localKv.get(key);
      expect(left, isNotNull);
      api.cutOff.clear();
      await engine.syncNow();
      expect(await localKv.get(key), isNull);
      await localKv.set(key, left!);

      api.offline.add('W1');
      final file = await containerFor(
        workspaces,
      ).read(accountExporterProvider)();
      expect(file.missing, isEmpty);
      expect(file.stale, isTrue);
    });

    test('nothing at all on the device is refused', () async {
      api = _PagedApi({})..offline.add('W1');
      final container = containerFor([_workspace('W1', 'Ev')]);
      await expectLater(
        container.read(accountExporterProvider)(),
        throwsA(isA<ExportNotReady>()),
      );
    });
  });

  testWidgets('the ways out stay reachable under a long notice on a phone '
      'held sideways', (tester) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await AwI18n.instance.setLocale(const Locale('en'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [noteFileSinkProvider.overrideWithValue(_Sink())],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAwSheet<void>(
                context,
                builder: (_) => ExportReadySheet(
                  bytes: Uint8List(8),
                  filename: 'AllisWell-2026-12-22.zip',
                  format: NoteExportFormat.md,
                  failedMessage: '',
                  notice: exportNotice(
                    stale: true,
                    missing: [for (var i = 0; i < 12; i++) 'Workspace $i'],
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final save = find.byKey(const Key('note-export-save'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(360));
  });

  group('Settings ▸ Data ▸ Export everything', () {
    Future<void> open(WidgetTester tester, FakeApi api, _Sink sink) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final store = InMemorySecretStore();
      await TokenStorage(store).save(fakeSession());
      await tester.pumpWidget(
        ProviderScope(
          retry: awRetry,
          overrides: [
            ...syncTestOverrides(),
            secretStoreProvider.overrideWithValue(store),
            apiClientProvider.overrideWithValue(
              fakeDio(FakeHttpClientAdapter(api.handle)),
            ),
            noteFileSinkProvider.overrideWithValue(sink),
            exportZipperProvider.overrideWithValue(_inProcess),
          ],
          child: const AllisWellApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.settings_outlined).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-group-data')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-export')));
      await tester.pumpAndSettle();
    }

    testWidgets('says attachments stay out, builds the zip and hands it '
        'over', (tester) async {
      final api = FakeApi()..seedNote(title: 'Yayla planı', plainText: 'gövde');
      final sink = _Sink();
      await open(tester, api, sink);

      expect(
        find.textContaining('Attached files and pictures are not in it'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('export-create')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('export-notice')), findsNothing);
      // A zip is not a page: no Print.
      expect(find.byKey(const Key('note-export-print')), findsNothing);
      await tester.tap(find.byKey(const Key('note-export-share')));
      await tester.pumpAndSettle();
      expect(sink.shared.single, startsWith('AllisWell-'));
      expect(
        ZipDecoder().decodeBytes(sink.bytes!).map((f) => f.name),
        contains("Mahir's Space/notes/Yayla planı.md"),
      );
    });

    testWidgets('a failed hand-over names the export, not a note', (
      tester,
    ) async {
      final sink = _Sink()..failure = Exception('no share target');
      await open(tester, FakeApi(), sink);
      await tester.tap(find.byKey(const Key('export-create')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('note-export-share')));
      await tester.pumpAndSettle();
      expect(
        find.text("Couldn't make the export. Please try again."),
        findsOneWidget,
      );
    });
  });
}
