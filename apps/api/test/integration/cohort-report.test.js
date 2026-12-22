import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import knex from 'knex';

import { run } from '../../src/cli/cohort-report.js';
import { loadConfig } from '../../src/config.js';
import { countCohorts } from '../../src/db/cohort-report.js';
import { purgeAccount } from '../../src/db/accounts.js';
import { buildKnexConfig } from '../../src/db/knexconfig.js';
import { newId } from '../../src/lib/ids.js';

// Needs real MySQL with migrations applied (see integration/ready.test.js).
const enabled = process.env.INTEGRATION === '1';
const prefix = `oph507-${Date.now()}`;

const MIN = 60 * 1000;
const HOUR = 60 * MIN;
const DAY = 24 * HOUR;

// Everything lives in 2001, so no other suite's account falls into a cohort.
const NOW = new Date('2001-03-14T12:00:00Z'); // a Wednesday
const JAN_8 = Date.parse('2001-01-08T09:00:00Z');
const JAN_22 = Date.parse('2001-01-22T09:00:00Z');
const FEB_5 = Date.parse('2001-02-05T09:00:00Z');
const FEB_19 = Date.parse('2001-02-19T09:00:00Z');
const FEB_26 = Date.parse('2001-02-26T09:00:00Z');
const MAR_12 = Date.parse('2001-03-12T00:00:00Z');

