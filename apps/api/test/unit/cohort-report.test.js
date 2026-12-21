import { describe, it, expect } from 'vitest';

import { run, USAGE } from '../../src/cli/cohort-report.js';
import { cohortWeeks, disclose, isObservable, personFacts } from '../../src/db/cohort-report.js';

const MIN = 60 * 1000;
const HOUR = 60 * MIN;
const DAY = 24 * HOUR;
const at = (iso) => Date.parse(iso);

/** A Monday morning. */
const SIGNUP = at('2001-01-08T09:00:00Z');
const facts = ({ items = [], core = items, deletionScheduledAt = null, graceDays = 3 } = {}) =>
  personFacts({
    signedUpAt: SIGNUP,
    items: items.map((ms) => SIGNUP + ms),
    core: core.map((ms) => SIGNUP + ms),
    deletionScheduledAt: deletionScheduledAt == null ? null : SIGNUP + deletionScheduledAt,
    graceDays,
  });

describe('cohort weeks', () => {
  it('start on Monday 00:00 UTC, newest last, the running week included', () => {
    const wednesday = at('2001-03-14T12:00:00Z');
    expect(cohortWeeks(wednesday, 3).map((ms) => new Date(ms).toISOString())).toEqual([
      '2001-02-26T00:00:00.000Z',
      '2001-03-05T00:00:00.000Z',
      '2001-03-12T00:00:00.000Z',
    ]);
  });

  it('put Sunday 23:59:59.999 in the old week and Monday 00:00 in the new one', () => {
    expect(cohortWeeks(at('2001-03-11T23:59:59.999Z'), 1)).toEqual([at('2001-03-05T00:00:00Z')]);
    expect(cohortWeeks(at('2001-03-12T00:00:00.000Z'), 1)).toEqual([at('2001-03-12T00:00:00Z')]);
  });
});

describe('what one person did', () => {
  it('nothing at all is nothing everywhere', () => {
    expect(Object.values(facts()).every((v) => v === false)).toBe(true);
  });

  it('the first item within 10 minutes: exactly 10 counts, a millisecond later does not', () => {
    expect(facts({ items: [10 * MIN] }).firstItem10m).toBe(true);
    expect(facts({ items: [10 * MIN + 1] }).firstItem10m).toBe(false);
  });

  it('two items within 24 hours: exactly 24 h counts, a millisecond later does not', () => {
    expect(facts({ items: [HOUR, 24 * HOUR] }).twoItems24h).toBe(true);
    expect(facts({ items: [HOUR, 24 * HOUR + 1] }).twoItems24h).toBe(false);
    expect(facts({ items: [HOUR] }).twoItems24h).toBe(false);
  });

  it('week N runs from sign-up + 7(N-1) days up to, not including, + 7N days', () => {
    const weeks = (ms) => {
      const f = facts({ core: [ms] });
      return [f.activeWeek1, f.activeWeek2, f.activeWeek4];
    };
    expect(weeks(0)).toEqual([true, false, false]);
    expect(weeks(7 * DAY - 1)).toEqual([true, false, false]);
    expect(weeks(7 * DAY)).toEqual([false, true, false]);
    expect(weeks(14 * DAY)).toEqual([false, false, false]);
    expect(weeks(21 * DAY)).toEqual([false, false, true]);
    expect(weeks(28 * DAY)).toEqual([false, false, false]);
  });

  it('came back: three whole UTC days with no core action, then one, inside 28 days', () => {
    // Signed up on Monday. Thursday leaves two quiet days, Friday three.
    expect(facts({ core: [3 * DAY] }).cameBack).toBe(false);
    expect(facts({ core: [4 * DAY] }).cameBack).toBe(true);
    // Friday 00:30 is Friday, though only 87.5 hours have passed.
    expect(facts({ core: [4 * DAY - 8.5 * HOUR] }).cameBack).toBe(true);
    expect(facts({ core: [2 * DAY, 4 * DAY, 7 * DAY] }).cameBack).toBe(false);
    expect(facts({ core: [28 * DAY] }).cameBack).toBe(false);
  });

  it('a deletion counts when it was ASKED for within 30 days, not when it falls due', () => {
    expect(facts({ deletionScheduledAt: 33 * DAY }).deletionPending).toBe(true);
    expect(facts({ deletionScheduledAt: 33 * DAY + 1 }).deletionPending).toBe(false);
    expect(facts({ deletionScheduledAt: 31 * DAY, graceDays: 0 }).deletionPending).toBe(false);
  });
});

describe('a period that is not over', () => {
  const week = at('2001-01-08T00:00:00Z');
  const end = week + 7 * DAY;
  it('is unknown until the last person of the week has lived through it', () => {
    const seen = (key, now) => isObservable(key, week, { now, graceDays: 3 });
    expect(seen('size', end - 1)).toBe(false);
    expect(seen('size', end)).toBe(true);
    expect(seen('twoItems24h', end + DAY - 1)).toBe(false);
    expect(seen('twoItems24h', end + DAY)).toBe(true);
    expect(seen('activeWeek1', end + 7 * DAY - 1)).toBe(false);
    expect(seen('activeWeek4', end + 28 * DAY)).toBe(true);
    expect(seen('cameBack', end + 28 * DAY - 1)).toBe(false);
  });

  it('a pending deletion is unknown again once every such account is purged', () => {
    const seen = (now) => isObservable('deletionPending', week, { now, graceDays: 3 });
    expect(seen(end)).toBe(true);
    expect(seen(end + 33 * DAY - 1)).toBe(true);
    expect(seen(end + 33 * DAY)).toBe(false);
  });
});

