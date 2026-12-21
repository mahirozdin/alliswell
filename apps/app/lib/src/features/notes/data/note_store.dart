import 'package:drift/drift.dart';

import '../../../core/fold.dart';
import '../../../core/markdown_text.dart';
import '../../../core/list_sort.dart';
import '../../../core/ulid.dart';
import '../../../sync/db/database.dart';
import '../../../sync/outbox.dart';
import '../../quick_access/data/quick_access_store.dart';
import '../../quick_access/data/quick_link.dart';
import '../../../sync/streams.dart';
import 'note.dart';

const _snippetLength = 160;
const _maxPlainText = 60000;

enum NotesFilter { all, pinned, archived, readmes }

class NotesQuery {
  const NotesQuery({
    this.filter = NotesFilter.all,
    this.search = '',
    this.sort = const AwSortState('updated'),
  });

  final NotesFilter filter;
  final String search;

  /// OPH-258: the viewing order travels with the query, because the store is
  /// the only place that can apply it — the fold a title sort needs is not
  /// something SQLite can do (ADR-0013).
  final AwSortState sort;

  NotesQuery copyWith({
    NotesFilter? filter,
    String? search,
    AwSortState? sort,
  }) => NotesQuery(
    filter: filter ?? this.filter,
    search: search ?? this.search,
    sort: sort ?? this.sort,
  );
}

/// What the notes list can be ordered by (§34 L3).
const kNoteSortChoices = [
  AwSortChoice(id: 'updated', labelKey: 'sort.updated'),
  AwSortChoice(id: 'created', labelKey: 'sort.created'),
  AwSortChoice(id: 'title', labelKey: 'sort.title', descendingByDefault: false),
];

/// The instant a row sorts by, with the fallback chain resolved in ONE place:
/// edited falls back to created, and a row with neither sorts oldest (its ULID
/// still breaks the tie, so the order stays stable).
DateTime _noteInstant(NoteRow r, String field) {
  final at = field == 'created' ? r.createdAt : (r.updatedAt ?? r.createdAt);
  return at ?? DateTime.fromMillisecondsSinceEpoch(0);
}

/// Orders notes for [sort]. Ties break on the id — ULIDs carry creation order,
/// so two notes saved in the same millisecond never swap places between frames.
Comparator<NoteRow> noteSortComparator(AwSortState sort) {
  int ascending(NoteRow a, NoteRow b) => switch (sort.id) {
    // Turkish-aware: 'İzmir' and 'ırmak' land where a reader expects, which
    // no collation this app can rely on gets right (ADR-0013).
    'title' => foldSearchText(a.title).compareTo(foldSearchText(b.title)),
    final field => _noteInstant(a, field).compareTo(_noteInstant(b, field)),
  };
  final ordered = sort.comparator<NoteRow>(ascending);
  return (a, b) {
    // Starred notes are a GROUP above the list, not a value inside the sort
    // (owner's call, 2026-08-16 — §34 L5 said the opposite and was wrong about
    // what a star means here). Pinning is how someone says "keep this where I
    // can see it"; an order that can bury it makes the star a decoration.
    // Inside each group the chosen order applies exactly as before.
    if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
    final result = ordered(a, b);
    return result != 0 ? result : b.id.compareTo(a.id);
  };
}

/// Searchable plain text from delta ops.
///
/// ADR-0033 left this ONE caller: the drift v19 migration, which converts the
/// replica's Delta-canonical rows. Nothing in the running app produces a delta
/// any more, so when the last pre-2026-08-18 client is gone this goes with it.
String plainTextFromDelta(List<Map<String, dynamic>>? ops) {
  if (ops == null) return '';
  final text = ops
      .map((op) => op['insert'])
      .whereType<String>()
      .join()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return text.length > _maxPlainText ? text.substring(0, _maxPlainText) : text;
}

/// Local-first note access (OPH-054). Search is a case-insensitive substring
/// scan over title+plainText — the offline stand-in for server FULLTEXT.
class NoteStore {
  NoteStore(this._db, this._poke, {this.onCreated});

  final AwDatabase _db;
  final void Function() _poke;

  /// Told after a note was made on this device by hand — never for one that
  /// was synced or imported.
  final void Function()? onCreated;

  /// The note ids that are a project's README (OPH-109). README notes live in
  /// their project's Overview, so the ordinary notes lists hide them; only the
  /// 'READMEs' filter surfaces them.
  Stream<Set<String>> _readmeNoteIds(String workspaceId) =>
      (_db.select(
        _db.projects,
      )..where((p) => p.workspaceId.equals(workspaceId))).watch().map(
        (rows) => {
          for (final p in rows)
            if (p.readmeNoteId != null) p.readmeNoteId!,
        },
      );