/** OPH-507 — the operator's retention report, over a cohort counted by hand. */
describe.runIf(enabled)('integration: cohort report', () => {
  let db;
  let config;
  const userIds = [];

  async function person(signup, { deletionScheduledAt = null } = {}) {
    const id = newId();
    const workspaceId = newId();
    const created_at = new Date(signup);
    await db('users').insert({
      id,
      email: `${prefix}-${id.toLowerCase()}@example.com`,
      display_name: `${prefix} Çağrı`,
      created_at,
      deletion_scheduled_at: deletionScheduledAt && new Date(deletionScheduledAt),
    });
    await db('workspaces').insert({
      id: workspaceId,
      owner_id: id,
      name: prefix,
      slug: `${prefix}-${id.toLowerCase()}`,
    });
    await db('workspace_members').insert({
      id: newId(),
      workspace_id: workspaceId,
      user_id: id,
      role: 'owner',
    });
    userIds.push(id);

    const when = (ms) => new Date(signup + ms);
    const mutation = (entityType, entityId, ms) =>
      db('client_mutations').insert({
        id: newId(),
        workspace_id: workspaceId,
        user_id: id,
        client_id: newId(),
        client_mutation_id: newId(),
        entity_type: entityType,
        entity_id: entityId,
        operation: 'create',
        status: 'applied',
        created_at: when(ms),
      });
    return {
      id,
      async task(ms, { app = true, completed = null, ...columns } = {}) {
        const taskId = newId();
        await db('tasks').insert({
          id: taskId,
          workspace_id: workspaceId,
          title: `${prefix} gizli başlık`,
          created_by: id,
          updated_by: id,
          created_at: when(ms),
          ...(completed == null ? {} : { status: 'completed', completed_at: when(completed) }),
          ...columns,
        });
        if (app) await mutation('task', taskId, ms);
        return taskId;
      },
      async note(ms, { app = true, deleted = false, origin = null } = {}) {
        const noteId = newId();
        await db('notes').insert({
          id: noteId,
          workspace_id: workspaceId,
          title: prefix,
          created_by: id,
          created_at: when(ms),
          deleted_at: deleted ? when(ms + HOUR) : null,
        });
        if (app) await mutation('note', noteId, ms);
        if (!origin) return;
        await db('note_versions').insert({
          id: newId(),
          workspace_id: workspaceId,
          note_id: noteId,
          origin,
          created_by: id,
          content_hash: '0'.repeat(64),
        });
      },
      async series(ms) {
        const seriesId = newId();
        await db('task_series').insert({
          id: seriesId,
          workspace_id: workspaceId,
          rule: '{}',
          template: '{}',
          anchor_at: when(ms),
          created_by: id,
          created_at: when(ms),
        });
        await mutation('task_series', seriesId, ms);
        return seriesId;
      },
      device: (platform) =>
        db('notification_devices').insert({ id: newId(), user_id: id, platform }),
      mcpAction: () =>
        db('ai_action_log').insert({
          id: newId(),
          workspace_id: workspaceId,
          user_id: id,
          source: 'mcp',
          proposal: '{}',
          accepted: true,
        }),
      imported: (entityId) =>
        db('import_ledger').insert({
          id: newId(),
          workspace_id: workspaceId,
          source: 'todoist',
          external_key: entityId.padEnd(64, '0'),
          entity_type: 'task',
          entity_id: entityId,
          created_by: id,
        }),
    };
  }

  /** Twelve people who signed up on Monday 8 January 2001 at 09:00 UTC. */
  async function januaryCohort() {
    // 1–5: an item after 5 minutes, a second one at exactly 24 h, back in week 2.
    for (let i = 1; i <= 5; i += 1) {
      const p = await person(JAN_8);
      await p.task(5 * MIN, {
        completed: 8 * DAY,
        // Three of them silenced an alarm.
        alarms_muted_at: i <= 3 ? new Date(JAN_8 + DAY) : null,
      });
      await p.note(24 * HOUR, { deleted: i === 1 });
      await p.device('ios');
      await p.mcpAction();
      // The only core action of week 4.
      if (i === 1) await p.task(8 * DAY, { completed: 22 * DAY });
    }
    // 6: the same first day, then never again. A second phone is not a second person.
    const six = await person(JAN_8);
    await six.task(5 * MIN);
    await six.note(24 * HOUR);
    await six.device('ios');
    await six.device('ios');
    // 7: exactly 10 minutes, and a second item one millisecond after the 24 h.
    const seven = await person(JAN_8);
    // A silenced task they deleted rings nowhere, so it silences nothing.
    await seven.task(10 * MIN, {
      alarms_muted_at: new Date(JAN_8 + DAY),
      deleted_at: new Date(JAN_8 + 2 * DAY),
    });
    await seven.task(24 * HOUR + 1);
    await seven.device('ios');
    // 8: a millisecond late, then turned Repeat on: still one item, and the
    // year of occurrences the server wrote is nobody's.
    const eight = await person(JAN_8);
    const seriesOfEight = await eight.series(HOUR);
    await eight.task(10 * MIN + 1, { series_id: seriesOfEight, occurrence_date: '2001-01-08' });
    await eight.task(HOUR, { app: false, series_id: seriesOfEight, occurrence_date: '2001-01-09' });
    await eight.device('android');
    // 9: one repeating task in week 2; the sweep's rows in week 4 are not a visit.
    const nine = await person(JAN_8);
    const seriesOfNine = await nine.series(8 * DAY);
    await nine.task(8 * DAY, {
      app: false,
      series_id: seriesOfNine,
      occurrence_date: '2001-01-16',
    });
    await nine.task(22 * DAY, {
      app: false,
      series_id: seriesOfNine,
      occurrence_date: '2001-01-30',
    });
    await nine.device('android');
    // 10: imported a task in week 2 that the other app had finished in week 1.
    const ten = await person(JAN_8);
    await ten.imported(await ten.task(8 * DAY, { app: false, completed: 2 * DAY }));
    // 11: imported a note from a file.
    await (await person(JAN_8)).note(2 * DAY, { app: false, origin: 'import' });
    // 12: signed up and left.
    await person(JAN_8);
  }

  beforeAll(async () => {
    config = loadConfig({ ...process.env, NODE_ENV: 'test' });
    db = knex(buildKnexConfig(config));

    await januaryCohort();
    // 22 January: five people, nobody did anything.
    for (let i = 0; i < 5; i += 1) await person(JAN_22);
    // 5 February: a small cohort, one of three active.
    await (await person(FEB_5)).task(MIN);
    await person(FEB_5);
    await person(FEB_5);
    // 26 February: six people; two asked for deletion and one is already gone.
    const pending = { deletionScheduledAt: NOW.getTime() + DAY };
    await person(FEB_26, pending);
    await person(FEB_26, pending);
    // 19 February: one still has time to change their mind; two are due, and
    // the sweep has not come by yet.
    await person(FEB_19, pending);
    await person(FEB_19, { deletionScheduledAt: NOW.getTime() });
    await person(FEB_19, { deletionScheduledAt: NOW.getTime() - DAY });
    for (let i = 0; i < 4; i += 1) await (await person(FEB_26)).task(MIN);
    const gone = await person(FEB_26);
    await gone.task(MIN);
    await purgeAccount({ db }, gone.id);
    // The running week.
    for (let i = 0; i < 6; i += 1) await (await person(MAR_12)).task(MIN);
  });

  afterAll(async () => {
    if (!db) return;
    await db('workspaces').whereIn('owner_id', userIds).delete();
    await db('users').whereIn('id', userIds).delete();
    await db.destroy();
  });

  async function report(...argv) {
    const out = [];
    const err = [];
    const code = await run({
      argv,
      config,
      db,
      now: NOW,
      out: (line) => out.push(line),
      err: (line) => err.push(line),
    });
    expect(err).toEqual([]);
    expect(code).toBe(0);
    return out.join('\n');
  }
  const shownOf = (week) =>
    Object.fromEntries(
      Object.entries(week)
        .filter(([key]) => key !== 'week')
        .map(([key, cell]) => [key, cell.shown]),
    );

  it('counts the January cohort the way a person counts it by hand', async () => {
    const { weeks } = JSON.parse(await report('--json', '--weeks', '10'));
    expect(weeks.map((w) => w.week)).toEqual([
      '2001-01-08',
      '2001-01-15',
      '2001-01-22',
      '2001-01-29',
      '2001-02-05',
      '2001-02-12',
      '2001-02-19',
      '2001-02-26',
      '2001-03-05',
      '2001-03-12',
    ]);
    expect(shownOf(weeks[0])).toEqual({
      size: '12',
      firstItem10m: '7 (58%)', // 1–7
      twoItems24h: '6 (50%)', // 1–6
      activeWeek1: '>7', // 1–8 and 11: nine, and the other three stay unnamed
      activeWeek2: '7 (58%)', // 1–5 completed, 9 made a repeating task, 10 imported
      activeWeek4: '<5', // 1
      cameBack: '7 (58%)', // 1–5, 9 and 10
      silencedAlarms: '<5', // 1–3
      deletionPending: '—', // every request this old is a purged account
      app: '>7', // 1–9
      mcp: '5 (42%)', // 1–5
      import: '<5', // 10, 11
      ios: '*', // 1–7: printing it would give Android away
      android: '<5', // 8, 9
      macos: '0',
      windows: '0',
      linux: '0',
      web: '0',
    });
    expect(weeks[0].firstItem10m).toEqual({ people: 7, share: 0.58, shown: '7 (58%)' });
  });

  it('has the right number behind every cell it hides', async () => {
    const [january] = await countCohorts(db, { now: NOW.getTime(), weeks: 10, graceDays: 3 });
    expect(january.size).toBe(12);
    expect(january.counts).toEqual({
      firstItem10m: 7,
      twoItems24h: 6,
      activeWeek1: 9,
      activeWeek2: 7,
      activeWeek4: 1,
      cameBack: 7,
      silencedAlarms: 3,
      deletionPending: null,
      app: 9,
      mcp: 5,
      import: 2,
      ios: 7,
      android: 2,
      macos: 0,
      windows: 0,
      linux: 0,
      web: 0,
    });
  });

  it('a deletion that is due is not pending, swept or not', async () => {
    const cohorts = await countCohorts(db, { now: NOW.getTime(), weeks: 10, graceDays: 3 });
    const week = cohorts.find((c) => c.week === Date.parse('2001-02-19T00:00:00Z'));
    expect(week.size).toBe(3);
    expect(week.counts.deletionPending).toBe(1);
  });

  it('tells nobody active, a small cohort, a purged account and an open period apart', async () => {
    const { weeks } = JSON.parse(await report('--json', '--weeks=10'));
    const nobody = shownOf(weeks[2]);
    expect(nobody).toMatchObject({ size: '5', firstItem10m: '0', activeWeek4: '0', app: '0' });

    const small = shownOf(weeks[4]);
    expect(small).toMatchObject({
      size: '<5',
      firstItem10m: '<5',
      twoItems24h: '0',
      activeWeek4: '0', // 12 February + 28 days = 12 March: just over
    });

    const february = shownOf(weeks[7]);
    expect(february).toMatchObject({
      size: '6', // the purged seventh left no row
      firstItem10m: '<5',
      activeWeek1: '<5',
      activeWeek2: '—',
      activeWeek4: '—',
      cameBack: '—',
      deletionPending: '<5',
    });

    expect(new Set(Object.values(shownOf(weeks[9])))).toEqual(new Set(['—']));
  });

  it('prints a table and its notes, and nothing that names a person', async () => {
    const text = await report('--weeks', '10');
    expect(text).toMatch(/2001-01-08 +12 +7 \(58%\) +6 \(50%\) +>7 +7 \(58%\) +<5 +7 \(58%\)/);
    expect(text).toMatch(/already purged leave no row/);
    for (const output of [text, await report('--json', '--weeks', '10')]) {
      expect(output).not.toContain(prefix);
      expect(output).not.toMatch(/@/);
      for (const id of userIds) expect(output).not.toContain(id);
    }
  });

  it('only reads, inside a transaction the server itself holds to reading', async () => {
    const statements = [];
    const listen = (query) => statements.push(query.sql.trim());
    db.on('query', listen);
    await report('--weeks', '10');
    db.removeListener('query', listen);
    expect(statements.some((sql) => /READ ONLY/i.test(sql))).toBe(true);
    expect(
      statements.filter((sql) => !/^(select|set transaction|begin|commit)/i.test(sql)),
    ).toEqual([]);
  });
});
