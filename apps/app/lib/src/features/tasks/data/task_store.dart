import 'package:drift/drift.dart';

import '../../../core/fold.dart';
import '../../../core/ulid.dart';
import '../../../sync/db/database.dart';
import '../../../sync/outbox.dart';
import '../../../sync/streams.dart';
import '../../../sync/sync_applier.dart';
import '../../quick_access/data/quick_access_store.dart';
import '../../quick_access/data/quick_link.dart';
import 'task.dart';
import 'task_scope.dart';
import 'task_when.dart';

/// The snooze target for [preset] pressed at [nowWall] (NOTIFICATIONS.md
/// §2b.3, native snooze step 2). Pure: offsets add to [nowWall];
/// `tomorrow_morning` is 09:00:00 on the calendar day after [nowWall]'s,
/// also when pressed before 09:00. The result keeps [nowWall]'s UTC flag, so a
/// UTC value can carry zone-free wall-clock fields.
DateTime snoozeUntilWallClock(String preset, DateTime nowWall) {
  switch (preset) {
    case '5_min':
      return nowWall.add(const Duration(minutes: 5));
    case '30_min':
      return nowWall.add(const Duration(minutes: 30));
    case '1_hour':
      return nowWall.add(const Duration(hours: 1));
    case 'tomorrow_morning':
      final n = nowWall;
      return n.isUtc
          ? DateTime.utc(n.year, n.month, n.day + 1, 9)
          : DateTime(n.year, n.month, n.day + 1, 9);
    default:
      throw ArgumentError.value(preset, 'preset');
  }
}

/// Throws unless [receiptId] is null or its `action_receipts` row is visible
/// to the current transaction (OPH-427). Shared by the stores that apply
/// pulled actions.
Future<void> requireActionReceipt(AwDatabase db, String? receiptId) async {
  if (receiptId == null) return;
  final row = await (db.select(
    db.actionReceipts,
  )..where((r) => r.eventId.equals(receiptId))).getSingleOrNull();
  if (row == null) {
    throw StateError('action receipt $receiptId is not in this transaction');
  }
}

/// Statuses that appear on planning lists (Home, project Tasks). Inbox captures
/// (`inbox`) are excluded — they live only in the Inbox until triaged (OPH-107);
/// terminal statuses (completed/cancelled/archived) never appear here either.
const kPlanningStatuses = ['open', 'scheduled', 'in_progress', 'waiting'];

/// Local-first task access (OPH-054): reads are drift watch queries over the
/// replica; writes change the replica optimistically AND enqueue the same
/// patch in the outbox (OPH-055) inside one transaction, then poke the sync
/// engine. The server stays canonical — pulled snapshots overwrite rows.
///
/// A create/update body may carry "when" and duration (OPH-372, ADR-0053):
/// `'startAt': awWhenIso(day)` (a day, stored as its local midnight) and
/// `'estimatedMinutes': int` (1..[kAwMaxEstimatedMinutes] from the UI); `null`
/// clears either. Neither touches `dueAt`, `remindAt` or the calendar block's
/// `scheduled*` — the three times are never merged.
class TaskStore {
  TaskStore(this._db, this._poke, {this.userId});

  final AwDatabase _db;
  final void Function() _poke;

  /// Who is writing — stamped as `createdBy` on a local create so the row is
  /// right before the server answers (a member's Home shows what they made
  /// that nobody took; see [TaskScope]). Null in a background isolate that
  /// never creates.
  final String? userId;

  // ── Reads ──────────────────────────────────────────────────────────────────

  /// The planning set — plus, since OPH-185, whatever was completed on or
  /// after [completedSince] (the current local day's start).
  ///
  /// DESIGN §20 C1: completing is feedback, not disappearance. Passing null
  /// keeps the old behaviour (terminal statuses hidden outright), which is what
  /// callers that are not a day-scoped planning list want.
  Stream<List<Task>> watchOpen(
    String workspaceId, {
    DateTime? completedSince,
  }) => watchOpenIn(
    TaskScope.workspace(workspaceId),
    completedSince: completedSince,
  );

  /// [watchOpen] over a [TaskScope] — one workspace, or a member's own work
  /// across an organisation's.
  Stream<List<Task>> watchOpenIn(TaskScope scope, {DateTime? completedSince}) =>
      _watchList(
        scope.workspaceIds.first,
        (t) =>
            taskScopeFilter(_db, t, scope) &
            (t.status.isIn(kPlanningStatuses) |
                _completedSince(t, completedSince)),
      );