  Stream<List<NoteRow>> watchList(String workspaceId, NotesQuery query) =>
      combineLatest2(
        (_db.select(_db.notes)
              ..where((n) => n.workspaceId.equals(workspaceId))
              ..orderBy([(n) => OrderingTerm.desc(n.id)]))
            .watch(),
        _readmeNoteIds(workspaceId),
        (rows, readmeIds) {
          // OPH-167 (ADR-0013): search folds — case- AND Turkish-accent-
          // insensitive, every word must match somewhere (AND, order-free).
          final words = query.search.trim().isEmpty
              ? const <String>[]
              : foldSearchText(
                  query.search,
                ).split(' ').where((w) => w.isNotEmpty).toList();
          final hits = [
            for (final r in rows)
              if (_matches(r, query, words, readmeIds.contains(r.id)))
                (_tier(r, words), _row(r)),
          ];
          // Ranked tiers first when searching (S3: title hits above body
          // hits), and the user's chosen order WITHIN a tier — a sort the
          // search silently ignored would be the §22 problem in miniature.
          final order = noteSortComparator(query.sort);
          hits.sort((a, b) {
            final tier = a.$1.compareTo(b.$1);
            return tier != 0 ? tier : order(a.$2, b.$2);
          });
          return [for (final hit in hits) hit.$2];
        },
      );

  /// 0 = every word in the title, 2 = body carried the match.
  int _tier(NoteRecord r, List<String> words) {
    if (words.isEmpty) return 0;
    final title = r.titleFold ?? foldSearchText(r.title);
    return words.every(title.contains) ? 0 : 2;
  }

  bool _matches(
    NoteRecord r,
    NotesQuery query,
    List<String> words,
    bool isReadme,
  ) {
    switch (query.filter) {
      case NotesFilter.readmes:
        if (!isReadme) return false;
      case NotesFilter.archived:
        if (isReadme || !r.isArchived) return false;
      case NotesFilter.pinned:
        if (isReadme || !r.isPinned || r.isArchived) return false;
      case NotesFilter.all:
        // README notes belong to their project's Overview, not the notes list.
        if (isReadme || r.isArchived) return false;
    }
    if (words.isEmpty) return true;
    // Fold columns arrive with v6; rows written before the migration ran (or
    // by an older peer) fold on the fly — correctness beats the fast path.
    final haystack =
        '${r.titleFold ?? foldSearchText(r.title)} '
        '${r.bodyFold ?? foldSearchText(r.plainText ?? '')}';
    return words.every(haystack.contains);
  }

  /// A project's notes: directly attached (projectId) ∪ link-attached,
  /// archived hidden — mirrors `GET /projects/:id/notes`. The project's OWN
  /// README is excluded (OPH-109): it lives in the Overview tab, not here.
  Stream<List<NoteRow>> watchForProject(String workspaceId, String projectId) =>
      combineLatest3(
        (_db.select(_db.notes)
              ..where((n) => n.workspaceId.equals(workspaceId))
              ..orderBy([(n) => OrderingTerm.desc(n.id)]))
            .watch(),
        (_db.select(_db.noteLinkRows)..where(
              (l) =>
                  l.entityType.equals('project') & l.entityId.equals(projectId),
            ))
            .watch(),
        (_db.select(
          _db.projects,
        )..where((p) => p.id.equals(projectId))).watchSingleOrNull(),
        (rows, links, project) {
          final linked = {for (final l in links) l.noteId};
          final readmeId = project?.readmeNoteId;
          // §34 L1 covers a project's notes too. It has no selector of its own
          // (one tab, no app bar to put it in), so it takes the default order
          // rather than a different one.
          return [
            for (final r in rows)
              if (!r.isArchived &&
                  r.id != readmeId &&
                  (r.projectId == projectId || linked.contains(r.id)))
                _row(r),
          ]..sort(noteSortComparator(const AwSortState('updated')));
        },
      );

  Stream<NoteDetail> watchDetail(String noteId) => combineLatest2(
    (_db.select(
      _db.notes,
    )..where((n) => n.id.equals(noteId))).watchSingleOrNull(),
    (_db.select(
      _db.noteLinkRows,
    )..where((l) => l.noteId.equals(noteId))).watch(),
    (record, links) => record == null ? null : _detail(record, links),
  ).where((n) => n != null).map((n) => n!);

