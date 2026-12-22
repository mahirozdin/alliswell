/**
 * OPH-507 (ADR-0075) — retention per weekly sign-up cohort, read from the rows
 * the product writes anyway. No column, table or event exists for this report.
 *
 * Three steps, kept apart so each can be tested on its own: read what a chunk
 * of people did (SQL that MySQL and MariaDB both run), reduce each person to
 * yes/no facts and add them up, then hide every group of one to four people.
 */

const MIN_MS = 60 * 1000;
const DAY_MS = 24 * 60 * MIN_MS;
const WEEK_MS = 7 * DAY_MS;
const CHUNK = 500;

/** The first four weeks: the window every retention column lives in. */
const WINDOW_DAYS = 28;
const DELETION_WINDOW_DAYS = 30;
const QUIET_DAYS = 3;

/** Below this many people a cell says only that it is not zero. */
export const SMALLEST_SHOWN = 5;
const MOST_HIDDEN = SMALLEST_SHOWN - 1;

const SURFACES = ['app', 'mcp', 'import'];
const PLATFORMS = ['ios', 'android', 'macos', 'windows', 'linux', 'web'];

/** How long after a cohort's week ends each column is known; the rest: at once. */
const SETTLES_AFTER_MS = {
  firstItem10m: 10 * MIN_MS,
  twoItems24h: DAY_MS,
  activeWeek1: WEEK_MS,
  activeWeek2: 2 * WEEK_MS,
  activeWeek4: 4 * WEEK_MS,
  cameBack: WINDOW_DAYS * DAY_MS,
};

/** Every column but the size, in print order. */
export const METRICS = [
  ...Object.keys(SETTLES_AFTER_MS),
  'silencedAlarms',
  'deletionPending',
  ...SURFACES,
  ...PLATFORMS,
];

/** The Mondays (00:00 UTC, ms) of the last [count] weeks, the running one included. */
export function cohortWeeks(nowMs, count) {
  const now = new Date(nowMs);
  const monday =
    Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()) -
    ((now.getUTCDay() + 6) % 7) * DAY_MS;
  return Array.from({ length: count }, (_, i) => monday - (count - 1 - i) * WEEK_MS);
}

/** Can this column be known yet — and still — for the cohort of [weekMs]? */
export function isObservable(key, weekMs, { now, graceDays }) {
  const end = weekMs + WEEK_MS;
  // A request can be seen until the sweep purges the account, so once every
  // one of them would be gone a 0 would mean nothing.
  if (key === 'deletionPending') {
    return now >= end && now < end + (DELETION_WINDOW_DAYS + graceDays) * DAY_MS;
  }
  return now >= end + (SETTLES_AFTER_MS[key] ?? 0);
}

/**
 * One person as yes/no facts; all times in ms.
 *
 * @param {{ signedUpAt: number, items: number[], core: number[],
 *           deletionScheduledAt: number|null, graceDays: number, now: number }} person
 *   `items`: tasks, repeating tasks and notes they made. `core`: those plus the
 *   tasks they completed.
 */
export function personFacts({ signedUpAt, items, core, deletionScheduledAt, graceDays, now }) {
  const itemsWithin = (ms) => items.filter((t) => t - signedUpAt <= ms).length;
  const activeIn = (week) =>
    core.some((t) => Math.floor((t - signedUpAt) / WEEK_MS) + 1 === week && t >= signedUpAt);

  // Whole UTC days, starting with the day they signed up.
  const days = [
    signedUpAt,
    ...core.filter((t) => t >= signedUpAt && t - signedUpAt < WINDOW_DAYS * DAY_MS),
  ]
    .map((t) => Math.floor(t / DAY_MS))
    .sort((a, b) => a - b);

  return {
    firstItem10m: itemsWithin(10 * MIN_MS) >= 1,
    twoItems24h: itemsWithin(DAY_MS) >= 2,
    activeWeek1: activeIn(1),
    activeWeek2: activeIn(2),
    activeWeek4: activeIn(4),
    cameBack: days.some((day, i) => i > 0 && day - days[i - 1] > QUIET_DAYS),
    // A request that is due is over, whether or not the sweep has run yet.
    deletionPending:
      deletionScheduledAt != null &&
      deletionScheduledAt > now &&
      deletionScheduledAt - graceDays * DAY_MS - signedUpAt <= DELETION_WINDOW_DAYS * DAY_MS,
  };
}