  /// Every status — the Board's source (OPH-168): its columns include
  /// terminal statuses the planning lists deliberately hide.
  Stream<List<Task>> watchAll(String workspaceId) =>
      watchAllIn(TaskScope.workspace(workspaceId));

  Stream<List<Task>> watchAllIn(TaskScope scope) => _watchList(
    scope.workspaceIds.first,
    (t) => taskScopeFilter(_db, t, scope),
  );

  /// Whether the scope holds any task at all, of any status (OPH-404): the
  /// line between Home's first-run empty state and its "all done" one. One
  /// row, no join — Home watches it beside its own list.
  Stream<bool> watchHasAnyIn(TaskScope scope) {
    final query = _db.selectOnly(_db.tasks)
      ..addColumns([_db.tasks.id])
      ..where(taskScopeFilter(_db, _db.tasks, scope))
      ..limit(1);
    return query.watch().map((rows) => rows.isNotEmpty);
  }

  Stream<List<Task>> watchInbox(String workspaceId) =>
      watchInboxIn(TaskScope.workspace(workspaceId));

  Stream<List<Task>> watchInboxIn(TaskScope scope) => _watchList(
    scope.workspaceIds.first,
    (t) => taskScopeFilter(_db, t, scope) & t.status.equals('inbox'),
  );

  Stream<List<Task>> watchProjectTasks(
    String workspaceId,
    String projectId, {
    DateTime? completedSince,
  }) => _watchList(
    workspaceId,
    (t) =>
        t.workspaceId.equals(workspaceId) &
        t.projectId.equals(projectId) &
        (t.status.isIn(kPlanningStatuses) | _completedSince(t, completedSince)),
  );

  /// A task's subtasks (OPH-394, E-07): what its detail lists. Open and
  /// completed ones — a finished step is progress, shown ticked; cancelled and
  /// archived ones were decided against. Oldest first: the order they were
  /// written down in.
  Stream<List<Task>> watchSubtasks(String parentTaskId) => _watchList(
    parentTaskId,
    (t) =>
        t.parentTaskId.equals(parentTaskId) &
        t.status.isIn([...kPlanningStatuses, 'inbox', 'completed']),
  ).map((tasks) => tasks.reversed.toList());

  /// The ids [scope] covers among [statuses] — what a search over several
  /// workspaces narrows its hits to, so a member's Home search finds their own
  /// work and not a colleague's task that happens to share the words.
  Future<Set<String>> idsIn(TaskScope scope, List<String> statuses) async {
    final rows =
        await (_db.selectOnly(_db.tasks)
              ..addColumns([_db.tasks.id])
              ..where(
                taskScopeFilter(_db, _db.tasks, scope) &
                    _db.tasks.status.isIn(statuses),
              ))
            .get();
    return {for (final row in rows) row.read(_db.tasks.id)!};
  }

  /// "Completed on or after this instant, AND still worth showing today" — or
  /// nothing at all when the caller passed no boundary. A constant false keeps
  /// the two branches of the OR symmetrical instead of forcing every caller to
  /// build two queries.
  ///
  /// The due bound is round 12 #3 (OPH-211, DESIGN §20 C1 as revised):
  /// completing a task is feedback, so it stays put for the rest of the day —
  /// but only when its due date is TODAY, or it has none. A task that was
  /// already overdue leaves the planning lists the moment it is done: a
  /// struck-through row under a red "Geciken" header tells the user nothing
  /// they do not know, and inflates the one count that should mean "still owed".
  /// Its address from that instant is the Completed archive (§20 C4).
  Expression<bool> _completedSince($TasksTable t, DateTime? since) =>
      since == null
      ? const Constant(false)
      : t.status.equals('completed') &
            t.completedAt.isBiggerOrEqualValue(since.toUtc()) &
            (t.dueAt.isNull() | t.dueAt.isBiggerOrEqualValue(since.toUtc()));

  /// The Completed archive (OPH-186, DESIGN §20 C4), newest first.
  ///
  /// Ordering is the user's own rule: **the task's own date when it has one,
  /// otherwise when they finished it** — `COALESCE(due_at, completed_at)`. Read
  /// from the local replica; the data is already here, and an archive that
  /// needs the network is an archive you cannot trust.
  ///
  /// Deliberately NOT built on [_watchList]: that one joins the tag table, and
  /// a `LIMIT` on a joined statement counts JOINED rows — a task with three
  /// tags would eat three slots of the page and page sizes would depend on how
  /// many tags the user happens to use. So the page is taken over task rows and
  /// the tags for exactly that page are read afterwards. The cost of that
  /// choice, stated rather than hidden: this stream re-emits on task changes,
  /// not on a tag rename — acceptable for an archive, wrong for a live list.
  Stream<List<Task>> watchCompleted(
    String workspaceId, {
    required int limit,
    int offset = 0,
  }) => watchCompletedIn(
    TaskScope.workspace(workspaceId),
    limit: limit,
    offset: offset,
  );

