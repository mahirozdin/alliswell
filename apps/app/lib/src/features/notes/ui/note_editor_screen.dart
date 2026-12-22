import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../quick_access/data/quick_link.dart';
import '../../quick_access/ui/quick_access_add.dart';
import '../../../core/deep_link.dart';
import '../../../i18n/i18n.dart';
import '../../../sections.dart';
import '../../../widgets/route_leading.dart';
import '../../../widgets/status_views.dart';
import '../../integrations/providers.dart' show urlLauncherProvider;
import '../../files/providers.dart';
import '../../files/ui/file_widgets.dart' show UploadRowTile;
import '../../files/ui/note_drop_target.dart';
import '../../files/ui/note_media.dart';
import 'package:markdown_forge/markdown_forge.dart';
import '../../../theme/tokens.dart';
import '../markdown/markdown_forge_adapters.dart';
import '../data/note.dart';
import '../data/external_document.dart';
import '../data/external_session.dart';
import '../data/note_document.dart';
import 'external_doc_band.dart';
import '../providers.dart';
import 'modes/note_mode_control.dart';
import 'note_conflict_banner.dart';
import 'note_versions_screen.dart';
import 'note_export.dart';
import '../../workspaces/workspaces.dart';
import '../../../widgets/swipe_actions.dart' show awConfirmDelete;
import '../../../widgets/popup_menu.dart';

/// The note editor (OPH-044, rebuilt for three modes in OPH-248).
///
/// A note is a DOCUMENT (DESIGN §29). What it is made of decides which surfaces
/// may edit it — `NoteDocument` owns that decision, and this screen is the
/// shell around it: app bar, mode control, autosave.
///
/// The old `_showMarkdownPreview()` is gone. It was a read-only monospace sheet
/// of the generated markdown, which is neither Reading (that renders now) nor
/// Source (that edits now); keeping it would have left three ways to look at
/// one document, two of them worse.
class NoteEditorScreen extends ConsumerWidget {
  const NoteEditorScreen({super.key, this.noteId, this.external = false});

  final String? noteId;

  /// Whether this is somebody else's FILE rather than one of our notes
  /// (OPH-251). The same editor either way — same modes, same toolbar — which
  /// is the point: it is the same job. What changes is that the document is
  /// permanently marked (W1) and never autosaved (W2).
  final bool external;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (external) return const _NoteEditor(note: null, external: true);
    if (noteId == null) return const _NoteEditor(note: null);
    final note = ref.watch(noteDetailProvider(noteId!));
    return note.when(
      loading: () => _NoteEditorWaiting(noteId: noteId!),
      error: (error, _) => Scaffold(
        appBar: AppBar(),
        body: Center(child: Text('$error')),
      ),
      // T-02: the detail stream keeps its last value when a pull deletes the
      // row, so the editor still has the text; this says the note is gone.
      data: (value) => _NoteEditor(
        note: value,
        deletedElsewhere: ref.watch(noteExistsProvider(noteId!)).value == false,
      ),
    );
  }
}

/// The note's row is not in the replica (yet). A spinner while the server
/// says the note exists — the pull brings it — and an answer otherwise (R-05):
/// a link to a deleted, mistyped or foreign note used to spin forever with no
/// app bar and no way out. The task detail's pattern (OPH-392, E-17).
class _NoteEditorWaiting extends ConsumerWidget {
  const _NoteEditorWaiting({required this.noteId});

  final String noteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final absence = ref.watch(noteAbsenceProvider(noteId)).value;
    return Scaffold(
      appBar: absence == null ? null : AppBar(leading: awRouteLeading(context)),
      body: switch (absence) {
        null => const Center(child: CircularProgressIndicator()),
        // T-02: a missing note is not a fault. The error state's "Something
        // went wrong" and cloud-off badge read as a dropped connection; this
        // names what is missing.
        NoteAbsence.gone => AwEmptyState(
          key: const Key('note-detail-gone'),
          icon: Icons.search_off_outlined,
          title: 'note.notFoundTitle'.tr(),
          message: 'note.notFoundBody'.tr(),
          action: OutlinedButton.icon(
            onPressed: () => GoRouter.of(context).go(AppSection.home.path),
            icon: const Icon(Icons.home_outlined),
            label: Text('error.goHome'.tr()),
          ),
        ),
        NoteAbsence.unreachable => AwErrorState(
          key: const Key('note-detail-unreachable'),
          message: 'error.NETWORK_ERROR'.tr(),
          onRetry: () => ref.invalidate(noteAbsenceProvider(noteId)),
        ),
      },
    );
  }
}