  /// Whether the note's row is in the replica — [watchDetail] drops a
  /// missing row, so an open editor never heard that a pull deleted its note
  /// (T-02). False after a tombstone lands; the editor turns read-only.
  Stream<bool> watchExists(String noteId) =>
      (_db.selectOnly(_db.notes)
            ..addColumns([_db.notes.id])
            ..where(_db.notes.id.equals(noteId)))
          .watch()
          .map((rows) => rows.isNotEmpty)
          .distinct();

  /// One read of a note's detail, null when it is gone — [watchDetail] drops
  /// nulls, so its `.first` would hang on a deleted row (OPH-377).
  Future<NoteDetail?> detailOnce(String noteId) async {
    final record = await (_db.select(
      _db.notes,
    )..where((n) => n.id.equals(noteId))).getSingleOrNull();
    if (record == null) return null;
    final links = await (_db.select(
      _db.noteLinkRows,
    )..where((l) => l.noteId.equals(noteId))).get();
    return _detail(record, links);
  }

  /// [imported]: the text came out of a file rather than from the person, so
  /// it is not something they made here ([onCreated] stays quiet).
  Future<String> create(
    String workspaceId,
    Map<String, dynamic> body, {
    bool imported = false,
  }) async {
    final id = newUlid();
    // ADR-0033: one canonical field, so one derivation. `contentDelta` is not
    // read here at all — nothing in the app writes one.
    final markdown = body['contentMarkdown'] as String?;
    final plain = plainTextFromMarkdown(markdown);
    await _db.transaction(() async {
      await _db
          .into(_db.notes)
          .insert(
            NotesCompanion.insert(
              id: id,
              workspaceId: workspaceId,
              title: (body['title'] as String).trim(),
              titleFold: Value(
                foldSearchText((body['title'] as String).trim()),
              ),
              projectId: Value(body['projectId'] as String?),
              contentMarkdown: Value(markdown),
              contentFormat: const Value('markdown'),
              plainText: Value(plain),
              bodyFold: Value(foldSearchText(plain)),
              isPinned: Value((body['isPinned'] as bool?) ?? false),
              createdAt: Value(DateTime.now().toUtc()),
              updatedAt: Value(DateTime.now().toUtc()),
            ),
          );
      await enqueueMutation(
        _db,
        workspaceId: workspaceId,
        entityType: 'note',
        entityId: id,
        operation: 'create',
        patch: body,
      );
    });
    _poke();
    if (!imported) onCreated?.call();
    return id;
  }

  Future<void> update(String noteId, Map<String, dynamic> patch) async {
    final record = await (_db.select(
      _db.notes,
    )..where((n) => n.id.equals(noteId))).getSingleOrNull();
    if (record == null) return;

    var companion = NotesCompanion(updatedAt: Value(DateTime.now().toUtc()));
    if (patch.containsKey('title')) {
      companion = companion.copyWith(
        title: Value((patch['title'] as String).trim()),
        titleFold: Value(foldSearchText((patch['title'] as String).trim())),
      );
    }
    // ADR-0033: the body and the search columns move together, always, from
    // the one canonical field. They used to be updated only in the delta
    // branch, which is why a markdown note's `bodyFold` stayed empty and
    // offline search could not see it.
    if (patch.containsKey('contentMarkdown')) {
      final markdown = patch['contentMarkdown'] as String?;
      final plain = plainTextFromMarkdown(markdown);
      companion = companion.copyWith(
        contentMarkdown: Value(markdown),
        contentFormat: const Value('markdown'),
        plainText: Value(plain),
        bodyFold: Value(foldSearchText(plain)),
      );
    }
    if (patch.containsKey('projectId')) {
      companion = companion.copyWith(
        projectId: Value(patch['projectId'] as String?),
      );
    }
    if (patch.containsKey('isPinned')) {
      companion = companion.copyWith(
        isPinned: Value(patch['isPinned'] as bool),
      );
    }
    if (patch.containsKey('isArchived')) {
      companion = companion.copyWith(
        isArchived: Value(patch['isArchived'] as bool),
      );
    }

    await _db.transaction(() async {
      // The base is read INSIDE the transaction that enqueues it: a push
      // result settled between a read outside and this write would leave the
      // row claiming a base the replica had already moved past.
      final current = await (_db.select(
        _db.notes,
      )..where((n) => n.id.equals(noteId))).getSingleOrNull();
      if (current == null) return;
      await (_db.update(
        _db.notes,
      )..where((n) => n.id.equals(noteId))).write(companion);
      await enqueueMutation(
        _db,
        workspaceId: current.workspaceId,
        entityType: 'note',
        entityId: noteId,
        operation: 'update',
        patch: patch,
        // OPH-268: what this write started from. The replica's revision is the
        // last thing THIS device heard about the note — from a pull, or from
        // its own previous push, which the engine writes back on success. That
        // is what makes two consecutive autosaves an ordinary pair of writes
        // instead of a conflict against ourselves.
        //
        // OPH-488 (ADR-0072): revision 0 means no answer about this note has
        // reached the device yet — its create is still queued or in flight.
        // There is no base to claim, so none is sent (H1 sent 0, and the
        // server answered BASE_MISSING: a false "edited on another device").
        baseRevision: isContentPatch(patch) && current.revision > 0
            ? current.revision
            : null,
      );
    });
    _poke();
  }