  /// [watchCompleted] over a [TaskScope].
  Stream<List<Task>> watchCompletedIn(
    TaskScope scope, {
    required int limit,
    int offset = 0,
  }) {
    final page = _db.select(_db.tasks)
      ..where(
        (t) => taskScopeFilter(_db, t, scope) & t.status.equals('completed'),
      )
      ..orderBy([
        (t) => OrderingTerm(
          expression: CustomExpression<DateTime>(
            'COALESCE(due_at, completed_at)',
          ),
          mode: OrderingMode.desc,
        ),
        // A stable tiebreaker: ULIDs sort by creation, so two tasks with
        // the same sort instant keep a deterministic order across pages.
        // Without it a page boundary can repeat or skip a row.
        (t) => OrderingTerm.desc(t.id),
      ])
      ..limit(limit, offset: offset);
    return page.watch().asyncMap((records) async {
      if (records.isEmpty) return const <Task>[];
      final ids = [for (final record in records) record.id];
      final tagRows = await (_db.select(
        _db.taskTagRows,
      )..where((r) => r.taskId.isIn(ids))).get();
      final tagsByTask = <String, List<String>>{};
      for (final row in tagRows) {
        tagsByTask.putIfAbsent(row.taskId, () => []).add(row.tagId);
      }
      return [
        for (final record in records)
          _task(record, tagIds: (tagsByTask[record.id]?..sort()) ?? const []),
      ];
    });
  }

  /// Everything completed at or after [since], whatever its due date — what
  /// "done today" and "done this week" are counted from (OPH-504/505).
  Stream<List<Task>> watchCompletedSinceIn(TaskScope scope, DateTime since) =>
      _watchList(
        scope.workspaceIds.first,
        (t) =>
            taskScopeFilter(_db, t, scope) &
            t.status.equals('completed') &
            t.completedAt.isBiggerOrEqualValue(since.toUtc()),
      );

  /// One WATCHED JOIN, not two combined streams: lists hydrate tagIds
  /// (OPH-165, DESIGN T4) while keeping the single-stream emission semantics
  /// the sync tests rely on — drift re-emits this stream when EITHER table
  /// changes.
  Stream<List<Task>> _watchList(
    String workspaceId,
    Expression<bool> Function($TasksTable) filter,
  ) {
    final query =
        (_db.select(_db.tasks)
              ..where(filter)
              // ULIDs sort by creation time — newest first, like the server
              // list.
              ..orderBy([(t) => OrderingTerm.desc(t.id)]))
            .join([
              leftOuterJoin(
                _db.taskTagRows,
                _db.taskTagRows.taskId.equalsExp(_db.tasks.id),
              ),
            ]);
    return query.watch().map((rows) {
      // The join multiplies rows per tag; regroup preserving query order.
      final order = <String>[];
      final tasksById = <String, TaskRecord>{};
      final tagsByTask = <String, List<String>>{};
      for (final row in rows) {
        final record = row.readTable(_db.tasks);
        if (!tasksById.containsKey(record.id)) {
          order.add(record.id);
          tasksById[record.id] = record;
        }
        final tagRow = row.readTableOrNull(_db.taskTagRows);
        if (tagRow != null) {
          tagsByTask.putIfAbsent(record.id, () => []).add(tagRow.tagId);
        }
      }
      return [
        for (final id in order)
          _task(tasksById[id]!, tagIds: (tagsByTask[id]?..sort()) ?? const []),
      ];
    });
  }