/** What a chunk of people did, as one record per user id. */
async function readPeople(trx, users) {
  const ids = users.map((u) => u.id);
  const people = new Map(
    users.map((u) => [
      u.id,
      {
        signedUpAt: u.created_at.getTime(),
        deletionScheduledAt: u.deletion_scheduled_at?.getTime() ?? null,
        items: [],
        core: [],
        used: new Set(),
      },
    ]),
  );
  /** Rows of [table] belonging to these people and dated inside their window. */
  const inWindow = (table, userColumn, timeColumn) =>
    trx(table)
      .join('users as u', 'u.id', userColumn)
      .whereIn('u.id', ids)
      .whereRaw(`?? < u.created_at + INTERVAL ${WINDOW_DAYS} DAY`, [timeColumn]);
  const made = (row) => {
    people.get(row.user_id).items.push(row.at.getTime());
    people.get(row.user_id).core.push(row.at.getTime());
  };

  const tasks = await inWindow('tasks as t', 't.created_by', 't.created_at')
    .whereNull('t.series_id')
    .whereNull('t.spawned_from_task_id')
    .select('t.created_by as user_id', 't.created_at as at');
  tasks.forEach(made);
  const notes = await inWindow('notes as n', 'n.created_by', 'n.created_at').select(
    'n.created_by as user_id',
    'n.created_at as at',
  );
  notes.forEach(made);

  // A repeating task is one item, however many occurrences the server wrote in
  // its creator's name. An occurrence somebody sent from the app is a task they
  // made and turned Repeat on for later: it dates the item, its series does not.
  const adopted = await inWindow('client_mutations as m', 'm.user_id', 't.created_at')
    .join('tasks as t', 't.id', 'm.entity_id')
    .where({ 'm.entity_type': 'task', 'm.operation': 'create', 'm.status': 'applied' })
    .whereNotNull('t.series_id')
    .distinct(
      'm.user_id as user_id',
      't.id as id',
      't.series_id as series_id',
      't.created_at as at',
    );
  adopted.forEach(made);
  const dated = new Set(adopted.map((row) => row.series_id));
  const series = await inWindow('task_series as s', 's.created_by', 's.created_at').select(
    's.id as id',
    's.created_by as user_id',
    's.created_at as at',
  );
  series.filter((row) => !dated.has(row.id)).forEach(made);

  // Only the latest completion is on record, and the last editor stands for
  // who did it. An imported task keeps the date the other app gave it, which is
  // no visit here.
  const completed = await inWindow('tasks as t', 't.updated_by', 't.completed_at')
    .whereRaw('t.completed_at > t.created_at')
    .select('t.updated_by as user_id', 't.completed_at as at');
  for (const row of completed) people.get(row.user_id).core.push(row.at.getTime());

  const mark = (rows, name) => {
    for (const row of rows) people.get(row.user_id).used.add(name ?? row.name);
  };
  mark(
    await trx('tasks')
      .whereIn('created_by', ids)
      .whereNotNull('alarms_muted_at')
      .whereNull('deleted_at')
      .distinct('created_by as user_id'),
    'silencedAlarms',
  );
  mark(
    await trx('notification_devices')
      .whereIn('user_id', ids)
      .distinct('user_id', 'platform as name'),
  );
  mark(
    await trx('client_mutations')
      .whereIn('user_id', ids)
      .where({ status: 'applied' })
      .distinct('user_id'),
    'app',
  );
  mark(
    await trx('ai_action_log').whereIn('user_id', ids).where({ source: 'mcp' }).distinct('user_id'),
    'mcp',
  );
  // Joined through the membership because the ledger has no index on its author.
  mark(
    await trx('import_ledger as l')
      .join('workspace_members as m', 'm.workspace_id', 'l.workspace_id')
      .whereIn('m.user_id', ids)
      .whereRaw('l.created_by = m.user_id')
      .distinct('m.user_id as user_id'),
    'import',
  );
  mark(
    await trx('notes as n')
      .join('note_versions as v', 'v.note_id', 'n.id')
      .whereIn('n.created_by', ids)
      .where({ 'v.origin': 'import' })
      .distinct('n.created_by as user_id'),
    'import',
  );
  return people.values();
}