  /// Whether a patch touches the body — only those need a base (a pin does
  /// not conflict with anything).
  static bool isContentPatch(Map<String, dynamic> patch) =>
      patch.containsKey('contentMarkdown') || patch.containsKey('title');

  /// "Use the other one" (OPH-490, ADR-0072): the replica takes the server's
  /// note as [server] has it, and the conflict pointer goes.
  ///
  /// A refused write changes nothing on the server and nothing in incremental
  /// pull, so the replica used to keep the refused body for good — and the
  /// next save quietly turned "use theirs" into "use mine". Not when a save
  /// of this note is still queued: that body is newer than anything chosen
  /// here, and overwriting it would lose it. Returns whether it was taken.
  Future<bool> takeServerCopy(NoteDetail server) => _db.transaction(() async {
    if (await hasQueuedNoteContent(_db, server.id)) return false;
    final markdown = server.contentMarkdown ?? '';
    final plain = plainTextFromMarkdown(markdown);
    await (_db.update(_db.notes)..where((n) => n.id.equals(server.id))).write(
      NotesCompanion(
        title: Value(server.title),
        titleFold: Value(foldSearchText(server.title)),
        contentMarkdown: Value(markdown),
        contentFormat: const Value('markdown'),
        plainText: Value(plain),
        bodyFold: Value(foldSearchText(plain)),
        revision: Value(server.revision),
        conflictVersionId: const Value(null),
      ),
    );
    return true;
  });

  /// The user resolved a conflict banner: the pointer goes, the note stays.
  /// Never pushed — `conflictVersionId` is device-local (v18).
  Future<void> clearConflict(String noteId) async {
    await (_db.update(_db.notes)..where((n) => n.id.equals(noteId))).write(
      const NotesCompanion(conflictVersionId: Value(null)),
    );
  }

  Future<void> delete(String noteId) async {
    final record = await (_db.select(
      _db.notes,
    )..where((n) => n.id.equals(noteId))).getSingleOrNull();
    if (record == null) return;
    await _db.transaction(() async {
      await (_db.delete(_db.notes)..where((n) => n.id.equals(noteId))).go();
      await (_db.delete(
        _db.noteLinkRows,
      )..where((l) => l.noteId.equals(noteId))).go();
      await forgetQuickLinksFor(
        _db,
        workspaceId: record.workspaceId,
        kind: QuickKind.note,
        targetIds: [noteId],
      );
      await enqueueMutation(
        _db,
        workspaceId: record.workspaceId,
        entityType: 'note',
        entityId: noteId,
        operation: 'delete',
      );
    });
    _poke();
  }

  NoteRow _row(NoteRecord r) => NoteRow(
    id: r.id,
    workspaceId: r.workspaceId,
    projectId: r.projectId,
    createdFromTaskId: r.createdFromTaskId,
    title: r.title,
    snippet: _snippet(r.plainText),
    isPinned: r.isPinned,
    isArchived: r.isArchived,
    revision: r.revision,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
  );

  NoteDetail _detail(NoteRecord r, List<NoteLinkRow> links) => NoteDetail(
    id: r.id,
    workspaceId: r.workspaceId,
    projectId: r.projectId,
    createdFromTaskId: r.createdFromTaskId,
    title: r.title,
    snippet: _snippet(r.plainText),
    isPinned: r.isPinned,
    isArchived: r.isArchived,
    revision: r.revision,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
    contentMarkdown: r.contentMarkdown,
    links: [
      for (final l in links)
        NoteLink(id: l.id, entityType: l.entityType, entityId: l.entityId),
    ],
    conflictVersionId: r.conflictVersionId,
  );

  String _snippet(String? plainText) {
    final text = plainText ?? '';
    return text.length > _snippetLength
        ? text.substring(0, _snippetLength)
        : text;
  }
}