  /// Detail = task row + tag joins + checklist, live on every part. Null
  /// while the row is not in the replica: not pulled yet, or gone — a
  /// tombstone deletes the row (OPH-419). The caller tells the two apart; it
  /// used to drop nulls, and an open detail kept its deleted task on screen.
  Stream<Task?> watchDetail(String taskId) => combineLatest3(
    (_db.select(
      _db.tasks,
    )..where((t) => t.id.equals(taskId))).watchSingleOrNull(),
    (_db.select(
      _db.taskTagRows,
    )..where((r) => r.taskId.equals(taskId))).watch(),
    (_db.select(_db.checklistItems)
          ..where((c) => c.taskId.equals(taskId))
          ..orderBy([
            (c) => OrderingTerm.asc(c.sortOrder),
            (c) => OrderingTerm.asc(c.createdAt),
          ]))
        .watch(),
    (record, tagRows, checklist) => record == null
        ? null
        : _task(
            record,
            tagIds: [for (final r in tagRows) r.tagId]..sort(),
            checklist: [
              for (final c in checklist)
                ChecklistItem(
                  id: c.id,
                  title: c.title,
                  isDone: c.isDone,
                  sortOrder: c.sortOrder,
                ),
            ],
          ),
  );

  /// One read of a task's detail (row + tags + checklist), null when it is
  /// gone (OPH-377).
  Future<Task?> detailOnce(String taskId) async {
    final record = await (_db.select(
      _db.tasks,
    )..where((t) => t.id.equals(taskId))).getSingleOrNull();
    if (record == null) return null;
    final tagRows = await (_db.select(
      _db.taskTagRows,
    )..where((r) => r.taskId.equals(taskId))).get();
    final checklist =
        await (_db.select(_db.checklistItems)
              ..where((c) => c.taskId.equals(taskId))
              ..orderBy([
                (c) => OrderingTerm.asc(c.sortOrder),
                (c) => OrderingTerm.asc(c.createdAt),
              ]))
            .get();
    return _task(
      record,
      tagIds: [for (final r in tagRows) r.tagId]..sort(),
      checklist: [
        for (final c in checklist)
          ChecklistItem(
            id: c.id,
            title: c.title,
            isDone: c.isDone,
            sortOrder: c.sortOrder,
          ),
      ],
    );
  }

  // ── Writes (optimistic + outbox) ───────────────────────────────────────────

  Future<String> create(String workspaceId, Map<String, dynamic> body) async {
    final id = newUlid();
    final patch = {...body};
    // Urgent alarms demand acknowledgement unless opted out (server parity).
    if (patch['isUrgent'] == true &&
        !patch.containsKey('requiresAcknowledgement')) {
      patch['requiresAcknowledgement'] = true;
    }
    // A capture created WITH a date or project isn't a capture — promote it so
    // it lands on planning lists, not the Inbox (OPH-107 parity with update).
    // A "when" is a date too (OPH-372).
    if (patch['status'] == 'inbox' &&
        (patch['dueAt'] != null ||
            patch['startAt'] != null ||
            patch['projectId'] != null)) {
      patch['status'] = 'open';
    }
    final tagIds = ((patch['tagIds'] as List?) ?? const []).cast<String>();

    await _db.transaction(() async {
      await _db
          .into(_db.tasks)
          .insert(
            TasksCompanion.insert(
              id: id,
              workspaceId: workspaceId,
              title: (patch['title'] as String).trim(),
              titleFold: Value(
                foldSearchText((patch['title'] as String).trim()),
              ),
              projectId: Value(patch['projectId'] as String?),
              parentTaskId: Value(patch['parentTaskId'] as String?),
              status: Value((patch['status'] as String?) ?? 'open'),
              priority: Value((patch['priority'] as String?) ?? 'none'),
              description: Value(patch['description'] as String?),
              descriptionFold: Value(
                patch['description'] == null
                    ? null
                    : foldSearchText(patch['description'] as String),
              ),
              dueAt: _dateValue(patch, 'dueAt'),
              remindAt: _dateValue(patch, 'remindAt'),
              startAt: _dateValue(patch, 'startAt'),
              estimatedMinutes: Value(patch['estimatedMinutes'] as int?),
              isUrgent: Value((patch['isUrgent'] as bool?) ?? false),
              requiresAcknowledgement: Value(
                (patch['requiresAcknowledgement'] as bool?) ?? false,
              ),
              calendarMirrorEnabled: Value(
                (patch['calendarMirrorEnabled'] as bool?) ?? false,
              ),
              sortOrder: Value((patch['sortOrder'] as int?) ?? 0),
              createdAt: Value(DateTime.now().toUtc()),
              updatedAt: Value(DateTime.now().toUtc()),
              createdBy: Value(userId),
            ),
          );
      if (tagIds.isNotEmpty) await replaceTaskTags(_db, id, tagIds);
      await enqueueMutation(
        _db,
        workspaceId: workspaceId,
        entityType: 'task',
        entityId: id,
        operation: 'create',
        patch: patch,
      );
    });
    _poke();
    return id;
  }