describe('small groups stay hidden', () => {
  const shown = (size, counts) =>
    Object.fromEntries(Object.entries(disclose(size, counts)).map(([k, c]) => [k, c.shown]));

  it('prints 0 and 5, never 1 to 4, and an unknown as a dash', () => {
    expect(
      shown(40, {
        firstItem10m: 0,
        twoItems24h: 1,
        activeWeek1: 4,
        activeWeek2: 5,
        activeWeek4: null,
      }),
    ).toEqual({
      size: '40',
      firstItem10m: '0',
      twoItems24h: '<5',
      activeWeek1: '<5',
      activeWeek2: '5 (13%)',
      activeWeek4: '—',
    });
  });

  it('a small cohort hides its size and gives no share', () => {
    expect(disclose(3, { activeWeek1: 3, activeWeek2: 0 })).toEqual({
      size: { people: null, share: null, shown: '<5' },
      activeWeek1: { people: null, share: null, shown: '<5' },
      activeWeek2: { people: 0, share: null, shown: '0' },
    });
  });

  it('a 0 stays a 0 beside a small door', () => {
    expect(shown(3, { twoItems24h: 0, app: 1, mcp: 0, import: 0 }).twoItems24h).toBe('0');
  });

  it('a running week is all dashes', () => {
    expect(shown(null, { activeWeek1: null, app: null })).toEqual({
      size: '—',
      activeWeek1: '—',
      app: '—',
    });
  });

  it('does not let size minus a cell name the 1 to 4 people left over', () => {
    expect(shown(20, { activeWeek1: 18 }).activeWeek1).toBe('>15');
    expect(shown(20, { activeWeek1: 15 }).activeWeek1).toBe('15 (75%)');
    expect(shown(20, { activeWeek1: 20 }).activeWeek1).toBe('20 (100%)');
    expect(shown(7, { activeWeek1: 5 }).activeWeek1).toBe('>4');
  });

  it('hides a second cell of a breakdown when only one is small', () => {
    // 20 people, all on a device: 20 - 12 - 5 would say "3 on Android".
    expect(shown(20, { ios: 12, android: 3, web: 5, linux: 0 })).toMatchObject({
      ios: '12 (60%)',
      android: '<5',
      web: '*',
      linux: '0',
    });
    expect(shown(20, { ios: 12, android: 3, web: 2 }).ios).toBe('12 (60%)');
    expect(shown(20, { ios: 17, android: 3 })).toMatchObject({ ios: '>15', android: '<5' });
  });

  it('hides a cell that would pin a small one through what the periods mean', () => {
    // Active in week 4 but not in week 2 = came back: 9 - 5 leaves exactly 4.
    expect(shown(40, { activeWeek2: 5, activeWeek4: 9, cameBack: 4 })).toMatchObject({
      activeWeek2: '5 (13%)',
      activeWeek4: '*',
      cameBack: '<5',
    });
    // Two small doors and eight active people: 4 + 4 is the only way.
    expect(shown(40, { activeWeek1: 8, app: 4, mcp: 4, import: 0 }).activeWeek1).toBe('*');
    // The withheld door is the next smallest, so at most 5: 14 - 5 - 5 leaves exactly 4.
    expect(shown(40, { silencedAlarms: 14, app: 5, mcp: 5, import: 4 })).toMatchObject({
      silencedAlarms: '*',
      app: '*',
      mcp: '5 (13%)',
      import: '<5',
    });
    expect(shown(40, { activeWeek1: 15, app: 6, mcp: 5, import: 4 }).activeWeek1).toBe('*');
    // Nothing is pinned here, so nothing extra is hidden.
    expect(shown(40, { activeWeek2: 9, activeWeek4: 9, cameBack: 4 }).activeWeek4).toBe('9 (23%)');
  });

  it.each(['activeWeek1', 'silencedAlarms'])(
    'no row of %s and two doors fits only one size of a small group',
    (whole) => {
      // Whoever did anything came in through a door, so whole <= app + mcp.
      const pinned = [];
      for (let size = 5; size <= 16; size += 1) {
        const possible = new Map();
        for (let n = 0; n <= size; n += 1)
          for (let app = 0; app <= size; app += 1)
            for (let mcp = Math.max(0, n - app); mcp <= size; mcp += 1) {
              const row = shown(size, { [whole]: n, app, mcp, import: 0 });
              const key = `${row.size}: ${row[whole]} ${row.app} ${row.mcp}`;
              if (!possible.has(key)) possible.set(key, { row, app: new Set(), mcp: new Set() });
              possible.get(key).app.add(app);
              possible.get(key).mcp.add(mcp);
            }
        for (const [key, seen] of possible)
          for (const door of ['app', 'mcp'])
            if (seen.row[door] === '<5' && seen[door].size === 1) pinned.push(`${key} (${door})`);
      }
      expect(pinned).toEqual([]);
    },
  );
});

describe('the command line', () => {
  it.each([
    [['--weeks', '0']],
    [['--weeks', '2.5']],
    [['--weeks', '-3']],
    [['--weeks', '105']],
    [['--weeks', 'all']],
    [['--weeks']],
    [['--csv']],
    [['someone@example.com']],
  ])('refuses %j without touching a database', async (argv) => {
    const err = [];
    const code = await run({
      argv,
      config: {},
      db: null,
      out: () => expect.unreachable(),
      err: (line) => err.push(line),
    });
    expect(code).toBe(2);
    expect(err).toEqual([USAGE]);
  });
});
