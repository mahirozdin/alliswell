#!/usr/bin/env node
/**
 * OPH-507 (ADR-0075) — do the people who sign up here find a use for it?
 *
 * For whoever runs the server, answered from the server's own database: one row
 * per week of sign-ups, groups of people only. It writes nothing and sends
 * nothing anywhere.
 *
 *   docker compose -f docker-compose.selfhost.yml exec api \
 *     node apps/api/src/cli/cohort-report.js [--weeks 12] [--json]
 *
 *   (from a checkout: npm run cohort:report -- --weeks 12)
 */
import { realpathSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import knex from 'knex';

import { loadConfig } from '../config.js';
import { cohortReport } from '../db/cohort-report.js';
import { buildKnexConfig } from '../db/knexconfig.js';

export const USAGE = 'usage: cohort-report [--weeks N] [--json]   (N: 1 to 104, default 12)';

const TABLES = [
  [
    'Did they stay?',
    {
      size: 'signed up',
      firstItem10m: 'item in 10 min',
      twoItems24h: '2 items in 24 h',
      activeWeek1: 'week 1',
      activeWeek2: 'week 2',
      activeWeek4: 'week 4',
      cameBack: 'came back',
      silencedAlarms: 'silenced alarms',
      deletionPending: 'deletion pending',
    },
  ],
  [
    'Where do they use it?',
    {
      app: 'app',
      mcp: 'MCP',
      import: 'import',
      ios: 'iOS',
      android: 'Android',
      macos: 'macOS',
      windows: 'Windows',
      linux: 'Linux',
      web: 'web',
    },
  ],
];

const NOTES = [
  'Weeks start on Monday, 00:00 UTC. Each cell is people, and their share of that week’s sign-ups.',
  'Accounts already purged leave no row: they are missing from every number here, and a past ' +
    'week’s sign-ups shrink when one goes.',
  '— not known: the period is not over for everybody in that week, or (deletion pending) every ' +
    'such account is purged by now.',
  '<5 one to four people. >N all but one to four. * withheld, because it would give such a group ' +
    'away.',
  'item: a task, a repeating task or a note they made. week 1, 2, 4: made an item or completed a ' +
    'task in days 1–7, 8–14, 22–28 after signing up. came back: did so again after three or more ' +
    'whole days without, inside the first 28.',
  'silenced alarms: has a task, not deleted, with its alarms silenced now. deletion pending: ' +
    'asked within 30 days of signing up and still inside the grace period.',
  'app, MCP, import: wrote through it at least once. Platforms: devices signed in now. One person ' +
    'can be in several of both.',
];

function table([title, columns], weeks) {
  const rows = [
    ['week of', ...Object.values(columns)],
    ...weeks.map((row) => [row.week, ...Object.keys(columns).map((key) => row[key].shown)]),
  ];
  const widths = rows[0].map((_, i) => Math.max(...rows.map((row) => row[i].length)));
  return [
    title,
    ...rows.map((row) =>
      row
        .map((text, i) => (i === 0 ? text.padEnd(widths[i]) : text.padStart(widths[i])))
        .join('  '),
    ),
  ];
}

/** @returns {{ weeks: number, json: boolean }|null} null when the usage is wrong */
function options(argv) {
  try {
    const { values } = parseArgs({
      args: argv,
      options: {
        weeks: { type: 'string', default: '12' },
        json: { type: 'boolean', default: false },
      },
    });
    const weeks = /^\d{1,3}$/.test(values.weeks) ? Number(values.weeks) : 0;
    return weeks >= 1 && weeks <= 104 ? { weeks, json: values.json } : null;
  } catch {
    return null;
  }
}

/**
 * @param {{ argv: string[], config?: object, db?: import('knex').Knex, now?: Date,
 *           out?: (line: string) => void, err?: (line: string) => void }} opts
 * @returns {Promise<number>} the exit code
 */
export async function run({
  argv,
  config = loadConfig(),
  db,
  now = new Date(),
  out = (line) => process.stdout.write(`${line}\n`),
  err = (line) => process.stderr.write(`${line}\n`),
}) {
  const wanted = options(argv);
  if (!wanted) {
    err(USAGE);
    return 2;
  }
  const owned = !db;
  const conn = db ?? knex(buildKnexConfig(config));
  try {
    const weeks = await cohortReport(conn, {
      now,
      weeks: wanted.weeks,
      graceDays: config.accountDeletionGraceDays,
    });
    if (wanted.json) {
      out(JSON.stringify({ generatedAt: now.toISOString(), weeks, notes: NOTES }, null, 2));
      return 0;
    }
    for (const section of TABLES) {
      for (const line of table(section, weeks)) out(line);
      out('');
    }
    for (const note of NOTES) out(`- ${note}`);
    return 0;
  } finally {
    if (owned) await conn.destroy();
  }
}

const invoked = process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url);
if (invoked) {
  run({ argv: process.argv.slice(2) }).then(
    (code) => {
      process.exitCode = code;
    },
    (error) => {
      process.stderr.write(`cohort-report failed: ${error.message}\n`);
      process.exitCode = 1;
    },
  );
}