  ///
  /// [receiptId] (OPH-427): the write applies a pulled action whose
  /// `action_receipts` row the caller inserted in its own transaction; the
  /// write then runs inside that transaction and refuses to run without the
  /// receipt, so neither can commit without the other. Null — a UI tap —
  /// behaves as it always did.
  Future<void> update(
    String taskId,
    Map<String, dynamic> patch, {
    String? receiptId,
  }) async {
    final record = await _record(taskId);
    if (record == null) return;
    final effective = {...patch};
    if (effective['isUrgent'] == true &&
        !effective.containsKey('requiresAcknowledgement')) {
      effective['requiresAcknowledgement'] = true;
    }
    // Auto-promote a capture: giving an inbox item a date or a project means it
    // has been triaged, so it graduates to 'open' in the SAME write + outbox
    // mutation (OPH-107) — unless the caller set status explicitly.
    if (record.status == 'inbox' && !effective.containsKey('status')) {
      final gainsDate =
          (effective.containsKey('dueAt') && effective['dueAt'] != null) ||
          (effective.containsKey('startAt') && effective['startAt'] != null);
      final gainsProject =
          effective.containsKey('projectId') && effective['projectId'] != null;
      if (gainsDate || gainsProject) effective['status'] = 'open';
    }

    var companion = const TasksCompanion();
    if (effective.containsKey('title')) {
      final title = (effective['title'] as String).trim();
      companion = companion.copyWith(
        title: Value(title),
        titleFold: Value(foldSearchText(title)),
      );
    }
    if (effective.containsKey('description')) {
      final description = effective['description'] as String?;
      companion = companion.copyWith(
        description: Value(description),
        descriptionFold: Value(
          description == null ? null : foldSearchText(description),
        ),
      );
    }
    if (effective.containsKey('projectId')) {
      companion = companion.copyWith(
        projectId: Value(effective['projectId'] as String?),
      );
    }
    if (effective.containsKey('priority')) {
      companion = companion.copyWith(
        priority: Value(effective['priority'] as String),
      );
    }
    if (effective.containsKey('isUrgent')) {
      companion = companion.copyWith(
        isUrgent: Value(effective['isUrgent'] as bool),
      );
    }
    if (effective.containsKey('requiresAcknowledgement')) {
      companion = companion.copyWith(
        requiresAcknowledgement: Value(
          effective['requiresAcknowledgement'] as bool,
        ),
      );
    }
    if (effective.containsKey('calendarMirrorEnabled')) {
      companion = companion.copyWith(
        calendarMirrorEnabled: Value(
          effective['calendarMirrorEnabled'] as bool,
        ),
      );
    }
    if (effective.containsKey('dueAt')) {
      companion = companion.copyWith(dueAt: _dateValue(effective, 'dueAt'));
    }
    if (effective.containsKey('remindAt')) {
      companion = companion.copyWith(
        remindAt: _dateValue(effective, 'remindAt'),
      );
    }
    if (effective.containsKey('startAt')) {
      companion = companion.copyWith(startAt: _dateValue(effective, 'startAt'));
    }
    if (effective.containsKey('estimatedMinutes')) {
      companion = companion.copyWith(
        estimatedMinutes: Value(effective['estimatedMinutes'] as int?),
      );
    }
    if (effective.containsKey('scheduledStartAt')) {
      companion = companion.copyWith(
        scheduledStartAt: _dateValue(effective, 'scheduledStartAt'),
      );
    }
    if (effective.containsKey('scheduledEndAt')) {
      companion = companion.copyWith(
        scheduledEndAt: _dateValue(effective, 'scheduledEndAt'),
      );
    }
    // OPH-178: silence (or give back) this task's alarms. A marker, not a
    // schedule — the engine reads it and cancels every alarm the task owns.
    if (effective.containsKey('alarmsMutedAt')) {
      companion = companion.copyWith(
        alarmsMutedAt: _dateValue(effective, 'alarmsMutedAt'),
      );
    }
    if (effective.containsKey('sortOrder')) {
      companion = companion.copyWith(
        sortOrder: Value(effective['sortOrder'] as int),
      );
    }
    if (effective.containsKey('status')) {
      final status = effective['status'] as String;
      companion = companion.copyWith(status: Value(status));
      // completed_at bookkeeping mirrors the server (OPH-033).
      if (status == 'completed' && record.status != 'completed') {
        companion = companion.copyWith(
          completedAt: Value(DateTime.now().toUtc()),
        );
      } else if (status != 'completed' && record.status == 'completed') {
        companion = companion.copyWith(completedAt: const Value(null));
      }
    }
    companion = companion.copyWith(updatedAt: Value(DateTime.now().toUtc()));

    await _db.transaction(() async {
      await _requireReceipt(receiptId);
      await (_db.update(
        _db.tasks,
      )..where((t) => t.id.equals(taskId))).write(companion);
      await enqueueMutation(
        _db,
        workspaceId: record.workspaceId,
        entityType: 'task',
        entityId: taskId,
        operation: 'update',
        patch: effective,
      );
    });
    // A receipted write is still inside the caller's transaction: the
    // applier pokes once that one commits (OPH-427).
    if (receiptId == null) _poke();
  }