class _NoteEditor extends ConsumerStatefulWidget {
  const _NoteEditor({
    required this.note,
    this.external = false,
    this.deletedElsewhere = false,
  });

  final NoteDetail? note;
  final bool external;

  /// The note was deleted on the server and a pull removed its row while it
  /// was open (T-02). The editor turns read-only: the text stays readable and
  /// exportable, nothing is saved after it, and a notice says why.
  final bool deletedElsewhere;

  @override
  ConsumerState<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends ConsumerState<_NoteEditor> {
  static const _autosaveDelay = Duration(milliseconds: 1500);

  late final NoteDocument _doc;
  Timer? _debounce;
  String? _noteId;
  bool _isPinned = false;
  bool _isArchived = false;
  bool _dirty = false;
  bool _saving = false;

  /// D21: autosave stops being silent.
  ///
  /// "Silent autosave plus an eventual failure is how people lose work and
  /// trust." Before this the editor saved without a word AND swallowed its
  /// errors — `_save`'s catch simply re-marked the note dirty and hoped the
  /// next keystroke would retry.
  _SaveState _saveState = _SaveState.idle;

  /// `State.mounted` is still TRUE inside `dispose()`, and `dispose` flushes a
  /// pending save — so the indicator's `setState` fired on a widget being torn
  /// down and the framework asserted "defunct". `mounted` is the wrong guard
  /// here; this is the right one.
  bool _disposed = false;

  /// Set by this editor's own delete, so the row it removes does not flash
  /// the "deleted elsewhere" notice before the route pops.
  bool _deletingHere = false;

  /// T-02: read-only because the note no longer exists.
  bool get _gone => widget.deletedElsewhere && !_deletingHere;

  /// OPH-491: the provider container, taken while the editor is mounted.
  ///
  /// `dispose()` flushes the last unsaved edit, and that save used
  /// `ref.read` — which throws once the element is unmounted. The error was
  /// swallowed, so everything typed in the last 1.5 s before leaving a note
  /// was lost everywhere, the replica included. The container outlives the
  /// widget; the save reads through it.
  ProviderContainer? _container;

  /// OPH-492: the replica's copy of a note this `/notes/new` session created.
  /// The route was built with no note, so without this the session never saw
  /// what sync did to its own note — no banner, no adopted merge.
  NoteDetail? _live;

  /// The note as the replica has it: the route's, or the one this session
  /// created.
  NoteDetail? get _note => widget.note ?? _live;

  /// OPH-493: the text the editor last saw, so a listener that fires without
  /// a text change (a tap, an arrow key: a selection move) is not an edit.
  String _seenTitle = '';
  String _seenBody = '';

  /// Set while a remote change is being adopted: that is not the user typing,
  /// and must not be saved back up as if it were (the stale-adopt echo).
  bool _adopting = false;

  /// The close flush retried once after a save that was running (OPH-491).
  bool _closeRetried = false;

  /// The mode on screen: a gone note only reads.
  NoteMode get _mode => _gone ? NoteMode.reading : _doc.mode;

  @override
  void initState() {
    super.initState();
    _noteId = widget.note?.id;
    _isPinned = widget.note?.isPinned ?? false;
    _isArchived = widget.note?.isArchived ?? false;
    _doc = NoteDocument(
      note: widget.note ?? _externalSeed(),
      // D2's real question, asked directly now instead of being inferred from
      // the content format (the OPH-270 finding).
      cameFromOutside: widget.external,
    )..addListener(_onDocChanged);
    // D1 opens a document that came from a file in Reading, which is right
    // when the OS handed it to us. This entry point is "Edit a file…", so it
    // lands on the editor instead — the mode control still offers both.
    if (widget.external) _doc.setMode(NoteMode.source);
    _seenTitle = _doc.title.text;
    _seenBody = _doc.source.text;
    _doc.title.addListener(_markDirty);
    _doc.source.addListener(_markDirty);
    // Round 19 #4: the source field's styling is a device preference, not a
    // property of the note. Read once here (the provider hydrates async, so
    // the `ref.listen` in build() carries any later value in).
    _doc.source.styling = ref.read(noteSourceStylingChoiceProvider);
  }

  /// V7 (OPH-268, finding #2): a change that arrived from another device lands
  /// in this editor instead of sitting under it.
  ///
  /// The document used to be built once in `initState` and never looked at the
  /// replica again, so a pull wrote underneath an open editor and the next
  /// autosave sent the stale text back up. Now: a CLEAN editor adopts the new
  /// content in place (and its base advances with it); a DIRTY editor keeps
  /// what the user is typing — the push-time three-way merge is what reconciles
  /// those two, and it can only do that if the text still exists.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _container ??= ProviderScope.containerOf(context, listen: false);
  }

