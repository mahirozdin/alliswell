import { describe, it, expect, beforeEach } from 'vitest';
import { buildTestApp, registerUser } from '../helpers/authed.js';

/**
 * OPH-266 — bulk import/export, issue #3's acceptance test.
 *
 * The assertions that matter: an imported note is indistinguishable from a
 * typed one (domain layer, sync revision, searchable), partial success is
 * reported instead of hidden, an export round-trips through import, and a key
 * from OPH-264 can drive the whole thing.
 */

let app;
let tables;
let owner;

beforeEach(async () => {
  ({ app, tables } = await buildTestApp());
  owner = await registerUser(app, { email: 'bulk@example.com' });
});

const url = (path) => `/api/v1/workspaces/${owner.workspace.id}/${path}`;

async function post(path, payload, headers = owner.headers) {
  return app.inject({ method: 'POST', url: url(path), headers, payload });
}

describe('import: notes', () => {
  it('creates real notes: markdown-canonical, searchable, synced', async () => {
    const res = await post('import/notes', {
      notes: [
        { title: 'Işık faturası', contentMarkdown: '# Ödendi\n\nAğustos ayı' },
        { title: 'İkinci not', contentMarkdown: 'gövde', isPinned: true },
      ],
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().created).toHaveLength(2);
    expect(res.json().errors).toEqual([]);

    const [first] = res.json().created;
    const row = tables.notes.find((n) => n.id === first);
    expect(row.content_format).toBe('markdown');
    // The OPH-261 repair holds for imports too: the search column is derived,
    // so an imported note can actually be found.
    expect(row.plain_text).toContain('Ağustos ayı');
    expect(
      tables.sync_revisions.some((r) => r.entity_id === first && r.entity_type === 'note'),
    ).toBe(true);

    // Found by the same `?q=` a typed note answers to — the proof that
    // "imported" is not a second class of row.
    const found = await app.inject({
      method: 'GET',
      url: `${url('notes')}?q=${encodeURIComponent('Ağustos')}`,
      headers: owner.headers,
    });
    expect(found.json().items.map((n) => n.id)).toContain(first);
  });

  it('reports the item that failed and imports the rest', async () => {
    const res = await post('import/notes', {
      notes: [
        { title: 'Sağlam' },
        { title: 'Ölü projeye', projectId: '01PROJECTGONE0000000000000' },
        { title: 'Sonraki de geçmeli' },
      ],
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    // 2 of 3 landed — and the failure names its index AND its reason, so the
    // caller can fix that one line and retry it alone.
    expect(body.created).toHaveLength(2);
    expect(body.errors).toEqual([
      { index: 1, code: 'NOTE_INVALID_PROJECT', message: expect.any(String) },
    ]);
    expect(tables.notes.filter((n) => n.title === 'Ölü projeye')).toHaveLength(0);
    expect(tables.notes.map((n) => n.title)).toContain('Sonraki de geçmeli');
  });

  it('attaches tags, and a bad tag is the note’s own error', async () => {
    const tag = await app
      .inject({
        method: 'POST',
        url: url('tags'),
        headers: owner.headers,
        payload: { name: 'arşiv' },
      })
      .then((r) => r.json());

    const res = await post('import/notes', {
      notes: [
        { title: 'Etiketli', tagIds: [tag.id] },
        { title: 'Yanlış etiket', tagIds: ['01TAGDOESNOTEXIST000000000'] },
      ],
    });
    const body = res.json();
    expect(tables.note_tags.filter((t) => t.note_id === body.created[0])).toHaveLength(1);
    expect(body.errors[0].index).toBe(1);
    expect(body.errors[0].code).toBe('NOTE_TAG_NOT_FOUND');
  });

  it('refuses a batch bigger than the cap, whole', async () => {
    const res = await post('import/notes', {
      notes: Array.from({ length: 501 }, (_, i) => ({ title: `Not ${i}` })),
    });
    expect(res.statusCode).toBe(400);
    expect(tables.notes).toHaveLength(0);
  });
});

describe('import: tasks', () => {
  it('goes through createTask — alarms and all', async () => {
    const dueAt = new Date(Date.now() + 3600000).toISOString();
    const res = await post('import/tasks', {
      tasks: [
        { title: 'Acil iş', dueAt, isUrgent: true, priority: 'high' },
        { title: 'Sıradan iş' },
      ],
    });
    expect(res.statusCode).toBe(200);
    const [urgent] = res.json().created;

    const row = tables.tasks.find((t) => t.id === urgent);
    expect(row.priority).toBe('high');
    // Urgent + a due time means a real alarm, because the import calls the
    // same domain function every other surface does.
    expect(Boolean(row.requires_acknowledgement)).toBe(true);
    expect(tables.reminders.filter((r) => r.task_id === urgent)).toHaveLength(1);
  });

  it('an unknown project fails only its own row', async () => {
    const res = await post('import/tasks', {
      tasks: [{ title: 'İyi' }, { title: 'Kötü', projectId: '01PROJECTGONE0000000000000' }],
    });
    expect(res.json().created).toHaveLength(1);
    expect(res.json().errors[0].code).toBe('TASK_INVALID_PROJECT');
  });
});

describe('export: notes', () => {
  it('exports the whole note — both canonical fields, links and tags', async () => {
    const project = await app
      .inject({
        method: 'POST',
        url: url('projects'),
        headers: owner.headers,
        payload: { name: 'Ev' },
      })
      .then((r) => r.json());
    const task = await app
      .inject({
        method: 'POST',
        url: url('tasks'),
        headers: owner.headers,
        payload: { title: 'Bağlı görev' },
      })
      .then((r) => r.json());
    const note = await app
      .inject({
        method: 'POST',
        url: url('notes'),
        headers: owner.headers,
        payload: {
          title: 'Tam not',
          contentFormat: 'markdown',
          contentMarkdown: '# Başlık\n\ngövde',
          projectId: project.id,
        },
      })
      .then((r) => r.json());
    await app.inject({
      method: 'POST',
      url: `/api/v1/notes/${note.id}/links`,
      headers: owner.headers,
      payload: { entityType: 'task', entityId: task.id },
    });

    const res = await app.inject({
      method: 'GET',
      url: url('export/notes'),
      headers: owner.headers,
    });
    expect(res.statusCode).toBe(200);
    const exported = res.json().notes.find((n) => n.id === note.id);
    expect(exported.contentFormat).toBe('markdown');
    expect(exported.contentMarkdown).toContain('gövde');
    expect(exported.projectId).toBe(project.id);
    expect(exported.links).toEqual([{ entityType: 'task', entityId: task.id }]);
    expect(res.json().nextCursor).toBeNull();
  });

  it('paginates, and archived notes are part of "everything"', async () => {
    for (let i = 0; i < 3; i += 1) {
      await app.inject({
        method: 'POST',
        url: url('notes'),
        headers: owner.headers,
        payload: { title: `Not ${i}` },
      });
    }
    const archived = await app
      .inject({
        method: 'POST',
        url: url('notes'),
        headers: owner.headers,
        payload: { title: 'Arşivlenmiş' },
      })
      .then((r) => r.json());
    await app.inject({
      method: 'PATCH',
      url: `/api/v1/notes/${archived.id}`,
      headers: owner.headers,
      payload: { isArchived: true },
    });

    const all = await app.inject({
      method: 'GET',
      url: url('export/notes'),
      headers: owner.headers,
    });
    expect(all.json().notes.map((n) => n.title)).toContain('Arşivlenmiş');

    const page = await app.inject({
      method: 'GET',
      url: `${url('export/notes')}?limit=2`,
      headers: owner.headers,
    });
    expect(page.json().notes).toHaveLength(2);
    const next = page.json().nextCursor;
    expect(next).not.toBeNull();
    const rest = await app.inject({
      method: 'GET',
      url: `${url('export/notes')}?limit=2&cursor=${next}`,
      headers: owner.headers,
    });
    const seen = [...page.json().notes, ...rest.json().notes].map((n) => n.id);
    expect(new Set(seen).size).toBe(seen.length); // no row served twice
  });

  it('another workspace’s member gets nothing but a 403', async () => {
    const outsider = await registerUser(app, { email: 'bulk-outsider@example.com' });
    const res = await app.inject({
      method: 'GET',
      url: url('export/notes'),
      headers: outsider.headers,
    });
    expect(res.statusCode).toBe(403);
  });
});

describe('export: tasks (OPH-506)', () => {
  const exportTasks = (qs = '', headers = owner.headers) =>
    app.inject({ method: 'GET', url: `${url('export/tasks')}${qs}`, headers });

  it('an empty workspace exports an empty page', async () => {
    const res = await exportTasks();
    expect(res.statusCode).toBe(200);
    expect(res.json()).toEqual({ tasks: [], nextCursor: null });
  });

  it('exports the whole task — checklist in order, tags, dates, how it repeats', async () => {
    const project = (await post('projects', { name: 'Ev' })).json();
    const tag = (await post('tags', { name: 'fatura' })).json();
    const parent = (await post('tasks', { title: 'Taşınma' })).json();
    const task = (
      await post('tasks', {
        title: 'Işık faturasını öde',
        description: 'satır 1\nsatır 2, "tırnaklı"',
        priority: 'high',
        projectId: project.id,
        parentTaskId: parent.id,
        tagIds: [tag.id],
        dueAt: '2026-12-22T17:00:00+03:00',
        estimatedMinutes: 15,
        isUrgent: true,
      })
    ).json();
    const addItem = (title, sortOrder) =>
      app.inject({
        method: 'POST',
        url: `/api/v1/tasks/${task.id}/checklist`,
        headers: owner.headers,
        payload: { title, sortOrder },
      });
    await addItem('ikinci', 2);
    await addItem('birinci', 1);
    const dropped = (await addItem('silinen', 3)).json();
    await app.inject({
      method: 'DELETE',
      url: `/api/v1/tasks/${task.id}/checklist/${dropped.id}`,
      headers: owner.headers,
    });
    const rule = { freq: 'daily', interval: 90, basis: 'completion' };
    const series = await post('task-series', {
      rule,
      template: { title: 'Işık faturasını öde' },
      anchorAt: '2026-12-22T17:00:00+03:00',
      fromTaskId: task.id,
    });
    expect(series.statusCode).toBe(201);

    const res = await exportTasks();
    expect(res.statusCode).toBe(200);
    const exported = res.json().tasks.find((t) => t.id === task.id);
    expect(exported).toMatchObject({
      title: 'Işık faturasını öde',
      description: 'satır 1\nsatır 2, "tırnaklı"',
      status: 'open',
      priority: 'high',
      projectId: project.id,
      parentTaskId: parent.id,
      tagIds: [tag.id],
      checklist: [
        { title: 'birinci', isDone: false },
        { title: 'ikinci', isDone: false },
      ],
      dueAt: '2026-12-22T14:00:00.000Z',
      estimatedMinutes: 15,
      isUrgent: true,
      completedAt: null,
    });
    expect(exported.repeat).toMatchObject(rule);
    // A plain task: nothing invented for what it does not have.
    expect(res.json().tasks.find((t) => t.id === parent.id)).toMatchObject({
      description: null,
      dueAt: null,
      tagIds: [],
      checklist: [],
      repeat: null,
    });
  });

  it('paginates; done and archived tasks are part of "everything", deleted ones are not', async () => {
    await post('tasks', { title: 'Açık' });
    await post('tasks', { title: 'Bitmiş', status: 'completed' });
    await post('tasks', { title: 'Arşivde', status: 'archived' });
    const gone = (await post('tasks', { title: 'Silinmiş' })).json();
    await app.inject({
      method: 'DELETE',
      url: `/api/v1/tasks/${gone.id}`,
      headers: owner.headers,
    });

    const page = (await exportTasks('?limit=2')).json();
    expect(page.tasks).toHaveLength(2);
    expect(page.nextCursor).not.toBeNull();
    const rest = (await exportTasks(`?limit=2&cursor=${page.nextCursor}`)).json();
    expect(rest.nextCursor).toBeNull();
    const all = [...page.tasks, ...rest.tasks];
    expect(all.map((t) => t.title).sort()).toEqual(['Arşivde', 'Açık', 'Bitmiş'].sort());
    expect(all.find((t) => t.title === 'Bitmiş').completedAt).not.toBeNull();

    const tidy = (await exportTasks('?includeArchived=false')).json();
    expect(tidy.tasks.map((t) => t.title)).not.toContain('Arşivde');
    expect(tidy.tasks).toHaveLength(2);

    expect((await exportTasks('?limit=201')).statusCode).toBe(400);
  });

  it('a deleted project or tag leaves no id behind that nothing can resolve', async () => {
    const project = (await post('projects', { name: 'Silinecek' })).json();
    const kept = (await post('tags', { name: 'kalan' })).json();
    const dropped = (await post('tags', { name: 'giden' })).json();
    await post('tasks', { title: 'Öksüz', projectId: project.id, tagIds: [kept.id, dropped.id] });
    for (const path of [`projects/${project.id}`, `tags/${dropped.id}`]) {
      const res = await app.inject({
        method: 'DELETE',
        url: `/api/v1/${path}`,
        headers: owner.headers,
      });
      expect(res.statusCode).toBe(204);
    }

    const [task] = (await exportTasks()).json().tasks;
    expect(task).toMatchObject({ title: 'Öksüz', projectId: null, tagIds: [kept.id] });
  });

  it('another workspace’s member gets nothing but a 403, no session gets a 401', async () => {
    const outsider = await registerUser(app, { email: 'tasks-outsider@example.com' });
    expect((await exportTasks('', outsider.headers)).statusCode).toBe(403);
    expect((await exportTasks('', {})).statusCode).toBe(401);
  });

  it('feeds straight back into import/tasks', async () => {
    await post('import/tasks', {
      tasks: [{ title: 'Bir', priority: 'low', dueAt: '2026-12-22T14:00:00.000Z' }],
    });
    const [task] = (await exportTasks()).json().tasks;
    const again = await post('import/tasks', {
      tasks: [{ title: task.title, priority: task.priority, dueAt: task.dueAt }],
    });
    expect(again.json().errors).toEqual([]);
    expect((await exportTasks()).json().tasks).toHaveLength(2);
  });
});

describe('the round trip (issue #3’s acceptance test)', () => {
  it('export → import reproduces the notes in a fresh shape', async () => {
    await post('import/notes', {
      notes: [
        { title: 'Bir', contentMarkdown: 'birinci gövde' },
        { title: 'İki', contentMarkdown: 'ikinci gövde', isPinned: true },
      ],
    });

    const exported = await app
      .inject({ method: 'GET', url: url('export/notes'), headers: owner.headers })
      .then((r) => r.json());

    // Feed the export straight back in — the shape a script would keep.
    const reimport = await post('import/notes', {
      notes: exported.notes.map((n) => ({
        title: n.title,
        contentMarkdown: n.contentMarkdown ?? '',
        isPinned: n.isPinned,
      })),
    });
    expect(reimport.json().errors).toEqual([]);
    expect(reimport.json().created).toHaveLength(2);

    const after = await app
      .inject({ method: 'GET', url: url('export/notes'), headers: owner.headers })
      .then((r) => r.json());
    expect(after.notes).toHaveLength(4);
    expect(after.notes.filter((n) => n.title === 'Bir')).toHaveLength(2);
    expect(after.notes.filter((n) => n.isPinned)).toHaveLength(2);
  });

  it('an API key drives the whole thing — that is what keys are for', async () => {
    const key = await app
      .inject({
        method: 'POST',
        url: url('api-keys'),
        headers: owner.headers,
        payload: { name: 'Taşıma script’i' },
      })
      .then((r) => r.json());
    const keyHeaders = { authorization: `Bearer ${key.key}` };

    const imported = await post(
      'import/tasks',
      { tasks: [{ title: 'Script’in taşıdığı iş' }] },
      keyHeaders,
    );
    expect(imported.statusCode).toBe(200);
    expect(imported.json().created).toHaveLength(1);

    const exported = await app.inject({
      method: 'GET',
      url: url('export/notes'),
      headers: keyHeaders,
    });
    expect(exported.statusCode).toBe(200);
  });
});
