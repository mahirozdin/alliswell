/**
 * Minimal in-memory stand-in for the knex surface the API routes use, so unit
 * tests run without MySQL (AGENTS.md §5). Supported chain:
 *
 *   db(table)
 *     .where(obj) / .where(col, val) / .where(col, op, val)   op: < <= > >= <> like
 *     .whereNull(col) / .whereNot(col, val) / .whereIn(col, vals)
 *     .where((q) => …)   a grouped clause: inside it where / whereIn / whereNull /
 *                        whereBetween and their orWhere* forms, AND before OR
 *     .orderBy(col, dir) / .limit(n)
 *     → .first() / .select() / .update(patch) / .delete() / .increment(col, n) / .insert(row)
 *
 * plus db.transaction(fn) (no rollback simulation — partial-failure semantics
 * belong in test/integration). Unique indexes are enforced on insert the way
 * mysql2 reports them (ER_DUP_ENTRY + index name in the message).
 */

const UNIQUE_INDEXES = {
  users: [{ name: 'users.uq_users_email', cols: ['email'] }],
  tags: [{ name: 'tags.uq_tags_workspace_slug', cols: ['workspace_id', 'slug'] }],
  workspaces: [{ name: 'workspaces.uq_workspaces_slug', cols: ['slug'] }],
  sync_revisions: [
    { name: 'sync_revisions.uq_workspace_revision', cols: ['workspace_id', 'revision'] },
  ],
  client_mutations: [
    { name: 'client_mutations.uq_client_mutation', cols: ['client_id', 'client_mutation_id'] },
  ],
  calendar_accounts: [
    {
      name: 'calendar_accounts.uq_calendar_accounts_identity',
      cols: ['user_id', 'provider', 'provider_account_id'],
    },
    {
      name: 'calendar_accounts.uq_calendar_accounts_channel',
      cols: ['webhook_channel_id'],
    },
  ],
  calendar_event_links: [
    {
      name: 'calendar_event_links.uq_cel_account_event',
      cols: ['calendar_account_id', 'provider_event_id'],
    },
  ],
  calendar_external_events: [
    {
      name: 'calendar_external_events.uq_cee_account_event',
      cols: ['calendar_account_id', 'provider_event_id'],
    },
  ],
  files: [{ name: 'files.uq_files_storage_key', cols: ['storage_key'] }],
  // OPH-311: the claim. Two sweeps meeting the same reminder — one insert wins.
  reminder_push_log: [
    {
      name: 'reminder_push_log.uq_reminder_push',
      cols: ['reminder_id', 'device_id', 'fire_at'],
    },
  ],
  // NULL columns are skipped below, exactly like MySQL — which is what leaves
  // `kind = 'url'` rows (target_id NULL) deliberately un-deduped (OPH-197).
  quick_links: [
    {
      name: 'quick_links.uq_quick_links_user_target',
      cols: ['workspace_id', 'user_id', 'kind', 'target_id'],
    },
  ],
  // OPH-205: what makes materialization idempotent. Ordinary tasks carry NULL
  // in both columns and are skipped, exactly as MySQL skips them.
  tasks: [
    {
      name: 'tasks.uq_tasks_series_occurrence',
      cols: ['series_id', 'occurrence_date'],
    },
  ],
  // OPH-215: one connection per provider per user+workspace. Soft-deleted rows
  // still occupy the tuple (no deleted_at in the index) — re-adds revive them.
  ai_connections: [
    {
      name: 'ai_connections.uq_ai_connections_user_provider',
      cols: ['workspace_id', 'user_id', 'provider'],
    },
  ],
  // OPH-218: token digests are globally unique; the MCP idempotency ledger.
  oauth_codes: [{ name: 'oauth_codes.uq_oauth_codes_hash', cols: ['code_hash'] }],
  oauth_tokens: [{ name: 'oauth_tokens.uq_oauth_tokens_hash', cols: ['token_hash'] }],
  mcp_mutations: [
    { name: 'mcp_mutations.uq_mcp_mutation', cols: ['workspace_id', 'user_id', 'idempotency_key'] },
  ],
  // OPH-264: one secret is one row, forever — a revoked key's digest keeps
  // occupying the tuple so the same secret can never be re-registered.
  api_keys: [{ name: 'api_keys.uq_api_keys_hash', cols: ['key_hash'] }],
  // OPH-371: re-importing the same export must not duplicate (ADR-0052).
  import_ledger: [
    {
      name: 'import_ledger.uq_import_ledger_key',
      cols: ['workspace_id', 'source', 'external_key'],
    },
  ],
};