  @override
  void didUpdateWidget(covariant _NoteEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.deletedElsewhere && !oldWidget.deletedElsewhere) {
      // Nothing is sent after a note that is gone: an update would name a
      // row the server has tombstoned.
      _debounce?.cancel();
      _dirty = false;
    }
    _onIncoming(oldWidget.note, widget.note);
  }

  /// OPH-490: the person chose the server's text. Unsaved typing goes with
  /// that choice — its autosave would carry the server's revision as its
  /// base and quietly put the refused text back.
  void _takeServerCopy(NoteDetail server) {
    if (_disposed) return;
    _debounce?.cancel();
    _dirty = false;
    // Adopted even while a save is running: that save holds the refused
    // text, and the person just chose the other one.
    _adopting = true;
    try {
      _doc.adoptRemote(server);
    } finally {
      _adopting = false;
    }
    _seenTitle = _doc.title.text;
    _seenBody = _doc.source.text;
    _setSaveState(_SaveState.saved);
  }

  void _onIncoming(NoteDetail? previous, NoteDetail? incoming) {
    if (incoming == null || widget.external) return;
    if (incoming.revision == previous?.revision) return;
    if (_dirty || _saving) return;
    _adopting = true;
    try {
      _doc.adoptRemote(incoming);
    } finally {
      _adopting = false;
    }
    _seenTitle = _doc.title.text;
    _seenBody = _doc.source.text;
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    // Flush a pending save without awaiting (screen is going away) — but never
    // for an external document: leaving is not consent to write (W2).
    if (_dirty && !widget.external && !_gone) unawaited(_save());
    _doc
      ..removeListener(_onDocChanged)
      ..title.removeListener(_markDirty)
      ..source.removeListener(_markDirty)
      ..dispose();
    super.dispose();
  }

  void _onDocChanged() {
    if (!_disposed && mounted) setState(() {});
  }

  void _setSaveState(_SaveState next) {
    if (_disposed || !mounted) return;
    setState(() => _saveState = next);
  }

  /// The document the external session opened, as a markdown-canonical note
  /// the editor already knows how to hold. Null for an ordinary new note.
  NoteDetail? _externalSeed() {
    if (!widget.external) return null;
    final session = ref.read(externalSessionProvider);
    if (session == null) return null;
    return NoteDetail(
      id: '',
      workspaceId: '',
      title: session.document.name,
      snippet: '',
      isPinned: false,
      isArchived: false,
      revision: 0,
      contentMarkdown: session.document.markdown,
    );
  }

  /// W3/W4 in one place: the saver exists only when the OS allows the write
  /// AND the bytes survive the round trip.
  ExternalSaver? get _externalSaver {
    final session = ref.watch(externalSessionProvider);
    return session == null ? null : saverFor(session);
  }

  /// The deliberate write (W2). Autosave never reaches this.
  Future<void> _saveExternal() async {
    final saved = await saveExternal(context, ref, _doc.markdown);
    if (!mounted) return;
    if (saved) {
      setState(() => _dirty = false);
      return;
    }
    // The conflict sheet's "reload" leg replaces the document under us, so the
    // editor has to take the new text rather than keep showing ours.
    final session = ref.read(externalSessionProvider);
    if (session != null && session.document.markdown != _doc.source.text) {
      setState(() {
        _doc.source.text = session.document.markdown;
        _dirty = false;
      });
    }
  }

  /// W4's other half, and the answer for a file we may not write: keep it here
  /// instead. Always available, because it never touches the file.
  Future<void> _saveExternalAsNote() async {
    final messenger = ScaffoldMessenger.of(context);
    final workspaceId = await ref.read(activeWorkspaceIdProvider.future);
    if (workspaceId == null || !mounted) return;
    await ref
        .read(noteStoreProvider)
        .create(workspaceId, _doc.bodyFor(_titleText), imported: true);
    if (!mounted) return;
    setState(() => _dirty = false);
    messenger.showSnackBar(SnackBar(content: Text('note.extSavedAsNote'.tr())));
  }

  void _markDirty() {
    if (_gone || _adopting) return;
    // OPH-493: a listener fires on a selection move too. Only a change of
    // text is an edit; every extra autosave was another push, and with a
    // stale base another chance to be refused.
    if (_doc.title.text == _seenTitle && _doc.source.text == _seenBody) return;
    _seenTitle = _doc.title.text;
    _seenBody = _doc.source.text;
    _dirty = true;
    // W2: autosave belongs to AllisWell's own notes. An external file — and
    // the note it would otherwise be silently imported as — changes only on a
    // deliberate action, so the timer is not started at all.
    if (widget.external) {
      if (!_disposed && mounted) setState(() {});
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(_autosaveDelay, _save);
  }

  /// Media uploads need a target id: force-create a brand-new note first
  /// (the editor autosaves anyway — this just does it NOW). OPH-156.
  Future<({String noteId, String workspaceId})?> _ensureNote() async {
    final workspaceId = await ref.read(activeWorkspaceIdProvider.future);
    if (workspaceId == null) return null;
    if (_noteId == null) {
      _dirty = true; // _save() is a no-op unless something is dirty
      await _save();
    }
    final id = _noteId;
    if (id == null) return null;
    return (noteId: id, workspaceId: workspaceId);
  }

  String get _titleText => _doc.title.text.trim().isEmpty
      ? 'note.untitled'.tr()
      : _doc.title.text.trim();

  Future<void> _save() async {
    if (_saving || !_dirty || _gone) return;
    _saving = true;
    _dirty = false;
    _setSaveState(_SaveState.saving);
    try {
      // OPH-491: through the container, never `ref` — this also runs from
      // `dispose()`, after the element is gone.
      final container =
          _container ?? ProviderScope.containerOf(context, listen: false);
      final store = container.read(noteStoreProvider);
      final body = _doc.bodyFor(_titleText);
      if (_noteId == null) {
        final workspaceId = await container.read(
          activeWorkspaceIdProvider.future,
        );
        if (workspaceId == null) return;
        _noteId = await store.create(workspaceId, body);
      } else {
        await store.update(_noteId!, body);
      }
      _setSaveState(_SaveState.saved);
    } on Object {
      _dirty = true; // keep the changes marked; the next edit retries
      // The retry behaviour is unchanged — what changes is that the reader can
      // SEE it did not land.
      _setSaveState(_SaveState.failed);
    } finally {
      _saving = false;
      // OPH-491: typing that landed while this save ran, with the editor
      // closed meanwhile — the close flush returned early (a save was
      // running), so this is its last chance.
      if (_disposed && _dirty && !_closeRetried && !widget.external && !_gone) {
        _closeRetried = true; // once: a save that keeps failing must not loop
        unawaited(_save());
      }
    }
  }

  Future<void> _togglePin() async {
    // Pinning needs a persisted note — force the first save if necessary.
    if (_noteId == null) {
      _dirty = true;
      await _save();
      if (_noteId == null) return;
    }
    final next = !_isPinned;
    setState(() => _isPinned = next);
    await ref.read(noteStoreProvider).update(_noteId!, {'isPinned': next});
  }

  Future<void> _toggleArchived() async {
    if (_noteId == null) {
      _dirty = true;
      await _save();
      if (_noteId == null) return;
    }
    final next = !_isArchived;
    setState(() => _isArchived = next);
    await ref.read(noteStoreProvider).update(_noteId!, {'isArchived': next});
  }

  Future<void> _delete() async {
    final id = _noteId;
    // The app-bar trash and the overflow's "Delete note"
    // share this one confirmation — destructive action in the error role.
    final confirmed = await awConfirmDelete(
      context,
      title: 'note.deleteTitle'.tr(),
      body: 'note.deleteBody'.tr(),
      confirmKey: const Key('note-delete-confirm'),
    );
    if (!confirmed || !mounted) return;
    _debounce?.cancel();
    _dirty = false;
    _deletingHere = true;
    if (id != null) {
      await ref.read(noteStoreProvider).delete(id);
    }
    if (!mounted) return;
    // Pop back to wherever we came from — the project Overview when opened via
    // /edit-note (OPH-109), or the notes list when opened from there. Fall back
    // to the Notes tab if this is somehow the only page.
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/notes');
    }
  }

  /// The deleted notice's way out: back where the note was opened from, or
  /// the notes list when it was the only page (a cold-started link).
  void _closeGone() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/notes');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Listen rather than watch-and-assign: the setter calls `notifyListeners`,
    // and doing that inside build() is the "markNeedsBuild during build" crash.
    ref.listen<MdSyntaxStyling>(
      noteSourceStylingChoiceProvider,
      (_, next) => _doc.source.styling = next,
    );
    // OPH-492: once this `/notes/new` session has created its note, it
    // follows the replica's copy like a `/notes/:id` editor does — the
    // banner for a refusal, the adopted body for a merge.
    final createdHere = _noteId;
    if (widget.note == null && !widget.external && createdHere != null) {
      ref.listen<AsyncValue<NoteDetail>>(noteDetailProvider(createdHere), (
        _,
        next,
      ) {
        final incoming = next.value;
        if (incoming == null || _disposed) return;
        final previous = _live;
        setState(() => _live = incoming);
        _onIncoming(previous, incoming);
      });
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.external ? 'note.extTitle'.tr() : 'note.detailTitle'.tr(),
        ),
        actions: [
          // W3/W4: built ONLY when a saver exists. `saverFor` returns one only
          // from the writable arm of a sealed type, so on a read-only file —
          // or a non-UTF-8 one — there is nothing to bind this to and it does
          // not exist. A disabled button would be the dead affordance §22
          // forbids; the band says why instead.
          if (widget.external) ...[
            if (_externalSaver != null)
              IconButton(
                key: const Key('external-save'),
                tooltip: 'note.extSave'.tr(),
                icon: const Icon(Icons.save_outlined),
                onPressed: _saveExternal,
              ),
            IconButton(
              key: const Key('external-save-as-note'),
              tooltip: 'note.extSaveAsNote'.tr(),
              icon: const Icon(Icons.note_add_outlined),
              onPressed: _saveExternalAsNote,
            ),
          ] else if (!_gone) ...[
            IconButton(
              tooltip: _isPinned ? 'note.unpin'.tr() : 'note.pin'.tr(),
              icon: Icon(
                _isPinned ? Icons.star : Icons.star_border,
                color: _isPinned ? context.awTokens.warning : null,
              ),
              onPressed: _togglePin,
            ),
            IconButton(
              tooltip: _isArchived
                  ? 'note.unarchive'.tr()
                  : 'note.archive'.tr(),
              icon: Icon(
                _isArchived ? Icons.unarchive_outlined : Icons.archive_outlined,
              ),
              onPressed: _toggleArchived,
            ),
            IconButton(
              tooltip: 'note.deleteTooltip'.tr(),
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
          ],
          // OPH-201: an overflow rather than a sixth icon — this app bar is
          // already at the phone's limit. The mode control took the preview
          // button's place (OPH-248), so the count did not grow.
          //
          // Hidden for an external document: pin, archive, delete and quick
          // access all name a NOTE by id, and this one has none until the user
          // saves it as one.
          if (!widget.external)
            AwPopupMenuButton<String>(
              key: const Key('note-quick-menu'),
              tooltip: 'note.actions'.tr(),
              onSelected: (value) {
                if (noteExportMenuValues[value] case final format?) {
                  unawaited(
                    exportNote(
                      context,
                      ref,
                      format: format,
                      title: _titleText,
                      markdown: _doc.markdown,
                      updatedAt: _note?.updatedAt,
                    ),
                  );
                  return;
                }
                if (value == 'versions') {
                  if (_noteId case final id?) {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => NoteVersionsScreen(noteId: id),
                      ),
                    );
                  }
                  return;
                }
                if (value == 'delete') {
                  unawaited(_delete());
                  return;
                }
                if (_noteId case final id?) {
                  toggleQuickAccess(
                    context,
                    ref,
                    kind: QuickKind.note,
                    targetId: id,
                    suggestedTitle: _doc.title.text,
                  );
                }
              },
              itemBuilder: (context) => [
                ...noteExportMenuItems(
                  pdfKey: const Key('note-export-pdf'),
                  mdKey: const Key('note-export-md'),
                  docxKey: const Key('note-export-docx'),
                ),
                // A gone note keeps only export: the way to take the text
                // somewhere else. Versions, quick access and delete name a
                // note that no longer exists.
                if (_noteId != null && !_gone)
                  PopupMenuItem(
                    key: const Key('note-versions'),
                    value: 'versions',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history),
                      title: Text('versions.title'.tr()),
                    ),
                  ),
                if (_noteId case final id? when !_gone)
                  quickAccessMenuItem(
                    value: 'quick',
                    isSaved: isInQuickAccess(ref, QuickKind.note, id),
                  ),
                // Last, behind a divider: the one destructive entry stays
                // away from the everyday ones and always asks first.
                if (_noteId != null && !_gone) ...[
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    key: const Key('note-delete'),
                    value: 'delete',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.delete_outline,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      title: Text(
                        'note.deleteTooltip'.tr(),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
      body: NoteDropTarget(
        onFiles: _uploadDropped,
        child: Column(
          children: [
            // W1: above everything, so it is present in Reading, Live and
            // Source alike — "which file am I changing" stops being a nicety
            // the moment editing is possible.
            if (widget.external) ExternalDocBand(dirty: _dirty),
            // V3: the conflict lives ON the note, where the user's attention
            // already is — not in a sibling note they have to go find.
            if (!widget.external && _note?.conflictVersionId != null)
              NoteConflictBanner(
                noteId: _noteId!,
                conflictVersionId: _note!.conflictVersionId!,
                onTookServerCopy: _takeServerCopy,
              ),
            if (_gone) _DeletedNotice(onClose: _closeGone),
            if (!_gone)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: NoteModeControl(
                        modes: _doc.availableModes,
                        active: _doc.mode,
                        onChanged: _doc.setMode,
                      ),
                    ),
                    _SaveIndicator(state: _saveState),
                  ],
                ),
              ),
            // The bar that used to be Quill's, in the same place (OPH-274).
            // Reading has no toolbar (D4), so it is mounted with the editor.
            if (_mode == NoteMode.source)
              MdEditorToolbar(
                controller: _doc.source,
                onApplied: _markDirty,
                trailing: NoteMediaButtons(
                  document: _doc,
                  ensureNote: _ensureNote,
                ),
              ),
            // In-flight/failed media uploads for THIS note (F2: visible state).
            for (final job
                in ref
                    .watch(uploadsProvider)
                    .where(
                      (j) => j.targetType == 'note' && j.targetId == _noteId,
                    ))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: UploadRowTile(job: job),
              ),
            // Apple-Notes style: the title is the document's fixed first block —
            // an H1 the note content flows under (feedback round 1). Content is
            // width-capped for a readable measure on wide screens, EXCEPT in the
            // split view, which wants the whole window.
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: _mode == NoteMode.source ? 1400 : 760,
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                        child: TextField(
                          key: const Key('note-title'),
                          controller: _doc.title,
                          maxLines: null,
                          readOnly: _mode == NoteMode.reading,
                          decoration: InputDecoration(
                            hintText: 'note.titleHint'.tr(),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 6,
                            ),
                          ),
                          style: theme.textTheme.headlineMedium,
                        ),
                      ),
                      Expanded(child: _body()),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A file dropped onto the editor: upload it to THIS note, then let the
  /// document decide where it lands (Live gets an embed, Source gets markdown).
  ///
  /// Same three steps the insert buttons take — ensure the note exists so the
  /// upload has a target, upload, insert — because a drop is a different door
  /// to the same room, not a different feature.
  Future<void> _uploadDropped(List<PickedUpload> picks) async {
    if (picks.isEmpty || _gone) return;
    final target = await _ensureNote();
    if (target == null) return;

    for (final pick in picks) {
      final fileId = await ref
          .read(uploadsProvider.notifier)
          .start(
            workspaceId: target.workspaceId,
            targetType: 'note',
            targetId: target.noteId,
            source: pick,
          );
      if (fileId == null) continue; // the upload strip shows the failure
      // Every dropped file leaves a mark in the document now (ADR-0033) — an
      // image embeds, anything else becomes a link the reading view opens.
      _doc.insertFile(
        fileId: fileId,
        name: pick.name,
        mime: pick.mime ?? mimeForName(pick.name),
      );
      _markDirty();
    }
  }

  /// A pasted image (D20's other half, OPH-274).
  ///
  /// Same road as the toolbar's insert button and a dropped file: upload to
  /// THIS note, then write the `alliswell://file/{id}` reference. Returning
  /// the markdown rather than inserting it is what keeps the paste a single
  /// undo — `SourceMode` assigns the whole new text once, and an insert of our
  /// own here would make it two.
  Future<String?> _pasteImage(Uint8List bytes, String? name) async {
    final target = await _ensureNote();
    if (target == null) return null;
    final fileName = name ?? 'pano.png';
    final fileId = await ref
        .read(uploadsProvider.notifier)
        .start(
          workspaceId: target.workspaceId,
          targetType: 'note',
          targetId: target.noteId,
          source: PickedUpload.fromBytes(name: fileName, bytes: bytes),
        );
    // A failed upload is already visible in the upload strip (F2); returning
    // null lets the paste fall back to the clipboard's text instead of
    // writing a reference to a file that does not exist.
    if (fileId == null) return null;
    return '![$fileName](alliswell://file/$fileId)';
  }

  /// A tap on a link in the rendered document.
  ///
  /// Wired in OPH-274, and not a nicety: markdown became the only way a file
  /// reaches a note, so a non-image attachment is now written as
  /// `[name](alliswell://file/{id})` instead of the Quill embed it used to
  /// get. Without a handler that link would LOOK tappable and do nothing —
  /// §22's dead affordance, introduced by the very change that was supposed to
  /// stop hiding attachments.
  ///
  /// In-app schemes route (ADR-0016, `awRouteForUri`); everything the
  /// allowlist let through goes to the OS.
  void _openLink(Uri uri) {
    final route = awRouteForUri(uri);
    if (route != null) {
      GoRouter.of(context).push(route);
      return;
    }
    unawaited(ref.read(urlLauncherProvider)(uri));
  }

  Widget _body() => switch (_mode) {
    // D4: Reading is never editable-looking — no caret, no placeholder, no
    // toolbar. (Tappable task-list checkboxes that write back are OPH-249's,
    // and they need the source map this renderer already carries.)
    // D13/D14/D16 live in ReadingMode: the outline, folding and `#anchor`
    // jumps all need the same block index, so they share one owner.
    NoteMode.reading => ReadingMode(
      markdown: _doc.markdown,
      onOpenLink: _openLink,
      onTapImage: (gallery) => awOpenMarkdownGallery(context, gallery),
    ),
    NoteMode.source => SourceMode(
      controller: _doc.source,
      onChanged: _markDirty,
      onPasteImage: _pasteImage,
    ),
  };
}