/**
 * Exact counts per cohort; `null` where a column is not observable. These are
 * for [disclose] only and must not be printed.
 *
 * @returns {Promise<Array<{ week: number, size: number|null, counts: object }>>}
 */
export async function countCohorts(trx, { now, weeks, graceDays }) {
  const starts = cohortWeeks(now, weeks);
  const totals = new Map(
    starts.map((week) => [
      week,
      { size: 0, ...Object.fromEntries(METRICS.map((key) => [key, 0])) },
    ]),
  );

  const users = await trx('users')
    .where('created_at', '>=', new Date(starts[0]))
    .where('created_at', '<', new Date(starts.at(-1) + WEEK_MS))
    .select('id', 'created_at', 'deletion_scheduled_at');
  for (let i = 0; i < users.length; i += CHUNK) {
    for (const person of await readPeople(trx, users.slice(i, i + CHUNK))) {
      const total = totals.get(cohortWeeks(person.signedUpAt, 1)[0]);
      const facts = personFacts({ ...person, graceDays, now });
      total.size += 1;
      for (const key of METRICS) if (facts[key] || person.used.has(key)) total[key] += 1;
    }
  }

  return starts.map((week) => {
    const known = (key) =>
      isObservable(key, week, { now, graceDays }) ? totals.get(week)[key] : null;
    return {
      week,
      size: known('size'),
      counts: Object.fromEntries(METRICS.map((key) => [key, known(key)])),
    };
  });
}

/**
 * `[whole, parts]`: everybody in `whole` is in at least one of `parts`. Being
 * active in week 4 but not in week 2 IS coming back after a quiet spell, and
 * whatever anybody does, they do through a door. (The REST API is a door the
 * report has no column for; assuming it unused hides a little more.)
 */
const COVERED_BY = [
  ['activeWeek2', ['activeWeek1', 'cameBack']],
  ['activeWeek4', ['activeWeek1', 'cameBack']],
  ['activeWeek4', ['activeWeek2', 'cameBack']],
  ...[...Object.keys(SETTLES_AFTER_MS), 'silencedAlarms'].map((key) => [key, SURFACES]),
];

/**
 * Turns one cohort's exact counts into cells that never show a group of one to
 * four people, nor let another cell of the row give it away:
 *
 * - `few` (`<5`) — the cell itself is that small;
 * - `most` (`>N`) — the REST of the cohort is: size minus cell would name it;
 * - `withheld` (`*`) — big enough, but it would let one of those groups be
 *   worked out.
 *
 * There is deliberately no row that adds the weeks up: a total next to one
 * hidden week is that week.
 */