  /// Set or clear a task's "when" (OPH-372, ADR-0053) — a DAY, stored as its
  /// local midnight. Only `startAt` is written: the deadline, the reminder and
  /// the calendar block stay where they are. The OPH-373 parser writes the
  /// same body key (`'startAt': awWhenIso(day)`) through [create]/[update].
  Future<void> setWhen(String taskId, DateTime? day) =>
      update(taskId, {'startAt': day == null ? null : awWhenIso(day)});

  /// Set or clear how long a task takes, in minutes (OPH-372). The calendar
  /// block follows it. [seriesScope] is the series question's answer for a
  /// recurring task (duration is a series template field).
  Future<void> setDuration(
    String taskId,
    int? minutes, {
    String? seriesScope,
  }) => update(taskId, {
    'estimatedMinutes': minutes,
    'seriesScope': ?seriesScope,
  });

  Future<void> complete(String taskId, {String? receiptId}) =>
      update(taskId, {'status': 'completed'}, receiptId: receiptId);

  Future<void> reopen(String taskId) => update(taskId, {'status': 'open'});

  /// Snooze presets shared with the server (BLUEPRINT §4.9). Offsets are
  /// from "now"; tomorrow_morning is 09:00 on the device's wall clock — the
  /// server's task-timezone version applies when snoozing over REST. The rule
  /// itself is [snoozeUntilWallClock], which the native AlarmKit snooze
  /// mirrors (fixture `test/fixtures/snooze_preset_cases.json`).
  static DateTime snoozeUntilFor(String preset, {DateTime? now}) {
    final base = now ?? DateTime.now();
    return snoozeUntilWallClock(
      preset,
      preset == 'tomorrow_morning' ? base.toLocal() : base,
    );
  }

  /// Silence this task's alarms indefinitely (OPH-178, round 9 #6.7) — WITHOUT
  /// completing it. Marking a task done to make it shut up would be a lie in the
  /// data; this is a reversible, replicated fact the engine reads
  /// (`alarmInstantsFor` → no alarms → the rows are cancelled everywhere).
  Future<void> muteAlarms(String taskId, {String? receiptId}) => update(
    taskId,
    {'alarmsMutedAt': DateTime.now().toUtc().toIso8601String()},
    receiptId: receiptId,
  );

  /// Give the alarms back. Whether one still fires depends on its instant —
  /// the caller tells the user when it has already passed.
  Future<void> unmuteAlarms(String taskId) =>
      update(taskId, {'alarmsMutedAt': null});

  /// Offline-first snooze (OPH-062): the task AND its active alarm move
  /// locally in one transaction; the outbox patch replays the same semantics
  /// server-side (sync push snoozedUntil → reminder snooze, same trx).
  ///
  /// The one-element [snoozeBatch]. [until] is written as given (a native
  /// AlarmKit snooze fixed it at press time); [receiptId] as in [update].
  Future<void> snooze(
    String taskId, {
    String? preset,
    DateTime? until,
    String? receiptId,
  }) => snoozeBatch(
    [taskId],
    until: until ?? snoozeUntilFor(preset!),
    receiptId: receiptId,
  );