/// T-02: the note was deleted on another device while it was open here.
///
/// The conflict banner's role pair (tertiaryContainer / onTertiaryContainer,
/// both measured in `contrast.py`): it is news about the note, not an error.
class _DeletedNotice extends StatelessWidget {
  const _DeletedNotice({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onTertiaryContainer;
    return Material(
      key: const Key('note-deleted-banner'),
      color: theme.colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AwSpace.x4,
          AwSpace.x2,
          AwSpace.x2,
          AwSpace.x2,
        ),
        child: Row(
          children: [
            Icon(Icons.delete_outline, size: 20, color: ink),
            const SizedBox(width: AwSpace.x2),
            Expanded(
              child: Text(
                'note.deletedNotice'.tr(),
                style: theme.textTheme.bodyMedium?.copyWith(color: ink),
              ),
            ),
            const SizedBox(width: AwSpace.x2),
            TextButton(
              key: const Key('note-deleted-close'),
              style: TextButton.styleFrom(foregroundColor: ink),
              onPressed: onClose,
              child: Text('common.close'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}

enum _SaveState { idle, saving, saved, failed }

/// Small, non-blocking, and silent when there is nothing to say.
class _SaveIndicator extends StatelessWidget {
  const _SaveIndicator({required this.state});

  final _SaveState state;

  @override
  Widget build(BuildContext context) {
    if (state == _SaveState.idle) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final failed = state == _SaveState.failed;

    return Padding(
      key: const Key('note-save-state'),
      padding: const EdgeInsets.only(left: AwSpace.x2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            switch (state) {
              _SaveState.saving => Icons.sync,
              _SaveState.saved => Icons.cloud_done_outlined,
              _ => Icons.cloud_off_outlined,
            },
            size: 16,
            color: failed ? scheme.error : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: AwSpace.x1),
          Text(
            switch (state) {
              _SaveState.saving => 'note.saving'.tr(),
              _SaveState.saved => 'note.saved'.tr(),
              _ => 'note.saveFailed'.tr(),
            },
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: failed ? scheme.error : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