export function disclose(size, counts) {
  const state = {};
  for (const [key, n] of Object.entries(counts)) {
    if (n == null || size == null) state[key] = 'open';
    else if (n === 0) state[key] = 'exact';
    else if (n < SMALLEST_SHOWN) state[key] = 'few';
    // Of six people `>4` can only be five, which names the one left over; and
    // were five alone withheld, the `*` would say so.
    else if (size === SMALLEST_SHOWN + 1) state[key] = 'withheld';
    else if (n < size && size - n < SMALLEST_SHOWN) state[key] = 'most';
    else state[key] = 'exact';
  }

  // A breakdown with a single small cell gives it away to whoever knows the
  // whole, so its next smallest cell goes too. That one is no bigger than the
  // smallest still printed, which is a limit the rules below must reckon with.
  const ceiling = {};
  for (const group of [SURFACES, PLATFORMS]) {
    const some = group.filter((key) => counts[key] > 0 && state[key] !== 'open');
    if (some.filter((key) => state[key] === 'few').length !== 1) continue;
    if (some.some((key) => state[key] === 'most')) continue;
    const [next, shown] = some
      .filter((key) => state[key] === 'exact')
      .sort((a, b) => counts[a] - counts[b]);
    if (!next) continue;
    state[next] = 'withheld';
    if (shown) ceiling[next] = counts[shown] - (group.indexOf(shown) < group.indexOf(next) ? 1 : 0);
  }

  const atMost = (key) =>
    ({
      few: MOST_HIDDEN,
      most: size - 1,
      withheld: ceiling[key] ?? size,
      exact: counts[key],
    })[state[key]] ?? Infinity;
  for (const [whole, parts] of COVERED_BY) {
    if (!(counts[whole] >= SMALLEST_SHOWN) || state[whole] === 'open') continue;
    // Everybody and all but a few go together: were only one of them withheld,
    // the `*` itself would say which it is.
    const least = size - counts[whole] < SMALLEST_SHOWN ? size : counts[whole];
    const others = (part) =>
      parts.filter((key) => key !== part).reduce((sum, key) => sum + atMost(key), 0);
    // `>N` starts at `lowest`. Where the parts allow no more than that either,
    // it is that number; the one below it goes too, or `*` would be the same.
    const lowest = size - MOST_HIDDEN;
    if (
      parts.some((part) => state[part] === 'few' && least - others(part) > 1) ||
      (others() === lowest && counts[whole] >= lowest - 1 && counts[whole] <= lowest)
    ) {
      state[whole] = 'withheld';
    }
  }

  const hidden = (shown) => ({ people: null, share: null, shown });
  const cell = (key) => {
    const n = counts[key];
    if (state[key] === 'open') return hidden('—');
    if (state[key] === 'few') return hidden(`<${SMALLEST_SHOWN}`);
    if (state[key] === 'most')
      return hidden(`>${Math.max(size - SMALLEST_SHOWN, SMALLEST_SHOWN - 1)}`);
    if (state[key] === 'withheld') return hidden('*');
    if (n === 0) return { people: 0, share: size < SMALLEST_SHOWN ? null : 0, shown: '0' };
    return {
      people: n,
      share: Math.round((n / size) * 100) / 100,
      shown: `${n} (${Math.round((n / size) * 100)}%)`,
    };
  };
  const sizeCell = () => {
    if (size == null) return hidden('—');
    if (size > 0 && size < SMALLEST_SHOWN) return hidden(`<${SMALLEST_SHOWN}`);
    return { people: size, share: null, shown: String(size) };
  };
  return {
    size: sizeCell(),
    ...Object.fromEntries(Object.keys(counts).map((key) => [key, cell(key)])),
  };
}

/**
 * The report, ready to print. Runs in one READ ONLY transaction: a consistent
 * picture, and the database itself refuses a write.
 *
 * @param {import('knex').Knex} db
 * @param {{ now: Date, weeks: number, graceDays: number }} options
 */
export async function cohortReport(db, { now, weeks, graceDays }) {
  const cohorts = await db.transaction(
    (trx) => countCohorts(trx, { now: now.getTime(), weeks, graceDays }),
    { readOnly: true },
  );
  return cohorts.map(({ week, size, counts }) => ({
    week: new Date(week).toISOString().slice(0, 10),
    ...disclose(size, counts),
  }));
}