  /// A group snooze (OPH-439, NOTIFICATIONS §2b.3): every task in [taskIds]
  /// moves to the same [until] in ONE transaction — the receipt check first,
  /// then per task (de-duplicated, so a task listed once per occurrence of a
  /// grouped alarm counts once) its `snoozedUntil`, every active alarm
  /// `snoozed` with `snoozeCount + 1`, and one outbox mutation. A completed,
  /// cancelled or unknown task is skipped. [until] is never shifted: a
  /// target minute that already holds another urgent alarm is grouped with
  /// it by the planner (ADR-0068).
  Future<void> snoozeBatch(
    List<String> taskIds, {
    required DateTime until,
    String? receiptId,
  }) async {
    final snoozeUntil = until.toUtc();
    final ids = taskIds.toSet();
    var wrote = false;

    await _db.transaction(() async {
      await _requireReceipt(receiptId);
      for (final taskId in ids) {
        final record = await _record(taskId);
        if (record == null) continue;
        if (record.status == 'completed' || record.status == 'cancelled') {
          continue;
        }
        final now = DateTime.now().toUtc();
        await (_db.update(_db.tasks)..where((t) => t.id.equals(taskId))).write(
          TasksCompanion(
            snoozedUntil: Value(snoozeUntil),
            updatedAt: Value(now),
          ),
        );
        // Every active alarm of the task (a reminder AND a deadline, OPH-175),
        // each carrying its own round count (OPH-177) — read first, because the
        // count is per row.
        final active =
            await (_db.select(_db.reminders)..where(
                  (r) =>
                      r.taskId.equals(taskId) &
                      r.status.isIn(const [
                        'scheduled',
                        'snoozed',
                        'delivered',
                      ]),
                ))
                .get();
        for (final alarm in active) {
          await (_db.update(
            _db.reminders,
          )..where((r) => r.id.equals(alarm.id))).write(
            RemindersCompanion(
              status: const Value('snoozed'),
              snoozedUntil: Value(snoozeUntil),
              snoozeCount: Value(alarm.snoozeCount + 1),
              updatedAt: Value(now),
            ),
          );
        }
        await enqueueMutation(
          _db,
          workspaceId: record.workspaceId,
          entityType: 'task',
          entityId: taskId,
          operation: 'update',
          patch: {'snoozedUntil': snoozeUntil.toIso8601String()},
        );
        wrote = true;
      }
    });
    if (wrote && receiptId == null) _poke();
  }

  /// Pokes sync once for writes that were part of a caller's transaction
  /// (a receipted action, OPH-427) — call it after that transaction
  /// committed, never inside it.
  void pokeSync() => _poke();

  /// A write made for a pulled action must sit in the transaction that holds
  /// its receipt (NOTIFICATIONS §2b.3); one without it is a caller bug.
  Future<void> _requireReceipt(String? receiptId) =>
      requireActionReceipt(_db, receiptId);

  /// Replace-set tags, like `PUT /tasks/:id/tags` (synced as an update patch).
  Future<void> setTags(String taskId, List<String> tagIds) async {
    final record = await _record(taskId);
    if (record == null) return;
    await _db.transaction(() async {
      await replaceTaskTags(_db, taskId, tagIds);
      await enqueueMutation(
        _db,
        workspaceId: record.workspaceId,
        entityType: 'task',
        entityId: taskId,
        operation: 'update',
        patch: {'tagIds': tagIds},
      );
    });
    _poke();
  }

  Future<void> delete(String taskId) async {
    final record = await _record(taskId);
    if (record == null) return;
    await _db.transaction(() async {
      await (_db.delete(_db.tasks)..where((t) => t.id.equals(taskId))).go();
      await (_db.delete(
        _db.taskTagRows,
      )..where((r) => r.taskId.equals(taskId))).go();
      await (_db.delete(
        _db.checklistItems,
      )..where((c) => c.taskId.equals(taskId))).go();
      // A shortcut to a task that no longer exists would render as broken
      // until the server's cascade comes back (OPH-197/198).
      await forgetQuickLinksFor(
        _db,
        workspaceId: record.workspaceId,
        kind: QuickKind.task,
        targetIds: [taskId],
      );
      await enqueueMutation(
        _db,
        workspaceId: record.workspaceId,
        entityType: 'task',
        entityId: taskId,
        operation: 'delete',
      );
    });
    _poke();
  }

  // ── Checklist (each item is its own sync entity) ───────────────────────────

  Future<void> addChecklistItem(String taskId, String title) async {
    final record = await _record(taskId);
    if (record == null) return;
    final existing = await (_db.select(
      _db.checklistItems,
    )..where((c) => c.taskId.equals(taskId))).get();
    final id = newUlid();
    final sortOrder = existing.length;
    await _db.transaction(() async {
      await _db
          .into(_db.checklistItems)
          .insert(
            ChecklistItemsCompanion.insert(
              id: id,
              taskId: taskId,
              title: title,
              sortOrder: Value(sortOrder),
              createdAt: Value(DateTime.now().toUtc()),
              updatedAt: Value(DateTime.now().toUtc()),
            ),
          );
      await enqueueMutation(
        _db,
        workspaceId: record.workspaceId,
        entityType: 'checklist_item',
        entityId: id,
        operation: 'create',
        patch: {'taskId': taskId, 'title': title, 'sortOrder': sortOrder},
      );
    });
    _poke();
  }