const OPS = {
  '<': (a, b) => a < b,
  '<=': (a, b) => a <= b,
  '>': (a, b) => a > b,
  '>=': (a, b) => a >= b,
  '<>': (a, b) => a !== b,
  like: (a, b) => typeof a === 'string' && new RegExp(`^${String(b).replace(/%/g, '.*')}$`).test(a),
};

/** Ordering compares primitives — Dates become their millisecond value. */
const sortValue = (value) => (value instanceof Date ? value.getTime() : value);

export function fakeDb({
  hideUsersFromPrecheck = false,
  extraTables = [],
  // OPH-343: the migration ledger the extension loader reads at boot. Seeded
  // here because the loader reads it inside buildApp, before a test could.
  seedLedger = [],
  ledgerMissing = false,
  failLedgerReads = 0,
} = {}) {
  const tables = {
    // OPH-343: the loader reads the migration ledger when an overlay is absent.
    knex_migrations: [],
    users: [],
    workspaces: [],
    workspace_members: [],
    refresh_tokens: [],
    // OPH-231: linked Google/Apple identities (ADR-0026).
    user_identities: [],
    projects: [],
    tags: [],
    tasks: [],
    task_tags: [],
    checklist_items: [],
    reminders: [],
    notes: [],
    note_tags: [],
    note_links: [],
    sync_revisions: [],
    client_mutations: [],
    notification_devices: [],
    reminder_push_log: [],
    calendar_accounts: [],
    calendar_event_links: [],
    calendar_external_events: [],
    files: [],
    folders: [],
    quick_links: [],
    task_series: [],
    ai_connections: [],
    ai_usage_events: [],
    ai_action_log: [],
    oauth_clients: [],
    oauth_codes: [],
    oauth_tokens: [],
    mcp_mutations: [],
    // OPH-264 — API keys (ADR-0032).
    api_keys: [],
    // OPH-267 — note history (ADR-0031).
    note_versions: [],
    // OPH-283 — the second factor. Present here because sign-in ASKS about it
    // on every login, so a fake database without these tables makes every
    // unit-level login a 500 — which is how this line got written.
    user_totp: [],
    user_totp_recovery_codes: [],
    // OPH-371 — the import ledger (ADR-0052).
    import_ledger: [],
    // OPH-458 — widget tokens (ADR-0070): every sign-out, session revoke and
    // device removal revokes them, so without the table each of those is a 500.
    widget_tokens: [],
  };
  // Extension-owned tables (the EE-002 seam tests, future overlay suites):
  // the fixed list above stays the contract for core code — an unknown-table
  // throw is a real bug signal — but a test may declare extras up front.
  for (const name of extraTables) tables[name] ??= [];
  tables.knex_migrations.push(...seedLedger.map((row, i) => ({ id: i + 1, batch: 1, ...row })));
  let ledgerFailures = failLedgerReads;

  const columnDefaults = {
    users: () => ({ timezone: 'Europe/Istanbul', locale: 'tr-TR' }),
    workspaces: () => ({ color_rgb: '#2563EB', revision: 0 }),
    projects: () => ({
      color_rgb: '#2563EB',
      status: 'active',
      sort_order: 0,
      is_favorite: false,
      description: null,
      icon: null,
      readme_note_id: null,
      revision: 0,
    }),
    tags: () => ({ color_rgb: '#64748B', icon: null, revision: 0 }),
    tasks: () => ({
      status: 'open',
      priority: 'none',
      timezone: 'Europe/Istanbul',
      is_urgent: false,
      requires_acknowledgement: false,
      sort_order: 0,
      calendar_mirror_enabled: false,
      // OPH-178: null = this task's alarms are live.
      alarms_muted_at: null,
      revision: 0,
      project_id: null,
      parent_task_id: null,
      description: null,
      completed_at: null,
      // OPH-205: NULL on every ordinary task — an occurrence fills both.
      series_id: null,
      occurrence_date: null,
      // OPH-375: the completed occurrence an after-completion row was born from.
      spawned_from_task_id: null,
    }),
    task_series: () => ({ timezone: 'Europe/Istanbul', created_by: null, revision: 0 }),
    checklist_items: () => ({ is_done: false, sort_order: 0, revision: 0 }),
    notes: () => ({
      project_id: null,
      created_from_task_id: null,
      content_delta: null,
      content_markdown: null,
      plain_text: null,
      is_pinned: false,
      is_archived: false,
      revision: 0,
    }),
    reminders: () => ({
      timezone: 'Europe/Istanbul',
      alarm_level: 'normal',
      requires_acknowledgement: false,
      status: 'scheduled',
      // OPH-175: 'remind' is the column default; a deadline alarm says so.
      kind: 'remind',
      // OPH-177: snooze rounds, so a re-ring can say which one it is.
      snooze_count: 0,
      revision: 0,
    }),
    client_mutations: () => ({ user_id: null, result_revision: null, error_code: null }),
    notification_devices: () => ({
      push_token: null,
      device_name: null,
      app_version: null,
      locale: null,
      push_provider: null,
      push_endpoint: null,
      push_p256dh: null,
      push_auth: null,
      invalid_at: null,
      last_push_at: null,
    }),
    reminder_push_log: () => ({ result: 'pending', sent_at: null }),
    calendar_external_events: () => ({
      summary: null,
      location: null,
      is_all_day: false,
      is_busy: true,
      html_link: null,
      etag: null,
      provider_updated_at: null,
      revision: 0,
      deleted_at: null,
    }),
    calendar_accounts: () => ({
      encrypted_access_token: null,
      encrypted_refresh_token: null,
      token_expires_at: null,
      sync_token: null,
      external_sync_token: null,
      sync_dirty_at: null,
      webhook_channel_id: null,
      webhook_channel_token_hash: null,
      webhook_resource_id: null,
      webhook_expires_at: null,
      default_calendar_id: null,
      status: 'active',
      last_synced_at: null,
      last_error: null,
    }),
    folders: () => ({ parent_id: null, revision: 0, deleted_at: null }),
    files: () => ({ folder_id: null, deleted_at: null }),
    quick_links: () => ({
      target_id: null,
      url: null,
      emoji: null,
      color_rgb: null,
      sort_order: 0,
      revision: 0,
      deleted_at: null,
    }),
    calendar_event_links: () => ({
      provider_event_uid: null,
      etag: null,
      last_provider_updated_at: null,
      last_local_updated_at: null,
      sync_direction: 'both',
      conflict_status: 'none',
    }),
    ai_connections: () => ({
      auth_mode: 'api_key',
      encrypted_key: null,
      key_last4: null,
      base_url: null,
      default_chat_model: null,
      default_fast_model: null,
      status: 'active',
      last_used_at: null,
      deleted_at: null,
    }),
    ai_usage_events: () => ({
      connection_id: null,
      input_tokens: null,
      output_tokens: null,
      duration_ms: null,
      request_id: null,
    }),
    ai_action_log: () => ({
      request_id: null,
      accepted: null,
      entity_refs: null,
      decided_at: null,
    }),
    oauth_clients: () => ({
      name: null,
      token_endpoint_auth_method: 'none',
      client_secret_hash: null,
      last_used_at: null,
      metadata_url: null,
      metadata_expires_at: null,
    }),
    oauth_codes: () => ({ resource: null, consumed_at: null }),
    oauth_tokens: () => ({ rotated_at: null, revoked_at: null, last_used_at: null }),
    mcp_mutations: () => ({ client_id: null }),
    api_keys: () => ({ expires_at: null, revoked_at: null, last_used_at: null }),
    note_versions: () => ({
      note_revision: 0,
      content_delta: null,
      content_markdown: null,
      content_format: 'delta',
      origin: 'edit',
      client_id: null,
      created_by: null,
    }),
  };

  function assertUnique(name, candidate, rows) {
    for (const index of UNIQUE_INDEXES[name] ?? []) {
      // MySQL unique indexes ignore NULLs — any number of rows may hold one
      // (e.g. accounts without a webhook channel).
      if (index.cols.some((col) => candidate[col] === null || candidate[col] === undefined)) {
        continue;
      }
      // Compared by VALUE, not by identity. `reminder_push_log.uq_reminder_push`
      // (OPH-311) spans a datetime, and two Date objects for the same instant
      // are never `===` — so a strict comparison quietly let through exactly
      // the duplicate the index exists to stop, which is what the due sweep
      // (OPH-315) relies on for idempotency.
      const clash = rows.some((row) =>
        index.cols.every(
          (col) => row[col] !== undefined && sortValue(row[col]) === sortValue(candidate[col]),
        ),
      );
      if (clash) {
        const err = new Error(
          `Duplicate entry '${index.cols.map((c) => candidate[c]).join('-')}' for key '${index.name}'`,
        );
        err.code = 'ER_DUP_ENTRY';
        err.errno = 1062;
        throw err;
      }
    }
  }

  // A predicate on one row for the leaf clauses both the builder and a grouped
  // where accept.
  function clause(condOrCol, opOrVal, maybeVal) {
    if (typeof condOrCol === 'function') return group(condOrCol);
    if (typeof condOrCol === 'object') {
      return (row) => Object.entries(condOrCol).every(([key, val]) => row[key] === val);
    }
    if (maybeVal === undefined) return (row) => row[condOrCol] === opOrVal;
    const op = OPS[opOrVal];
    if (!op) throw new Error(`fakeDb: unsupported operator "${opOrVal}"`);
    // As in SQL, a NULL column never satisfies a comparison.
    return (row) => row[condOrCol] != null && op(row[condOrCol], maybeVal);
  }

  // SQL BETWEEN: inclusive at both ends; a NULL column never matches.
  const between =
    (col, [low, high]) =>
    (row) =>
      row[col] !== null && row[col] !== undefined && row[col] >= low && row[col] <= high;

  // `.where((q) => …)` (OPH-458): knex wraps the callback's clauses in
  // parentheses; inside, an or* clause starts a new OR branch and the rest AND
  // onto the current one, which is SQL's precedence. An empty group matches
  // every row, as knex drops an empty bracket. Only the clauses below are
  // supported: anything else is a TypeError rather than a silent match-all.
  function group(build) {
    const branches = [];
    const add = (predicate, or) => {
      if (or || branches.length === 0) branches.push([predicate]);
      else branches[branches.length - 1].push(predicate);
    };
    const q = {
      where: (...args) => (add(clause(...args), false), q),
      orWhere: (...args) => (add(clause(...args), true), q),
      whereIn: (col, values) => (add((row) => values.includes(row[col]), false), q),
      orWhereIn: (col, values) => (add((row) => values.includes(row[col]), true), q),
      whereNull: (col) => (add((row) => row[col] === null || row[col] === undefined, false), q),
      orWhereNull: (col) => (add((row) => row[col] === null || row[col] === undefined, true), q),
      whereBetween: (col, range) => (add(between(col, range), false), q),
      orWhereBetween: (col, range) => (add(between(col, range), true), q),
    };
    build(q);
    if (branches.length === 0) return () => true;
    return (row) => branches.some((branch) => branch.every((predicate) => predicate(row)));
  }

  const builder = (name) => {
    const filters = [];
    const orderings = [];
    let limitCount = Infinity;

    const matching = () => {
      let rows = tables[name].filter((row) => filters.every((f) => f(row)));
      if (orderings.length > 0) {
        rows = [...rows].sort((a, b) => {
          for (const { col, dir } of orderings) {
            // Compare VALUES, not references: two Date objects for the same
            // millisecond are never `===`, so the old check skipped straight
            // to `>` — which answers false both ways and made the comparator
            // inconsistent, silently dropping the secondary sort key. MySQL
            // compares DATETIME(3) by value and falls through to the next
            // key; `note-versions` (created_at desc, id desc) relied on that
            // and flaked here roughly one run in four.
            const av = sortValue(a[col]);
            const bv = sortValue(b[col]);
            if (av === bv) continue;
            const cmp = av > bv ? 1 : -1;
            return dir === 'desc' ? -cmp : cmp;
          }
          return 0;
        });
      }
      return rows.slice(0, limitCount);
    };

    const api = {
      where(condOrCol, opOrVal, maybeVal) {
        filters.push(clause(condOrCol, opOrVal, maybeVal));
        return api;
      },
      whereNull(col) {
        filters.push((row) => row[col] === null || row[col] === undefined);
        return api;
      },
      whereNot(col, val) {
        filters.push((row) => row[col] !== val);
        return api;
      },
      whereNotNull(col) {
        filters.push((row) => row[col] !== null && row[col] !== undefined);
        return api;
      },
      whereIn(col, values) {
        filters.push((row) => values.includes(row[col]));
        return api;
      },
      whereNotIn(col, values) {
        filters.push((row) => !values.includes(row[col]));
        return api;
      },
      // Only the notes FULLTEXT search uses whereRaw; the fake approximates
      // MATCH..AGAINST with a case-insensitive substring test over the named
      // columns (the real index semantics are covered by the integration
      // suites). Notes use (title, plain_text); tasks (title, description) —
      // OPH-167.
      whereRaw(sql, bindings) {
        const match = /^MATCH\(([a-z_, ]+)\) AGAINST/.exec(sql);
        if (!match) {
          throw new Error(`fakeDb: unsupported whereRaw "${sql}"`);
        }
        const columns = match[1].split(',').map((c) => c.trim());
        const needle = String(bindings[0]).toLowerCase();
        filters.push((row) =>
          columns
            .map((col) => row[col] ?? '')
            .join(' ')
            .toLowerCase()
            .includes(needle),
        );
        return api;
      },
      orderBy(col, dir = 'asc') {
        orderings.push({ col, dir });
        return api;
      },
      limit(n) {
        limitCount = n;
        return api;
      },
      // Row locks mean nothing in a single-threaded fake: chainable no-op.
      forUpdate() {
        return api;
      },
      // Column-selection args are irrelevant to the fake — full rows come back.
      async first() {
        if (name === 'users' && hideUsersFromPrecheck) return undefined;
        const row = matching()[0];
        return row ? { ...row } : undefined;
      },
      async select() {
        return matching().map((row) => ({ ...row }));
      },
      async update(patch) {
        const rows = matching();
        for (const row of rows) Object.assign(row, patch, { updated_at: new Date() });
        return rows.length;
      },
      async increment(col, amount = 1) {
        const rows = matching();
        for (const row of rows) row[col] = Number(row[col] ?? 0) + amount;
        return rows.length;
      },
      async delete() {
        const doomed = new Set(matching());
        tables[name] = tables[name].filter((row) => !doomed.has(row));
        return doomed.size;
      },
      // `count({ n: '*' })` → `[{ n }]`, the only shape the code under test uses.
      async count(spec = { count: '*' }) {
        const alias = typeof spec === 'object' ? Object.keys(spec)[0] : 'count';
        return [{ [alias]: matching().length }];
      },
      // knex's other spelling, used by db/totp.js.
      del() {
        return api.delete();
      },
      async insert(rowOrRows) {
        const rows = Array.isArray(rowOrRows) ? rowOrRows : [rowOrRows];
        for (const row of rows) {
          assertUnique(name, row, tables[name]);
          tables[name].push({
            created_at: new Date(),
            updated_at: new Date(),
            ...(columnDefaults[name]?.() ?? {}),
            ...row,
          });
        }
        return [rows.length];
      },
    };
    return api;
  };

  const db = (name) => {
    if (name === 'knex_migrations') {
      if (ledgerMissing) {
        const err = new Error("Table 'knex_migrations' doesn't exist");
        err.code = 'ER_NO_SUCH_TABLE';
        throw err;
      }
      if (ledgerFailures > 0) {
        ledgerFailures -= 1;
        const err = new Error('connect ECONNREFUSED');
        err.code = 'ECONNREFUSED';
        throw err;
      }
    }
    if (!tables[name]) throw new Error(`fakeDb: unknown table "${name}"`);
    return builder(name);
  };
  // Single-connection fake: the "transaction" is just the db itself.
  db.transaction = async (fn) => fn(db);
  db.raw = async () => [[{ 1: 1 }]];

  return { db, tables };
}

export function fakeRedis() {
  return { ping: async () => 'PONG' };
}