  Future<void> setChecklistItemDone(
    String taskId,
    String itemId, {
    required bool isDone,
  }) async {
    final record = await _record(taskId);
    if (record == null) return;
    await _db.transaction(() async {
      await (_db.update(
        _db.checklistItems,
      )..where((c) => c.id.equals(itemId))).write(
        ChecklistItemsCompanion(
          isDone: Value(isDone),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
      await enqueueMutation(
        _db,
        workspaceId: record.workspaceId,
        entityType: 'checklist_item',
        entityId: itemId,
        operation: 'update',
        patch: {'isDone': isDone},
      );
    });
    _poke();
  }

  /// The server's `checklist_item.title` limit (`str(500)`, 1–500 chars).
  static const checklistTitleMax = 500;

  /// Renames a checklist item in place (OPH-416, issue #38). The title is
  /// trimmed and clamped to the server's 500 chars; an empty or unchanged
  /// title writes nothing, so a cancelled edit never reaches the outbox.
  Future<void> renameChecklistItem(
    String taskId,
    String itemId,
    String rawTitle,
  ) async {
    var title = rawTitle.trim();
    if (title.isEmpty) return;
    if (title.length > checklistTitleMax) {
      // UTF-16 units, as the server's JS `length` counts; never split a pair.
      var end = checklistTitleMax;
      final last = title.codeUnitAt(end - 1);
      if (last >= 0xD800 && last <= 0xDBFF) end--;
      title = title.substring(0, end).trimRight();
    }
    final record = await _record(taskId);
    if (record == null) return;
    final current = await (_db.select(
      _db.checklistItems,
    )..where((c) => c.id.equals(itemId))).getSingleOrNull();
    if (current == null || current.title == title) return;
    await _db.transaction(() async {
      await (_db.update(
        _db.checklistItems,
      )..where((c) => c.id.equals(itemId))).write(
        ChecklistItemsCompanion(
          title: Value(title),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
      await enqueueMutation(
        _db,
        workspaceId: record.workspaceId,
        entityType: 'checklist_item',
        entityId: itemId,
        operation: 'update',
        patch: {'title': title},
      );
    });
    _poke();
  }

  Future<void> deleteChecklistItem(String taskId, String itemId) async {
    final record = await _record(taskId);
    if (record == null) return;
    await _db.transaction(() async {
      await (_db.delete(
        _db.checklistItems,
      )..where((c) => c.id.equals(itemId))).go();
      await enqueueMutation(
        _db,
        workspaceId: record.workspaceId,
        entityType: 'checklist_item',
        entityId: itemId,
        operation: 'delete',
      );
    });
    _poke();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  Future<TaskRecord?> _record(String taskId) => (_db.select(
    _db.tasks,
  )..where((t) => t.id.equals(taskId))).getSingleOrNull();

  Value<DateTime?> _dateValue(Map<String, dynamic> patch, String key) {
    final raw = patch[key];
    return Value(raw == null ? null : DateTime.parse(raw as String).toUtc());
  }

  Task _task(
    TaskRecord r, {
    List<String> tagIds = const [],
    List<ChecklistItem> checklist = const [],
  }) => Task(
    id: r.id,
    workspaceId: r.workspaceId,
    projectId: r.projectId,
    parentTaskId: r.parentTaskId,
    title: r.title,
    description: r.description,
    status: r.status,
    priority: r.priority,
    colorRgb: r.colorRgb,
    startAt: r.startAt,
    estimatedMinutes: r.estimatedMinutes,
    dueAt: r.dueAt,
    scheduledStartAt: r.scheduledStartAt,
    scheduledEndAt: r.scheduledEndAt,
    remindAt: r.remindAt,
    snoozedUntil: r.snoozedUntil,
    alarmsMutedAt: r.alarmsMutedAt,
    completedAt: r.completedAt,
    timezone: r.timezone,
    isUrgent: r.isUrgent,
    requiresAcknowledgement: r.requiresAcknowledgement,
    calendarMirrorEnabled: r.calendarMirrorEnabled,
    seriesId: r.seriesId,
    occurrenceDate: r.occurrenceDate,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
    sortOrder: r.sortOrder,
    revision: r.revision,
    tagIds: tagIds,
    checklist: checklist,
  );
}
