# TASKS — AllisWell backlog

> **How to use:** this file holds **open work only**, in order — the first task below without ⏸️
> is the **next task**. Don't read the file whole to find it: `npm run next` prints it with its
> epic's intro (`-- --list` for everything ready, `-- --summary` for the counts). The pointer also
> lives in [STATE.md](STATE.md), and `check:docs` keeps the two equal. Rules and workflow:
> [../AGENTS.md](../AGENTS.md). Spec: [BLUEPRINT.md](BLUEPRINT.md). Traps and decisions by area:
> [LESSONS.md](LESSONS.md) (grep the area, don't read it whole).
>
> **Format** (read by `scripts/tasks/tasks.mjs`): `## Epic NN — …` sections, `### OPH-NNN — …`
> tasks, `- [ ]` boxes. **⏸️ in a task heading** = it waits on the owner (an account, a console, a
> store review): it is never picked, STATE must name it, and removing the ⏸️ puts it back in the
> queue. Order is dependency — a task that needs a parked one is parked too.
>
> **A closed task is deleted, not ticked** — its record is git history and the CHANGELOG, and
> `npm run check:docs` fails on a closed task left behind. Before deleting it: a trap that can
> silently recur → LESSONS.md; an owner decision → STATE.md. Every task up to Epic 33
> (OPH-001…OPH-350), with its full notes, is in `git show 85b6c1b:docs/TASKS.md`.

---

## Epic 39 — First value, the end of the day, your own data (2026-12)

Owner request (2026-12-22): bring what fits of the retention guide into AllisWell without games,
streaks, social features or new tracking. The owner approved the plan and every default in it,
except one: **the tour stays exactly as it is today** (auto-start on the first Home, DESIGN §50
F1/F2/F4 untouched). Binding for every task here:

- **Never:** mascot, XP, badges, confetti, streak or "days in a row" counters, scores, charts,
  comparisons that judge ("12 % better"), social features, a notification the user did not set up,
  sample tasks seeded without a tap, a full-screen welcome, telemetry in a self-hosted or web
  build, an account id in Analytics, content in a push payload (I-13), a touch on the extension
  seam (I-14).
- Same words and tokens on phone, desktop and web; core speaks "sen"; EN + TR strings together.
- ADRs: 0074 first run (OPH-500/501), 0075 product metrics from the operator's own database
  (OPH-507/508), 0076 account export (OPH-506).
- Tests first, with the expected value taken from the text below, never from the code's output.

### OPH-500 — Ask for notification permission when the first alarm is set

Kritik yol: push-notifications. `apps/app/lib/src/notifications/{scheduler,providers,gateway_local,alarm_banner}.dart`,
`web/gateway_web.dart`, Settings' notification status row.

- [ ] Today the shell asks for notifications (then AlarmKit) the moment it opens, before the person
      has anything to be reminded of; iOS never asks twice. `gateway.initialize()` stays at start
      (taps and the cold-start queue keep working); the prompts move to the first time the plan
      holds an alarm. An account that already has alarms is asked at start, as today, once its
      first pull has landed.
- [ ] Asked at most once per app run, notifications first, AlarmKit after, as today. A device whose
      extension delivers notifications without personal alarms is still asked at start.
- [ ] "Not asked yet" is not "broken": no Home banner, and Settings says it neutrally with a way to
      grant it now. A real refusal still warns as today.
- **Test first:** empty plan → no prompt; first alarm → one prompt; second alarm → none; alarms in
  the replica at start → prompt; a cold-start tap still arrives with no permission asked.
  **Verify:** K1 + `check:notify-matrix`; NOTIFICATIONS.md.

### OPH-501 — The empty Home asks one thing: what do we add first?

`features/home/home_screen.dart` (`home-empty-first-run`), quick-add bar, task form, note editor.

- [ ] The first-run empty Home offers three choices, each starting a real creation: **Task** →
      the quick-add field focused and filled with an editable example the offline parser reads;
      **Alarm** → the new-task form with urgent on and the time now + 2 minutes; **Note** → an
      empty note editor. Nothing is saved until the person saves it.
- [ ] No skip button: the quick-add field stays above and ignoring the choices is skipping. The
      answer is not stored. The Todoist/TickTick import link stays. Task and Alarm need
      `tasks.create`, Note needs its own permission. The done-state empty Home is unchanged.
- [ ] 44 px targets, tokens only, 360 px × text scale 2.0 without overflow, TR/EN, light/dark.
- **Test first:** `home_empty_test.dart` — each choice opens the right thing prefilled; permission
  hides a choice; 23:59 + 2 minutes lands on tomorrow. DESIGN §50 F3 revised; ADR-0074.

### OPH-502 — Google and Apple on the sign-up screen

Kritik yol: auth (app side only; no server change).

- [ ] The register screen shows the same `SocialSignInButtons` as sign-in, under the same rules
      (platform, server configuration, sign-ups closed). Errors and the "account created" path
      behave as they do from sign-in.
- **Test first:** register screen widget test — shown when configured, absent when not or when
  sign-ups are closed; success lands on Home.

### OPH-503 — Tapping a server push opens its task

Kritik yol: push-notifications. `core/firebase/push_messaging.dart`, `main.dart`,
`notifications/actions.dart`.

- [ ] A visible fallback push carries `taskId`, but on Android and iOS nothing reads the tap. Wire
      `onMessageOpenedApp` and `getInitialMessage` into the queue local notifications already use →
      `/tasks/<id>`. The payload does not change. Missing or malformed id → Home, no crash. Signed
      out → the target opens after sign-in. One tap navigates once.
- [ ] Tapping a grouped notification of several tasks opens Home, not the first task of the group.
- **Test first:** fake message source — valid, missing, malformed id; cold start signed out; group
  tap. **Verify:** K1 + `check:push-payload` + `check:notify-matrix`; DEVICE-CHECKS row.

### OPH-504 — "Today's plan is done"

`features/home/{task_grouping,home_screen}.dart`; DESIGN §20 gets C6.

- [ ] When Overdue and Today hold no open task and at least one task was completed today, Today
      ends with one quiet line: check icon, "Today's plan is done · N tasks" / "Bugünün planı
      tamam · N görev", and a link to Completed. N = tasks completed today (local day). Today's
      list used to end without saying so, because struck rows keep the list from being empty.
- [ ] Not shown with a tag filter or a search on, with an open Overdue or Today task, or when
      nothing was completed today (a cancelled task is not a completed one). Adding or reopening a
      task due today removes it. No modal, sound, animation or count of days.
- **Test first:** grouping unit tests for each rule, local midnight and singular/plural; widget
  test for the line and its link.

### OPH-505 — Completed: easier to reach, and what this week held

`features/tasks/ui/completed_screen.dart`, `task_store.dart`, Home's view menu;
`apps/api/src/routes/{tasks,mcp}.js`.

- [ ] Completed opens with "This week N · last week M" from the local replica (works offline).
      Weeks start on the day the app's calendar uses; local time; cancelled and reopened tasks do
      not count.
- [ ] Home's view menu gets a "Completed" entry; the Settings row stays.
- [ ] I-12: `GET /workspaces/:id/tasks` and MCP `list_tasks` take `completedFrom` (inclusive) and
      `completedTo` (exclusive), the bounds `dueFrom`/`dueTo` use if those differ. API.md, MCP.md,
      openapi, reference and Postman regenerated. No migration.
- **Test first:** week edges, local midnight, a DST week, a task without a date; API unit +
  integration incl. another workspace's task never returned.

### OPH-506 — Export everything

`apps/api/src/routes/import-export.js`, new `apps/app/lib/src/features/export/`, Settings ▸ Data.

- [ ] Settings ▸ Data ▸ "Export everything" builds one zip on the device from the local replica
      (offline, hosted and self-hosted alike): `tasks.json`, `tasks.csv`, `projects.json`,
      `tags.json`, `notes/*.md`, and a short `README.txt`. All workspaces the person can read, one
      folder each. Attachments are not in it and the screen says so. Waits for the first pull.
- [ ] CSV: UTF-8 with BOM, RFC 4180 quoting, cells starting with `= + - @`, tab or CR neutralised.
      File names safe on Windows, unique without case, Turkish letters kept. Nothing encrypted or
      secret (tokens, keys) enters the zip. A large account does not freeze the UI.
- [ ] `GET /workspaces/:id/export/tasks`, the twin of the notes export (same auth, isolation,
      limits). No MCP tool: file bytes never cross MCP (I-12, reason in ADR-0076).
- **Test first:** empty account, colliding and Turkish names, reserved names, CSV injection and
  line breaks, 5,000 tasks; API isolation. DESIGN §32, API.md, openapi, SELF-HOSTING, landing copy
  only where it already lists export.

### OPH-507 — `cohort-report`: retention from the operator's own database

New `apps/api/src/cli/cohort-report.js` + `src/db/cohort-report.js` (pattern:
`cli/password-reset-link.js`).

- [ ] A read-only command, no network call, no new column: per weekly sign-up cohort (UTC, Monday):
      size · first item within 10 minutes · ≥ 2 items within 24 h · a core action (create or
      complete a task, create a note) in week 1, 2 and 4 · came back after ≥ 3 quiet days ·
      platform and surface shares (app / MCP / import) · guardrails: share with silenced alarms,
      account deletion requested within 30 days.
- [ ] Only totals; a cell for 1–4 people prints `<5` and cannot be worked out from the others; no
      id, name or e-mail; a week that is not over yet prints `—`, not 0. `--json` and `--weeks N`.
- **Test first:** fixture cohort with hand-computed values: nobody active, exactly 24 h, deleted
  account, small cohort, unfinished week. MySQL + MariaDB safe SQL. SELF-HOSTING.md; ADR-0075.

### OPH-508 — Four content-free events, a switch, and privacy texts that match the code

`core/firebase/firebase_bootstrap.dart`, Settings ▸ About, `scripts/analytics/`, PRIVACY(.tr),
FIREBASE.md. After OPH-500, 501 and 504.

- [ ] Only in a build with Firebase configured (never web or self-hosted): `first_run_choice{kind}`,
      `first_item_created{kind}`, `notif_permission{result}`, `today_done` (once a day). Values are
      from fixed lists; no title, id or text; no account id is ever set.
- [ ] Settings ▸ About ▸ "Usage statistics" switch, shown only where Analytics exists; off stops
      all collection at once and stays off after a restart, before the first event.
- [ ] `check:analytics-events`: an event or parameter outside the allow-list fails, and so does
      `setUserId`; a row in `verify.mjs` and CI.
- [ ] PRIVACY.md, PRIVACY.tr.md and FIREBASE.md say what the code does (today they claim events and
      an account label the code never sends).
- **Test first:** fake analytics — off means no call; web/self-host means no call; the gate goes
  red on an injected event.

---

## Epic 38 — Security audit fixes (2026-12)

Owner request (2026-12-13): fix every finding of the full security audit of `b45d03b9` (security-audit skill: 149 units, second check, cross-unit, lifecycle, entry-point, dependency, history, variant and chain passes). **The report is private** — this repository is public and the findings are open — in `BubiApps-LTD/alliswell-ee`, `docs/security/2026-12/`: `README.md` is the index, `SEC-NNN.md` the finding of task SEC-NNN (severity, location, attack path, the auditor's suggested fix, the second check). Read it with `gh api -H "Accept: application/vnd.github.raw" repos/BubiApps-LTD/alliswell-ee/contents/docs/security/2026-12/SEC-NNN.md`. Order is severity, most severe first; SEC-532…SEC-541 are primitives (exploitable only with another defect). Rules for every task:

1. **Verify first.** The audit read `b45d03b9`; read today's code. A finding is a model's claim: when a control stops it, or another SEC task already fixed it, close the task with the reason and the deciding line in the commit body, no code change.
2. **The most sensible fix, not the suggested one.** Fix the root cause; the report's fix is a hint. Never remove or restrict a feature to close a finding — legitimate users keep every capability. Siblings with the same root cause are fixed once and closed in the same commit.
3. **Test first.** A failing regression test that shows the defect, then the fix; K1; a critical path reads its rule file first (auth, sync, migrations, push, extension seam).
4. **Ask the owner first** when the fix is large (a migration, a breaking REST/MCP/sync change, a new dependency, many files), changes what users see, or needs a manual step (secrets, server, GitHub or store settings, deploy, an external console). In a phase run do not guess: park the task (⏸️ in its heading), write the question and your proposed fix under STATE "Kullanıcıdan bekleyen", and go on with the next task.
5. **Public repository.** Commit messages, PR text and CHANGELOG lines name the SEC id and a neutral summary (`fix(api): tighten account linking (SEC-001)`); never the attack path or a proof of concept.
6. `.claude/skills/**` findings are agent tooling, not the product: same rules, and a skill keeps its documented use.

### SEC-001 — Fix security finding (api)
- [ ] [SEC-001](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-001.md) fixed, or refuted with the deciding line

### SEC-002 — Fix security finding (api)
- [ ] [SEC-002](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-002.md) fixed, or refuted with the deciding line

### SEC-003 — Fix security finding (api)
- [ ] [SEC-003](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-003.md) fixed, or refuted with the deciding line

### SEC-004 — Fix security finding (api)
- [ ] [SEC-004](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-004.md) fixed, or refuted with the deciding line

### SEC-005 — Fix security finding (ci)
- [ ] [SEC-005](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-005.md) fixed, or refuted with the deciding line

### SEC-006 — Fix security finding (ci)
- [ ] [SEC-006](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-006.md) fixed, or refuted with the deciding line

### SEC-007 — Fix security finding (ci)
- [ ] [SEC-007](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-007.md) fixed, or refuted with the deciding line

### SEC-008 — Fix security finding (ci)
- [ ] [SEC-008](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-008.md) fixed, or refuted with the deciding line

### SEC-009 — Fix security finding (ci)
- [ ] [SEC-009](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-009.md) fixed, or refuted with the deciding line

### SEC-010 — Fix security finding (api)
- [ ] [SEC-010](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-010.md) fixed, or refuted with the deciding line

### SEC-011 — Fix security finding (api)
- [ ] [SEC-011](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-011.md) fixed, or refuted with the deciding line

### SEC-012 — Fix security finding (api)
- [ ] [SEC-012](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-012.md) fixed, or refuted with the deciding line

### SEC-013 — Fix security finding (api)
- [ ] [SEC-013](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-013.md) fixed, or refuted with the deciding line

### SEC-014 — Fix security finding (api)
- [ ] [SEC-014](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-014.md) fixed, or refuted with the deciding line

### SEC-015 — Fix security finding (api)
- [ ] [SEC-015](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-015.md) fixed, or refuted with the deciding line

### SEC-016 — Fix security finding (api)
- [ ] [SEC-016](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-016.md) fixed, or refuted with the deciding line

### SEC-017 — Fix security finding (api)
- [ ] [SEC-017](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-017.md) fixed, or refuted with the deciding line

### SEC-018 — Fix security finding (api)
- [ ] [SEC-018](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-018.md) fixed, or refuted with the deciding line

### SEC-019 — Fix security finding (api)
- [ ] [SEC-019](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-019.md) fixed, or refuted with the deciding line

### SEC-020 — Fix security finding (api)
- [ ] [SEC-020](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-020.md) fixed, or refuted with the deciding line

### SEC-021 — Fix security finding (api)
- [ ] [SEC-021](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-021.md) fixed, or refuted with the deciding line

### SEC-022 — Fix security finding (api)
- [ ] [SEC-022](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-022.md) fixed, or refuted with the deciding line

### SEC-023 — Fix security finding (api)
- [ ] [SEC-023](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-023.md) fixed, or refuted with the deciding line

### SEC-024 — Fix security finding (api)
- [ ] [SEC-024](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-024.md) fixed, or refuted with the deciding line

### SEC-025 — Fix security finding (api)
- [ ] [SEC-025](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-025.md) fixed, or refuted with the deciding line

### SEC-026 — Fix security finding (api)
- [ ] [SEC-026](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-026.md) fixed, or refuted with the deciding line

### SEC-027 — Fix security finding (api)
- [ ] [SEC-027](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-027.md) fixed, or refuted with the deciding line

### SEC-028 — Fix security finding (api)
- [ ] [SEC-028](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-028.md) fixed, or refuted with the deciding line

### SEC-029 — Fix security finding (api)
- [ ] [SEC-029](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-029.md) fixed, or refuted with the deciding line

### SEC-030 — Fix security finding (api)
- [ ] [SEC-030](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-030.md) fixed, or refuted with the deciding line

### SEC-031 — Fix security finding (app)
- [ ] [SEC-031](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-031.md) fixed, or refuted with the deciding line

### SEC-032 — Fix security finding (landing)
- [ ] [SEC-032](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-032.md) fixed, or refuted with the deciding line

### SEC-033 — Fix security finding (scripts)
- [ ] [SEC-033](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-033.md) fixed, or refuted with the deciding line

### SEC-034 — Fix security finding (scripts)
- [ ] [SEC-034](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-034.md) fixed, or refuted with the deciding line

### SEC-035 — Fix security finding (agent-tooling)
- [ ] [SEC-035](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-035.md) fixed, or refuted with the deciding line

### SEC-036 — Fix security finding (api)
- [ ] [SEC-036](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-036.md) fixed, or refuted with the deciding line

### SEC-037 — Fix security finding (api)
- [ ] [SEC-037](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-037.md) fixed, or refuted with the deciding line

### SEC-038 — Fix security finding (app)
- [ ] [SEC-038](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-038.md) fixed, or refuted with the deciding line

### SEC-039 — Fix security finding (app)
- [ ] [SEC-039](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-039.md) fixed, or refuted with the deciding line

### SEC-040 — Fix security finding (app)
- [ ] [SEC-040](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-040.md) fixed, or refuted with the deciding line

### SEC-041 — Fix security finding (scripts)
- [ ] [SEC-041](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-041.md) fixed, or refuted with the deciding line

### SEC-042 — Fix security finding (agent-tooling)
- [ ] [SEC-042](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-042.md) fixed, or refuted with the deciding line

### SEC-043 — Fix security finding (agent-tooling)
- [ ] [SEC-043](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-043.md) fixed, or refuted with the deciding line

### SEC-044 — Fix security finding (agent-tooling)
- [ ] [SEC-044](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-044.md) fixed, or refuted with the deciding line

### SEC-045 — Fix security finding (agent-tooling)
- [ ] [SEC-045](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-045.md) fixed, or refuted with the deciding line

### SEC-046 — Fix security finding (agent-tooling)
- [ ] [SEC-046](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-046.md) fixed, or refuted with the deciding line

### SEC-047 — Fix security finding (agent-tooling)
- [ ] [SEC-047](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-047.md) fixed, or refuted with the deciding line

### SEC-048 — Fix security finding (agent-tooling)
- [ ] [SEC-048](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-048.md) fixed, or refuted with the deciding line

### SEC-049 — Fix security finding (agent-tooling)
- [ ] [SEC-049](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-049.md) fixed, or refuted with the deciding line

### SEC-050 — Fix security finding (agent-tooling)
- [ ] [SEC-050](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-050.md) fixed, or refuted with the deciding line

### SEC-051 — Fix security finding (agent-tooling)
- [ ] [SEC-051](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-051.md) fixed, or refuted with the deciding line

### SEC-052 — Fix security finding (agent-tooling)
- [ ] [SEC-052](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-052.md) fixed, or refuted with the deciding line

### SEC-053 — Fix security finding (agent-tooling)
- [ ] [SEC-053](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-053.md) fixed, or refuted with the deciding line

### SEC-054 — Fix security finding (ci)
- [ ] [SEC-054](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-054.md) fixed, or refuted with the deciding line

### SEC-055 — Fix security finding (ci)
- [ ] [SEC-055](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-055.md) fixed, or refuted with the deciding line

### SEC-056 — Fix security finding (api)
- [ ] [SEC-056](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-056.md) fixed, or refuted with the deciding line

### SEC-057 — Fix security finding (api)
- [ ] [SEC-057](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-057.md) fixed, or refuted with the deciding line

### SEC-058 — Fix security finding (api)
- [ ] [SEC-058](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-058.md) fixed, or refuted with the deciding line

### SEC-059 — Fix security finding (api)
- [ ] [SEC-059](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-059.md) fixed, or refuted with the deciding line

### SEC-060 — Fix security finding (api)
- [ ] [SEC-060](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-060.md) fixed, or refuted with the deciding line

### SEC-061 — Fix security finding (api)
- [ ] [SEC-061](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-061.md) fixed, or refuted with the deciding line

### SEC-062 — Fix security finding (api)
- [ ] [SEC-062](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-062.md) fixed, or refuted with the deciding line

### SEC-063 — Fix security finding (api)
- [ ] [SEC-063](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-063.md) fixed, or refuted with the deciding line

### SEC-064 — Fix security finding (api)
- [ ] [SEC-064](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-064.md) fixed, or refuted with the deciding line

### SEC-065 — Fix security finding (api)
- [ ] [SEC-065](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-065.md) fixed, or refuted with the deciding line

### SEC-066 — Fix security finding (api)
- [ ] [SEC-066](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-066.md) fixed, or refuted with the deciding line

### SEC-067 — Fix security finding (api)
- [ ] [SEC-067](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-067.md) fixed, or refuted with the deciding line

### SEC-068 — Fix security finding (api)
- [ ] [SEC-068](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-068.md) fixed, or refuted with the deciding line

### SEC-069 — Fix security finding (api)
- [ ] [SEC-069](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-069.md) fixed, or refuted with the deciding line

### SEC-070 — Fix security finding (api)
- [ ] [SEC-070](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-070.md) fixed, or refuted with the deciding line

### SEC-071 — Fix security finding (api)
- [ ] [SEC-071](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-071.md) fixed, or refuted with the deciding line

### SEC-072 — Fix security finding (api)
- [ ] [SEC-072](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-072.md) fixed, or refuted with the deciding line

### SEC-073 — Fix security finding (api)
- [ ] [SEC-073](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-073.md) fixed, or refuted with the deciding line

### SEC-074 — Fix security finding (api)
- [ ] [SEC-074](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-074.md) fixed, or refuted with the deciding line

### SEC-075 — Fix security finding (api)
- [ ] [SEC-075](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-075.md) fixed, or refuted with the deciding line

### SEC-076 — Fix security finding (api)
- [ ] [SEC-076](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-076.md) fixed, or refuted with the deciding line

### SEC-077 — Fix security finding (api)
- [ ] [SEC-077](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-077.md) fixed, or refuted with the deciding line

### SEC-078 — Fix security finding (api)
- [ ] [SEC-078](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-078.md) fixed, or refuted with the deciding line

### SEC-079 — Fix security finding (api)
- [ ] [SEC-079](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-079.md) fixed, or refuted with the deciding line

### SEC-080 — Fix security finding (api)
- [ ] [SEC-080](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-080.md) fixed, or refuted with the deciding line

### SEC-081 — Fix security finding (api)
- [ ] [SEC-081](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-081.md) fixed, or refuted with the deciding line

### SEC-082 — Fix security finding (api)
- [ ] [SEC-082](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-082.md) fixed, or refuted with the deciding line

### SEC-083 — Fix security finding (api)
- [ ] [SEC-083](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-083.md) fixed, or refuted with the deciding line

### SEC-084 — Fix security finding (api)
- [ ] [SEC-084](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-084.md) fixed, or refuted with the deciding line

### SEC-085 — Fix security finding (api)
- [ ] [SEC-085](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-085.md) fixed, or refuted with the deciding line

### SEC-086 — Fix security finding (api)
- [ ] [SEC-086](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-086.md) fixed, or refuted with the deciding line

### SEC-087 — Fix security finding (api)
- [ ] [SEC-087](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-087.md) fixed, or refuted with the deciding line

### SEC-088 — Fix security finding (api)
- [ ] [SEC-088](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-088.md) fixed, or refuted with the deciding line

### SEC-089 — Fix security finding (api)
- [ ] [SEC-089](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-089.md) fixed, or refuted with the deciding line

### SEC-090 — Fix security finding (api)
- [ ] [SEC-090](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-090.md) fixed, or refuted with the deciding line

### SEC-091 — Fix security finding (api)
- [ ] [SEC-091](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-091.md) fixed, or refuted with the deciding line

### SEC-092 — Fix security finding (api)
- [ ] [SEC-092](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-092.md) fixed, or refuted with the deciding line

### SEC-093 — Fix security finding (api)
- [ ] [SEC-093](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-093.md) fixed, or refuted with the deciding line

### SEC-094 — Fix security finding (api)
- [ ] [SEC-094](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-094.md) fixed, or refuted with the deciding line

### SEC-095 — Fix security finding (api)
- [ ] [SEC-095](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-095.md) fixed, or refuted with the deciding line

### SEC-096 — Fix security finding (api)
- [ ] [SEC-096](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-096.md) fixed, or refuted with the deciding line

### SEC-097 — Fix security finding (api)
- [ ] [SEC-097](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-097.md) fixed, or refuted with the deciding line

### SEC-098 — Fix security finding (api)
- [ ] [SEC-098](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-098.md) fixed, or refuted with the deciding line

### SEC-099 — Fix security finding (api)
- [ ] [SEC-099](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-099.md) fixed, or refuted with the deciding line

### SEC-100 — Fix security finding (api)
- [ ] [SEC-100](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-100.md) fixed, or refuted with the deciding line

### SEC-101 — Fix security finding (api)
- [ ] [SEC-101](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-101.md) fixed, or refuted with the deciding line

### SEC-102 — Fix security finding (api)
- [ ] [SEC-102](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-102.md) fixed, or refuted with the deciding line

### SEC-103 — Fix security finding (api)
- [ ] [SEC-103](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-103.md) fixed, or refuted with the deciding line

### SEC-104 — Fix security finding (api)
- [ ] [SEC-104](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-104.md) fixed, or refuted with the deciding line

### SEC-105 — Fix security finding (api)
- [ ] [SEC-105](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-105.md) fixed, or refuted with the deciding line

### SEC-106 — Fix security finding (api)
- [ ] [SEC-106](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-106.md) fixed, or refuted with the deciding line

### SEC-107 — Fix security finding (api)
- [ ] [SEC-107](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-107.md) fixed, or refuted with the deciding line

### SEC-108 — Fix security finding (api)
- [ ] [SEC-108](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-108.md) fixed, or refuted with the deciding line

### SEC-109 — Fix security finding (api)
- [ ] [SEC-109](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-109.md) fixed, or refuted with the deciding line

### SEC-110 — Fix security finding (api)
- [ ] [SEC-110](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-110.md) fixed, or refuted with the deciding line

### SEC-111 — Fix security finding (api)
- [ ] [SEC-111](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-111.md) fixed, or refuted with the deciding line

### SEC-112 — Fix security finding (api)
- [ ] [SEC-112](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-112.md) fixed, or refuted with the deciding line

### SEC-113 — Fix security finding (api)
- [ ] [SEC-113](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-113.md) fixed, or refuted with the deciding line

### SEC-114 — Fix security finding (api)
- [ ] [SEC-114](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-114.md) fixed, or refuted with the deciding line

### SEC-115 — Fix security finding (api)
- [ ] [SEC-115](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-115.md) fixed, or refuted with the deciding line

### SEC-116 — Fix security finding (api)
- [ ] [SEC-116](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-116.md) fixed, or refuted with the deciding line

### SEC-117 — Fix security finding (api)
- [ ] [SEC-117](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-117.md) fixed, or refuted with the deciding line

### SEC-118 — Fix security finding (api)
- [ ] [SEC-118](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-118.md) fixed, or refuted with the deciding line

### SEC-119 — Fix security finding (api)
- [ ] [SEC-119](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-119.md) fixed, or refuted with the deciding line

### SEC-120 — Fix security finding (api)
- [ ] [SEC-120](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-120.md) fixed, or refuted with the deciding line

### SEC-121 — Fix security finding (api)
- [ ] [SEC-121](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-121.md) fixed, or refuted with the deciding line

### SEC-122 — Fix security finding (api)
- [ ] [SEC-122](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-122.md) fixed, or refuted with the deciding line

### SEC-123 — Fix security finding (api)
- [ ] [SEC-123](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-123.md) fixed, or refuted with the deciding line

### SEC-124 — Fix security finding (api)
- [ ] [SEC-124](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-124.md) fixed, or refuted with the deciding line

### SEC-125 — Fix security finding (api)
- [ ] [SEC-125](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-125.md) fixed, or refuted with the deciding line

### SEC-126 — Fix security finding (api)
- [ ] [SEC-126](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-126.md) fixed, or refuted with the deciding line

### SEC-127 — Fix security finding (api)
- [ ] [SEC-127](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-127.md) fixed, or refuted with the deciding line

### SEC-128 — Fix security finding (api)
- [ ] [SEC-128](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-128.md) fixed, or refuted with the deciding line

### SEC-129 — Fix security finding (api)
- [ ] [SEC-129](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-129.md) fixed, or refuted with the deciding line

### SEC-130 — Fix security finding (api)
- [ ] [SEC-130](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-130.md) fixed, or refuted with the deciding line

### SEC-131 — Fix security finding (api)
- [ ] [SEC-131](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-131.md) fixed, or refuted with the deciding line

### SEC-132 — Fix security finding (api)
- [ ] [SEC-132](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-132.md) fixed, or refuted with the deciding line

### SEC-133 — Fix security finding (api)
- [ ] [SEC-133](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-133.md) fixed, or refuted with the deciding line

### SEC-134 — Fix security finding (api)
- [ ] [SEC-134](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-134.md) fixed, or refuted with the deciding line

### SEC-135 — Fix security finding (api)
- [ ] [SEC-135](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-135.md) fixed, or refuted with the deciding line

### SEC-136 — Fix security finding (api)
- [ ] [SEC-136](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-136.md) fixed, or refuted with the deciding line

### SEC-137 — Fix security finding (api)
- [ ] [SEC-137](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-137.md) fixed, or refuted with the deciding line

### SEC-138 — Fix security finding (api)
- [ ] [SEC-138](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-138.md) fixed, or refuted with the deciding line

### SEC-139 — Fix security finding (api)
- [ ] [SEC-139](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-139.md) fixed, or refuted with the deciding line

### SEC-140 — Fix security finding (api)
- [ ] [SEC-140](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-140.md) fixed, or refuted with the deciding line

### SEC-141 — Fix security finding (api)
- [ ] [SEC-141](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-141.md) fixed, or refuted with the deciding line

### SEC-142 — Fix security finding (api)
- [ ] [SEC-142](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-142.md) fixed, or refuted with the deciding line

### SEC-143 — Fix security finding (api)
- [ ] [SEC-143](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-143.md) fixed, or refuted with the deciding line

### SEC-144 — Fix security finding (api)
- [ ] [SEC-144](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-144.md) fixed, or refuted with the deciding line

### SEC-145 — Fix security finding (api)
- [ ] [SEC-145](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-145.md) fixed, or refuted with the deciding line

### SEC-146 — Fix security finding (api)
- [ ] [SEC-146](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-146.md) fixed, or refuted with the deciding line

### SEC-147 — Fix security finding (api)
- [ ] [SEC-147](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-147.md) fixed, or refuted with the deciding line

### SEC-148 — Fix security finding (api)
- [ ] [SEC-148](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-148.md) fixed, or refuted with the deciding line

### SEC-149 — Fix security finding (api)
- [ ] [SEC-149](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-149.md) fixed, or refuted with the deciding line

### SEC-150 — Fix security finding (api)
- [ ] [SEC-150](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-150.md) fixed, or refuted with the deciding line

### SEC-151 — Fix security finding (api)
- [ ] [SEC-151](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-151.md) fixed, or refuted with the deciding line

### SEC-152 — Fix security finding (api)
- [ ] [SEC-152](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-152.md) fixed, or refuted with the deciding line

### SEC-153 — Fix security finding (api)
- [ ] [SEC-153](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-153.md) fixed, or refuted with the deciding line

### SEC-154 — Fix security finding (api)
- [ ] [SEC-154](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-154.md) fixed, or refuted with the deciding line

### SEC-155 — Fix security finding (api)
- [ ] [SEC-155](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-155.md) fixed, or refuted with the deciding line

### SEC-156 — Fix security finding (api)
- [ ] [SEC-156](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-156.md) fixed, or refuted with the deciding line

### SEC-157 — Fix security finding (api)
- [ ] [SEC-157](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-157.md) fixed, or refuted with the deciding line

### SEC-158 — Fix security finding (api)
- [ ] [SEC-158](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-158.md) fixed, or refuted with the deciding line

### SEC-159 — Fix security finding (api)
- [ ] [SEC-159](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-159.md) fixed, or refuted with the deciding line

### SEC-160 — Fix security finding (api)
- [ ] [SEC-160](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-160.md) fixed, or refuted with the deciding line

### SEC-161 — Fix security finding (api)
- [ ] [SEC-161](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-161.md) fixed, or refuted with the deciding line

### SEC-162 — Fix security finding (api)
- [ ] [SEC-162](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-162.md) fixed, or refuted with the deciding line

### SEC-163 — Fix security finding (api)
- [ ] [SEC-163](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-163.md) fixed, or refuted with the deciding line

### SEC-164 — Fix security finding (api)
- [ ] [SEC-164](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-164.md) fixed, or refuted with the deciding line

### SEC-165 — Fix security finding (app)
- [ ] [SEC-165](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-165.md) fixed, or refuted with the deciding line

### SEC-166 — Fix security finding (app)
- [ ] [SEC-166](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-166.md) fixed, or refuted with the deciding line

### SEC-167 — Fix security finding (app)
- [ ] [SEC-167](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-167.md) fixed, or refuted with the deciding line

### SEC-168 — Fix security finding (app)
- [ ] [SEC-168](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-168.md) fixed, or refuted with the deciding line

### SEC-169 — Fix security finding (app)
- [ ] [SEC-169](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-169.md) fixed, or refuted with the deciding line

### SEC-170 — Fix security finding (app)
- [ ] [SEC-170](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-170.md) fixed, or refuted with the deciding line

### SEC-171 — Fix security finding (app)
- [ ] [SEC-171](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-171.md) fixed, or refuted with the deciding line

### SEC-172 — Fix security finding (app)
- [ ] [SEC-172](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-172.md) fixed, or refuted with the deciding line

### SEC-173 — Fix security finding (app)
- [ ] [SEC-173](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-173.md) fixed, or refuted with the deciding line

### SEC-174 — Fix security finding (app)
- [ ] [SEC-174](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-174.md) fixed, or refuted with the deciding line

### SEC-175 — Fix security finding (app)
- [ ] [SEC-175](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-175.md) fixed, or refuted with the deciding line

### SEC-176 — Fix security finding (app)
- [ ] [SEC-176](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-176.md) fixed, or refuted with the deciding line

### SEC-177 — Fix security finding (app)
- [ ] [SEC-177](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-177.md) fixed, or refuted with the deciding line

### SEC-178 — Fix security finding (app)
- [ ] [SEC-178](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-178.md) fixed, or refuted with the deciding line

### SEC-179 — Fix security finding (app)
- [ ] [SEC-179](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-179.md) fixed, or refuted with the deciding line

### SEC-180 — Fix security finding (app)
- [ ] [SEC-180](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-180.md) fixed, or refuted with the deciding line

### SEC-181 — Fix security finding (app)
- [ ] [SEC-181](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-181.md) fixed, or refuted with the deciding line

### SEC-182 — Fix security finding (app)
- [ ] [SEC-182](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-182.md) fixed, or refuted with the deciding line

### SEC-183 — Fix security finding (app)
- [ ] [SEC-183](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-183.md) fixed, or refuted with the deciding line

### SEC-184 — Fix security finding (app)
- [ ] [SEC-184](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-184.md) fixed, or refuted with the deciding line

### SEC-185 — Fix security finding (app)
- [ ] [SEC-185](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-185.md) fixed, or refuted with the deciding line

### SEC-186 — Fix security finding (app)
- [ ] [SEC-186](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-186.md) fixed, or refuted with the deciding line

### SEC-187 — Fix security finding (app)
- [ ] [SEC-187](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-187.md) fixed, or refuted with the deciding line

### SEC-188 — Fix security finding (app)
- [ ] [SEC-188](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-188.md) fixed, or refuted with the deciding line

### SEC-189 — Fix security finding (app)
- [ ] [SEC-189](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-189.md) fixed, or refuted with the deciding line

### SEC-190 — Fix security finding (app)
- [ ] [SEC-190](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-190.md) fixed, or refuted with the deciding line

### SEC-191 — Fix security finding (app)
- [ ] [SEC-191](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-191.md) fixed, or refuted with the deciding line

### SEC-192 — Fix security finding (app)
- [ ] [SEC-192](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-192.md) fixed, or refuted with the deciding line

### SEC-193 — Fix security finding (app)
- [ ] [SEC-193](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-193.md) fixed, or refuted with the deciding line

### SEC-194 — Fix security finding (app)
- [ ] [SEC-194](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-194.md) fixed, or refuted with the deciding line

### SEC-195 — Fix security finding (app)
- [ ] [SEC-195](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-195.md) fixed, or refuted with the deciding line

### SEC-196 — Fix security finding (app)
- [ ] [SEC-196](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-196.md) fixed, or refuted with the deciding line

### SEC-197 — Fix security finding (app)
- [ ] [SEC-197](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-197.md) fixed, or refuted with the deciding line

### SEC-198 — Fix security finding (app)
- [ ] [SEC-198](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-198.md) fixed, or refuted with the deciding line

### SEC-199 — Fix security finding (app)
- [ ] [SEC-199](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-199.md) fixed, or refuted with the deciding line

### SEC-200 — Fix security finding (app)
- [ ] [SEC-200](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-200.md) fixed, or refuted with the deciding line

### SEC-201 — Fix security finding (app)
- [ ] [SEC-201](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-201.md) fixed, or refuted with the deciding line

### SEC-202 — Fix security finding (app)
- [ ] [SEC-202](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-202.md) fixed, or refuted with the deciding line

### SEC-203 — Fix security finding (app)
- [ ] [SEC-203](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-203.md) fixed, or refuted with the deciding line

### SEC-204 — Fix security finding (app)
- [ ] [SEC-204](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-204.md) fixed, or refuted with the deciding line

### SEC-205 — Fix security finding (app)
- [ ] [SEC-205](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-205.md) fixed, or refuted with the deciding line

### SEC-206 — Fix security finding (app)
- [ ] [SEC-206](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-206.md) fixed, or refuted with the deciding line

### SEC-207 — Fix security finding (app)
- [ ] [SEC-207](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-207.md) fixed, or refuted with the deciding line

### SEC-208 — Fix security finding (app)
- [ ] [SEC-208](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-208.md) fixed, or refuted with the deciding line

### SEC-209 — Fix security finding (app)
- [ ] [SEC-209](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-209.md) fixed, or refuted with the deciding line

### SEC-210 — Fix security finding (app)
- [ ] [SEC-210](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-210.md) fixed, or refuted with the deciding line

### SEC-211 — Fix security finding (app)
- [ ] [SEC-211](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-211.md) fixed, or refuted with the deciding line

### SEC-212 — Fix security finding (app)
- [ ] [SEC-212](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-212.md) fixed, or refuted with the deciding line

### SEC-213 — Fix security finding (app)
- [ ] [SEC-213](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-213.md) fixed, or refuted with the deciding line

### SEC-214 — Fix security finding (app)
- [ ] [SEC-214](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-214.md) fixed, or refuted with the deciding line

### SEC-215 — Fix security finding (app)
- [ ] [SEC-215](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-215.md) fixed, or refuted with the deciding line

### SEC-216 — Fix security finding (app)
- [ ] [SEC-216](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-216.md) fixed, or refuted with the deciding line

### SEC-217 — Fix security finding (app)
- [ ] [SEC-217](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-217.md) fixed, or refuted with the deciding line

### SEC-218 — Fix security finding (app)
- [ ] [SEC-218](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-218.md) fixed, or refuted with the deciding line

### SEC-219 — Fix security finding (app)
- [ ] [SEC-219](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-219.md) fixed, or refuted with the deciding line

### SEC-220 — Fix security finding (app)
- [ ] [SEC-220](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-220.md) fixed, or refuted with the deciding line

### SEC-221 — Fix security finding (app)
- [ ] [SEC-221](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-221.md) fixed, or refuted with the deciding line

### SEC-222 — Fix security finding (app)
- [ ] [SEC-222](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-222.md) fixed, or refuted with the deciding line

### SEC-223 — Fix security finding (app)
- [ ] [SEC-223](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-223.md) fixed, or refuted with the deciding line

### SEC-224 — Fix security finding (app)
- [ ] [SEC-224](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-224.md) fixed, or refuted with the deciding line

### SEC-225 — Fix security finding (app)
- [ ] [SEC-225](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-225.md) fixed, or refuted with the deciding line

### SEC-226 — Fix security finding (app)
- [ ] [SEC-226](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-226.md) fixed, or refuted with the deciding line

### SEC-227 — Fix security finding (app)
- [ ] [SEC-227](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-227.md) fixed, or refuted with the deciding line

### SEC-228 — Fix security finding (app)
- [ ] [SEC-228](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-228.md) fixed, or refuted with the deciding line

### SEC-229 — Fix security finding (app)
- [ ] [SEC-229](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-229.md) fixed, or refuted with the deciding line

### SEC-230 — Fix security finding (app)
- [ ] [SEC-230](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-230.md) fixed, or refuted with the deciding line

### SEC-231 — Fix security finding (app)
- [ ] [SEC-231](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-231.md) fixed, or refuted with the deciding line

### SEC-232 — Fix security finding (app)
- [ ] [SEC-232](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-232.md) fixed, or refuted with the deciding line

### SEC-233 — Fix security finding (app)
- [ ] [SEC-233](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-233.md) fixed, or refuted with the deciding line

### SEC-234 — Fix security finding (app)
- [ ] [SEC-234](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-234.md) fixed, or refuted with the deciding line

### SEC-235 — Fix security finding (app)
- [ ] [SEC-235](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-235.md) fixed, or refuted with the deciding line

### SEC-236 — Fix security finding (app)
- [ ] [SEC-236](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-236.md) fixed, or refuted with the deciding line

### SEC-237 — Fix security finding (app)
- [ ] [SEC-237](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-237.md) fixed, or refuted with the deciding line

### SEC-238 — Fix security finding (app)
- [ ] [SEC-238](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-238.md) fixed, or refuted with the deciding line

### SEC-239 — Fix security finding (app)
- [ ] [SEC-239](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-239.md) fixed, or refuted with the deciding line

### SEC-240 — Fix security finding (landing)
- [ ] [SEC-240](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-240.md) fixed, or refuted with the deciding line

### SEC-241 — Fix security finding (landing)
- [ ] [SEC-241](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-241.md) fixed, or refuted with the deciding line

### SEC-242 — Fix security finding (deploy)
- [ ] [SEC-242](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-242.md) fixed, or refuted with the deciding line

### SEC-243 — Fix security finding (deploy)
- [ ] [SEC-243](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-243.md) fixed, or refuted with the deciding line

### SEC-244 — Fix security finding (scripts)
- [ ] [SEC-244](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-244.md) fixed, or refuted with the deciding line

### SEC-245 — Fix security finding (scripts)
- [ ] [SEC-245](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-245.md) fixed, or refuted with the deciding line

### SEC-246 — Fix security finding (scripts)
- [ ] [SEC-246](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-246.md) fixed, or refuted with the deciding line

### SEC-247 — Fix security finding (scripts)
- [ ] [SEC-247](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-247.md) fixed, or refuted with the deciding line

### SEC-248 — Fix security finding (agent-tooling)
- [ ] [SEC-248](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-248.md) fixed, or refuted with the deciding line

### SEC-249 — Fix security finding (api)
- [ ] [SEC-249](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-249.md) fixed, or refuted with the deciding line

### SEC-250 — Fix security finding (api)
- [ ] [SEC-250](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-250.md) fixed, or refuted with the deciding line

### SEC-251 — Fix security finding (api)
- [ ] [SEC-251](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-251.md) fixed, or refuted with the deciding line

### SEC-252 — Fix security finding (api)
- [ ] [SEC-252](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-252.md) fixed, or refuted with the deciding line

### SEC-253 — Fix security finding (api)
- [ ] [SEC-253](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-253.md) fixed, or refuted with the deciding line

### SEC-254 — Fix security finding (api)
- [ ] [SEC-254](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-254.md) fixed, or refuted with the deciding line

### SEC-255 — Fix security finding (api)
- [ ] [SEC-255](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-255.md) fixed, or refuted with the deciding line

### SEC-256 — Fix security finding (api)
- [ ] [SEC-256](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-256.md) fixed, or refuted with the deciding line

### SEC-257 — Fix security finding (api)
- [ ] [SEC-257](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-257.md) fixed, or refuted with the deciding line

### SEC-258 — Fix security finding (api)
- [ ] [SEC-258](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-258.md) fixed, or refuted with the deciding line

### SEC-259 — Fix security finding (api)
- [ ] [SEC-259](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-259.md) fixed, or refuted with the deciding line

### SEC-260 — Fix security finding (api)
- [ ] [SEC-260](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-260.md) fixed, or refuted with the deciding line

### SEC-261 — Fix security finding (app)
- [ ] [SEC-261](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-261.md) fixed, or refuted with the deciding line

### SEC-262 — Fix security finding (app)
- [ ] [SEC-262](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-262.md) fixed, or refuted with the deciding line

### SEC-263 — Fix security finding (app)
- [ ] [SEC-263](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-263.md) fixed, or refuted with the deciding line

### SEC-264 — Fix security finding (app)
- [ ] [SEC-264](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-264.md) fixed, or refuted with the deciding line

### SEC-265 — Fix security finding (app)
- [ ] [SEC-265](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-265.md) fixed, or refuted with the deciding line

### SEC-266 — Fix security finding (app)
- [ ] [SEC-266](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-266.md) fixed, or refuted with the deciding line

### SEC-267 — Fix security finding (app)
- [ ] [SEC-267](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-267.md) fixed, or refuted with the deciding line

### SEC-268 — Fix security finding (app)
- [ ] [SEC-268](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-268.md) fixed, or refuted with the deciding line

### SEC-269 — Fix security finding (app)
- [ ] [SEC-269](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-269.md) fixed, or refuted with the deciding line

### SEC-270 — Fix security finding (app)
- [ ] [SEC-270](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-270.md) fixed, or refuted with the deciding line

### SEC-271 — Fix security finding (app)
- [ ] [SEC-271](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-271.md) fixed, or refuted with the deciding line

### SEC-272 — Fix security finding (app)
- [ ] [SEC-272](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-272.md) fixed, or refuted with the deciding line

### SEC-273 — Fix security finding (app)
- [ ] [SEC-273](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-273.md) fixed, or refuted with the deciding line

### SEC-274 — Fix security finding (app)
- [ ] [SEC-274](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-274.md) fixed, or refuted with the deciding line

### SEC-275 — Fix security finding (app)
- [ ] [SEC-275](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-275.md) fixed, or refuted with the deciding line

### SEC-276 — Fix security finding (app)
- [ ] [SEC-276](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-276.md) fixed, or refuted with the deciding line

### SEC-277 — Fix security finding (app)
- [ ] [SEC-277](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-277.md) fixed, or refuted with the deciding line

### SEC-278 — Fix security finding (app)
- [ ] [SEC-278](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-278.md) fixed, or refuted with the deciding line

### SEC-279 — Fix security finding (app)
- [ ] [SEC-279](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-279.md) fixed, or refuted with the deciding line

### SEC-280 — Fix security finding (app)
- [ ] [SEC-280](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-280.md) fixed, or refuted with the deciding line

### SEC-281 — Fix security finding (app)
- [ ] [SEC-281](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-281.md) fixed, or refuted with the deciding line

### SEC-282 — Fix security finding (app)
- [ ] [SEC-282](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-282.md) fixed, or refuted with the deciding line

### SEC-283 — Fix security finding (app)
- [ ] [SEC-283](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-283.md) fixed, or refuted with the deciding line

### SEC-284 — Fix security finding (app)
- [ ] [SEC-284](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-284.md) fixed, or refuted with the deciding line

### SEC-285 — Fix security finding (landing)
- [ ] [SEC-285](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-285.md) fixed, or refuted with the deciding line

### SEC-286 — Fix security finding (landing)
- [ ] [SEC-286](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-286.md) fixed, or refuted with the deciding line

### SEC-287 — Fix security finding (deploy)
- [ ] [SEC-287](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-287.md) fixed, or refuted with the deciding line

### SEC-288 — Fix security finding (scripts)
- [ ] [SEC-288](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-288.md) fixed, or refuted with the deciding line

### SEC-289 — Fix security finding (agent-tooling)
- [ ] [SEC-289](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-289.md) fixed, or refuted with the deciding line

### SEC-290 — Fix security finding (agent-tooling)
- [ ] [SEC-290](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-290.md) fixed, or refuted with the deciding line

### SEC-291 — Fix security finding (agent-tooling)
- [ ] [SEC-291](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-291.md) fixed, or refuted with the deciding line

### SEC-292 — Fix security finding (ci)
- [ ] [SEC-292](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-292.md) fixed, or refuted with the deciding line

### SEC-293 — Fix security finding (ci)
- [ ] [SEC-293](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-293.md) fixed, or refuted with the deciding line

### SEC-294 — Fix security finding (ci)
- [ ] [SEC-294](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-294.md) fixed, or refuted with the deciding line

### SEC-295 — Fix security finding (ci)
- [ ] [SEC-295](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-295.md) fixed, or refuted with the deciding line

### SEC-296 — Fix security finding (repo)
- [ ] [SEC-296](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-296.md) fixed, or refuted with the deciding line

### SEC-297 — Fix security finding (api)
- [ ] [SEC-297](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-297.md) fixed, or refuted with the deciding line

### SEC-298 — Fix security finding (api)
- [ ] [SEC-298](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-298.md) fixed, or refuted with the deciding line

### SEC-299 — Fix security finding (api)
- [ ] [SEC-299](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-299.md) fixed, or refuted with the deciding line

### SEC-300 — Fix security finding (api)
- [ ] [SEC-300](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-300.md) fixed, or refuted with the deciding line

### SEC-301 — Fix security finding (api)
- [ ] [SEC-301](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-301.md) fixed, or refuted with the deciding line

### SEC-302 — Fix security finding (api)
- [ ] [SEC-302](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-302.md) fixed, or refuted with the deciding line

### SEC-303 — Fix security finding (api)
- [ ] [SEC-303](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-303.md) fixed, or refuted with the deciding line

### SEC-304 — Fix security finding (api)
- [ ] [SEC-304](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-304.md) fixed, or refuted with the deciding line

### SEC-305 — Fix security finding (api)
- [ ] [SEC-305](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-305.md) fixed, or refuted with the deciding line

### SEC-306 — Fix security finding (api)
- [ ] [SEC-306](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-306.md) fixed, or refuted with the deciding line

### SEC-307 — Fix security finding (api)
- [ ] [SEC-307](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-307.md) fixed, or refuted with the deciding line

### SEC-308 — Fix security finding (api)
- [ ] [SEC-308](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-308.md) fixed, or refuted with the deciding line

### SEC-309 — Fix security finding (api)
- [ ] [SEC-309](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-309.md) fixed, or refuted with the deciding line

### SEC-310 — Fix security finding (api)
- [ ] [SEC-310](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-310.md) fixed, or refuted with the deciding line

### SEC-311 — Fix security finding (api)
- [ ] [SEC-311](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-311.md) fixed, or refuted with the deciding line

### SEC-312 — Fix security finding (api)
- [ ] [SEC-312](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-312.md) fixed, or refuted with the deciding line

### SEC-313 — Fix security finding (api)
- [ ] [SEC-313](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-313.md) fixed, or refuted with the deciding line

### SEC-314 — Fix security finding (api)
- [ ] [SEC-314](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-314.md) fixed, or refuted with the deciding line

### SEC-315 — Fix security finding (api)
- [ ] [SEC-315](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-315.md) fixed, or refuted with the deciding line

### SEC-316 — Fix security finding (api)
- [ ] [SEC-316](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-316.md) fixed, or refuted with the deciding line

### SEC-317 — Fix security finding (api)
- [ ] [SEC-317](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-317.md) fixed, or refuted with the deciding line

### SEC-318 — Fix security finding (api)
- [ ] [SEC-318](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-318.md) fixed, or refuted with the deciding line

### SEC-319 — Fix security finding (api)
- [ ] [SEC-319](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-319.md) fixed, or refuted with the deciding line

### SEC-320 — Fix security finding (api)
- [ ] [SEC-320](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-320.md) fixed, or refuted with the deciding line

### SEC-321 — Fix security finding (api)
- [ ] [SEC-321](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-321.md) fixed, or refuted with the deciding line

### SEC-322 — Fix security finding (api)
- [ ] [SEC-322](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-322.md) fixed, or refuted with the deciding line

### SEC-323 — Fix security finding (api)
- [ ] [SEC-323](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-323.md) fixed, or refuted with the deciding line

### SEC-324 — Fix security finding (api)
- [ ] [SEC-324](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-324.md) fixed, or refuted with the deciding line

### SEC-325 — Fix security finding (api)
- [ ] [SEC-325](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-325.md) fixed, or refuted with the deciding line

### SEC-326 — Fix security finding (api)
- [ ] [SEC-326](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-326.md) fixed, or refuted with the deciding line

### SEC-327 — Fix security finding (api)
- [ ] [SEC-327](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-327.md) fixed, or refuted with the deciding line

### SEC-328 — Fix security finding (api)
- [ ] [SEC-328](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-328.md) fixed, or refuted with the deciding line

### SEC-329 — Fix security finding (api)
- [ ] [SEC-329](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-329.md) fixed, or refuted with the deciding line

### SEC-330 — Fix security finding (api)
- [ ] [SEC-330](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-330.md) fixed, or refuted with the deciding line

### SEC-331 — Fix security finding (api)
- [ ] [SEC-331](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-331.md) fixed, or refuted with the deciding line

### SEC-332 — Fix security finding (api)
- [ ] [SEC-332](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-332.md) fixed, or refuted with the deciding line

### SEC-333 — Fix security finding (api)
- [ ] [SEC-333](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-333.md) fixed, or refuted with the deciding line

### SEC-334 — Fix security finding (api)
- [ ] [SEC-334](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-334.md) fixed, or refuted with the deciding line

### SEC-335 — Fix security finding (api)
- [ ] [SEC-335](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-335.md) fixed, or refuted with the deciding line

### SEC-336 — Fix security finding (api)
- [ ] [SEC-336](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-336.md) fixed, or refuted with the deciding line

### SEC-337 — Fix security finding (api)
- [ ] [SEC-337](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-337.md) fixed, or refuted with the deciding line

### SEC-338 — Fix security finding (api)
- [ ] [SEC-338](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-338.md) fixed, or refuted with the deciding line

### SEC-339 — Fix security finding (api)
- [ ] [SEC-339](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-339.md) fixed, or refuted with the deciding line

### SEC-340 — Fix security finding (api)
- [ ] [SEC-340](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-340.md) fixed, or refuted with the deciding line

### SEC-341 — Fix security finding (api)
- [ ] [SEC-341](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-341.md) fixed, or refuted with the deciding line

### SEC-342 — Fix security finding (api)
- [ ] [SEC-342](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-342.md) fixed, or refuted with the deciding line

### SEC-343 — Fix security finding (api)
- [ ] [SEC-343](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-343.md) fixed, or refuted with the deciding line

### SEC-344 — Fix security finding (api)
- [ ] [SEC-344](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-344.md) fixed, or refuted with the deciding line

### SEC-345 — Fix security finding (api)
- [ ] [SEC-345](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-345.md) fixed, or refuted with the deciding line

### SEC-346 — Fix security finding (api)
- [ ] [SEC-346](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-346.md) fixed, or refuted with the deciding line

### SEC-347 — Fix security finding (api)
- [ ] [SEC-347](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-347.md) fixed, or refuted with the deciding line

### SEC-348 — Fix security finding (api)
- [ ] [SEC-348](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-348.md) fixed, or refuted with the deciding line

### SEC-349 — Fix security finding (api)
- [ ] [SEC-349](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-349.md) fixed, or refuted with the deciding line

### SEC-350 — Fix security finding (api)
- [ ] [SEC-350](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-350.md) fixed, or refuted with the deciding line

### SEC-351 — Fix security finding (api)
- [ ] [SEC-351](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-351.md) fixed, or refuted with the deciding line

### SEC-352 — Fix security finding (api)
- [ ] [SEC-352](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-352.md) fixed, or refuted with the deciding line

### SEC-353 — Fix security finding (api)
- [ ] [SEC-353](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-353.md) fixed, or refuted with the deciding line

### SEC-354 — Fix security finding (api)
- [ ] [SEC-354](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-354.md) fixed, or refuted with the deciding line

### SEC-355 — Fix security finding (api)
- [ ] [SEC-355](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-355.md) fixed, or refuted with the deciding line

### SEC-356 — Fix security finding (api)
- [ ] [SEC-356](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-356.md) fixed, or refuted with the deciding line

### SEC-357 — Fix security finding (api)
- [ ] [SEC-357](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-357.md) fixed, or refuted with the deciding line

### SEC-358 — Fix security finding (api)
- [ ] [SEC-358](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-358.md) fixed, or refuted with the deciding line

### SEC-359 — Fix security finding (app)
- [ ] [SEC-359](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-359.md) fixed, or refuted with the deciding line

### SEC-360 — Fix security finding (app)
- [ ] [SEC-360](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-360.md) fixed, or refuted with the deciding line

### SEC-361 — Fix security finding (app)
- [ ] [SEC-361](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-361.md) fixed, or refuted with the deciding line

### SEC-362 — Fix security finding (app)
- [ ] [SEC-362](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-362.md) fixed, or refuted with the deciding line

### SEC-363 — Fix security finding (app)
- [ ] [SEC-363](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-363.md) fixed, or refuted with the deciding line

### SEC-364 — Fix security finding (app)
- [ ] [SEC-364](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-364.md) fixed, or refuted with the deciding line

### SEC-365 — Fix security finding (app)
- [ ] [SEC-365](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-365.md) fixed, or refuted with the deciding line

### SEC-366 — Fix security finding (app)
- [ ] [SEC-366](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-366.md) fixed, or refuted with the deciding line

### SEC-367 — Fix security finding (app)
- [ ] [SEC-367](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-367.md) fixed, or refuted with the deciding line

### SEC-368 — Fix security finding (app)
- [ ] [SEC-368](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-368.md) fixed, or refuted with the deciding line

### SEC-369 — Fix security finding (app)
- [ ] [SEC-369](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-369.md) fixed, or refuted with the deciding line

### SEC-370 — Fix security finding (app)
- [ ] [SEC-370](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-370.md) fixed, or refuted with the deciding line

### SEC-371 — Fix security finding (app)
- [ ] [SEC-371](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-371.md) fixed, or refuted with the deciding line

### SEC-372 — Fix security finding (app)
- [ ] [SEC-372](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-372.md) fixed, or refuted with the deciding line

### SEC-373 — Fix security finding (app)
- [ ] [SEC-373](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-373.md) fixed, or refuted with the deciding line

### SEC-374 — Fix security finding (app)
- [ ] [SEC-374](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-374.md) fixed, or refuted with the deciding line

### SEC-375 — Fix security finding (app)
- [ ] [SEC-375](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-375.md) fixed, or refuted with the deciding line

### SEC-376 — Fix security finding (app)
- [ ] [SEC-376](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-376.md) fixed, or refuted with the deciding line

### SEC-377 — Fix security finding (app)
- [ ] [SEC-377](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-377.md) fixed, or refuted with the deciding line

### SEC-378 — Fix security finding (app)
- [ ] [SEC-378](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-378.md) fixed, or refuted with the deciding line

### SEC-379 — Fix security finding (app)
- [ ] [SEC-379](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-379.md) fixed, or refuted with the deciding line

### SEC-380 — Fix security finding (app)
- [ ] [SEC-380](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-380.md) fixed, or refuted with the deciding line

### SEC-381 — Fix security finding (app)
- [ ] [SEC-381](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-381.md) fixed, or refuted with the deciding line

### SEC-382 — Fix security finding (app)
- [ ] [SEC-382](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-382.md) fixed, or refuted with the deciding line

### SEC-383 — Fix security finding (app)
- [ ] [SEC-383](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-383.md) fixed, or refuted with the deciding line

### SEC-384 — Fix security finding (app)
- [ ] [SEC-384](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-384.md) fixed, or refuted with the deciding line

### SEC-385 — Fix security finding (app)
- [ ] [SEC-385](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-385.md) fixed, or refuted with the deciding line

### SEC-386 — Fix security finding (app)
- [ ] [SEC-386](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-386.md) fixed, or refuted with the deciding line

### SEC-387 — Fix security finding (app)
- [ ] [SEC-387](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-387.md) fixed, or refuted with the deciding line

### SEC-388 — Fix security finding (app)
- [ ] [SEC-388](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-388.md) fixed, or refuted with the deciding line

### SEC-389 — Fix security finding (app)
- [ ] [SEC-389](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-389.md) fixed, or refuted with the deciding line

### SEC-390 — Fix security finding (app)
- [ ] [SEC-390](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-390.md) fixed, or refuted with the deciding line

### SEC-391 — Fix security finding (app)
- [ ] [SEC-391](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-391.md) fixed, or refuted with the deciding line

### SEC-392 — Fix security finding (app)
- [ ] [SEC-392](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-392.md) fixed, or refuted with the deciding line

### SEC-393 — Fix security finding (app)
- [ ] [SEC-393](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-393.md) fixed, or refuted with the deciding line

### SEC-394 — Fix security finding (app)
- [ ] [SEC-394](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-394.md) fixed, or refuted with the deciding line

### SEC-395 — Fix security finding (app)
- [ ] [SEC-395](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-395.md) fixed, or refuted with the deciding line

### SEC-396 — Fix security finding (app)
- [ ] [SEC-396](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-396.md) fixed, or refuted with the deciding line

### SEC-397 — Fix security finding (app)
- [ ] [SEC-397](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-397.md) fixed, or refuted with the deciding line

### SEC-398 — Fix security finding (app)
- [ ] [SEC-398](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-398.md) fixed, or refuted with the deciding line

### SEC-399 — Fix security finding (app)
- [ ] [SEC-399](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-399.md) fixed, or refuted with the deciding line

### SEC-400 — Fix security finding (app)
- [ ] [SEC-400](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-400.md) fixed, or refuted with the deciding line

### SEC-401 — Fix security finding (app)
- [ ] [SEC-401](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-401.md) fixed, or refuted with the deciding line

### SEC-402 — Fix security finding (app)
- [ ] [SEC-402](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-402.md) fixed, or refuted with the deciding line

### SEC-403 — Fix security finding (app)
- [ ] [SEC-403](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-403.md) fixed, or refuted with the deciding line

### SEC-404 — Fix security finding (app)
- [ ] [SEC-404](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-404.md) fixed, or refuted with the deciding line

### SEC-405 — Fix security finding (app)
- [ ] [SEC-405](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-405.md) fixed, or refuted with the deciding line

### SEC-406 — Fix security finding (app)
- [ ] [SEC-406](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-406.md) fixed, or refuted with the deciding line

### SEC-407 — Fix security finding (app)
- [ ] [SEC-407](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-407.md) fixed, or refuted with the deciding line

### SEC-408 — Fix security finding (app)
- [ ] [SEC-408](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-408.md) fixed, or refuted with the deciding line

### SEC-409 — Fix security finding (app)
- [ ] [SEC-409](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-409.md) fixed, or refuted with the deciding line

### SEC-410 — Fix security finding (app)
- [ ] [SEC-410](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-410.md) fixed, or refuted with the deciding line

### SEC-411 — Fix security finding (app)
- [ ] [SEC-411](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-411.md) fixed, or refuted with the deciding line

### SEC-412 — Fix security finding (app)
- [ ] [SEC-412](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-412.md) fixed, or refuted with the deciding line

### SEC-413 — Fix security finding (app)
- [ ] [SEC-413](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-413.md) fixed, or refuted with the deciding line

### SEC-414 — Fix security finding (app)
- [ ] [SEC-414](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-414.md) fixed, or refuted with the deciding line

### SEC-415 — Fix security finding (app)
- [ ] [SEC-415](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-415.md) fixed, or refuted with the deciding line

### SEC-416 — Fix security finding (app)
- [ ] [SEC-416](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-416.md) fixed, or refuted with the deciding line

### SEC-417 — Fix security finding (app)
- [ ] [SEC-417](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-417.md) fixed, or refuted with the deciding line

### SEC-418 — Fix security finding (app)
- [ ] [SEC-418](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-418.md) fixed, or refuted with the deciding line

### SEC-419 — Fix security finding (app)
- [ ] [SEC-419](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-419.md) fixed, or refuted with the deciding line

### SEC-420 — Fix security finding (app)
- [ ] [SEC-420](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-420.md) fixed, or refuted with the deciding line

### SEC-421 — Fix security finding (app)
- [ ] [SEC-421](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-421.md) fixed, or refuted with the deciding line

### SEC-422 — Fix security finding (app)
- [ ] [SEC-422](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-422.md) fixed, or refuted with the deciding line

### SEC-423 — Fix security finding (app)
- [ ] [SEC-423](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-423.md) fixed, or refuted with the deciding line

### SEC-424 — Fix security finding (app)
- [ ] [SEC-424](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-424.md) fixed, or refuted with the deciding line

### SEC-425 — Fix security finding (app)
- [ ] [SEC-425](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-425.md) fixed, or refuted with the deciding line

### SEC-426 — Fix security finding (app)
- [ ] [SEC-426](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-426.md) fixed, or refuted with the deciding line

### SEC-427 — Fix security finding (app)
- [ ] [SEC-427](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-427.md) fixed, or refuted with the deciding line

### SEC-428 — Fix security finding (app)
- [ ] [SEC-428](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-428.md) fixed, or refuted with the deciding line

### SEC-429 — Fix security finding (app)
- [ ] [SEC-429](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-429.md) fixed, or refuted with the deciding line

### SEC-430 — Fix security finding (app)
- [ ] [SEC-430](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-430.md) fixed, or refuted with the deciding line

### SEC-431 — Fix security finding (app)
- [ ] [SEC-431](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-431.md) fixed, or refuted with the deciding line

### SEC-432 — Fix security finding (app)
- [ ] [SEC-432](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-432.md) fixed, or refuted with the deciding line

### SEC-433 — Fix security finding (app)
- [ ] [SEC-433](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-433.md) fixed, or refuted with the deciding line

### SEC-434 — Fix security finding (app)
- [ ] [SEC-434](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-434.md) fixed, or refuted with the deciding line

### SEC-435 — Fix security finding (app)
- [ ] [SEC-435](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-435.md) fixed, or refuted with the deciding line

### SEC-436 — Fix security finding (app)
- [ ] [SEC-436](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-436.md) fixed, or refuted with the deciding line

### SEC-437 — Fix security finding (app)
- [ ] [SEC-437](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-437.md) fixed, or refuted with the deciding line

### SEC-438 — Fix security finding (app)
- [ ] [SEC-438](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-438.md) fixed, or refuted with the deciding line

### SEC-439 — Fix security finding (app)
- [ ] [SEC-439](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-439.md) fixed, or refuted with the deciding line

### SEC-440 — Fix security finding (app)
- [ ] [SEC-440](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-440.md) fixed, or refuted with the deciding line

### SEC-441 — Fix security finding (app)
- [ ] [SEC-441](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-441.md) fixed, or refuted with the deciding line

### SEC-442 — Fix security finding (app)
- [ ] [SEC-442](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-442.md) fixed, or refuted with the deciding line

### SEC-443 — Fix security finding (app)
- [ ] [SEC-443](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-443.md) fixed, or refuted with the deciding line

### SEC-444 — Fix security finding (app)
- [ ] [SEC-444](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-444.md) fixed, or refuted with the deciding line

### SEC-445 — Fix security finding (app)
- [ ] [SEC-445](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-445.md) fixed, or refuted with the deciding line

### SEC-446 — Fix security finding (app)
- [ ] [SEC-446](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-446.md) fixed, or refuted with the deciding line

### SEC-447 — Fix security finding (app)
- [ ] [SEC-447](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-447.md) fixed, or refuted with the deciding line

### SEC-448 — Fix security finding (app)
- [ ] [SEC-448](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-448.md) fixed, or refuted with the deciding line

### SEC-449 — Fix security finding (app)
- [ ] [SEC-449](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-449.md) fixed, or refuted with the deciding line

### SEC-450 — Fix security finding (app)
- [ ] [SEC-450](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-450.md) fixed, or refuted with the deciding line

### SEC-451 — Fix security finding (app)
- [ ] [SEC-451](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-451.md) fixed, or refuted with the deciding line

### SEC-452 — Fix security finding (app)
- [ ] [SEC-452](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-452.md) fixed, or refuted with the deciding line

### SEC-453 — Fix security finding (app)
- [ ] [SEC-453](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-453.md) fixed, or refuted with the deciding line

### SEC-454 — Fix security finding (app)
- [ ] [SEC-454](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-454.md) fixed, or refuted with the deciding line

### SEC-455 — Fix security finding (app)
- [ ] [SEC-455](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-455.md) fixed, or refuted with the deciding line

### SEC-456 — Fix security finding (app)
- [ ] [SEC-456](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-456.md) fixed, or refuted with the deciding line

### SEC-457 — Fix security finding (app)
- [ ] [SEC-457](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-457.md) fixed, or refuted with the deciding line

### SEC-458 — Fix security finding (app)
- [ ] [SEC-458](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-458.md) fixed, or refuted with the deciding line

### SEC-459 — Fix security finding (app)
- [ ] [SEC-459](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-459.md) fixed, or refuted with the deciding line

### SEC-460 — Fix security finding (app)
- [ ] [SEC-460](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-460.md) fixed, or refuted with the deciding line

### SEC-461 — Fix security finding (app)
- [ ] [SEC-461](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-461.md) fixed, or refuted with the deciding line

### SEC-462 — Fix security finding (app)
- [ ] [SEC-462](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-462.md) fixed, or refuted with the deciding line

### SEC-463 — Fix security finding (app)
- [ ] [SEC-463](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-463.md) fixed, or refuted with the deciding line

### SEC-464 — Fix security finding (app)
- [ ] [SEC-464](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-464.md) fixed, or refuted with the deciding line

### SEC-465 — Fix security finding (app)
- [ ] [SEC-465](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-465.md) fixed, or refuted with the deciding line

### SEC-466 — Fix security finding (app)
- [ ] [SEC-466](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-466.md) fixed, or refuted with the deciding line

### SEC-467 — Fix security finding (app)
- [ ] [SEC-467](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-467.md) fixed, or refuted with the deciding line

### SEC-468 — Fix security finding (app)
- [ ] [SEC-468](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-468.md) fixed, or refuted with the deciding line

### SEC-469 — Fix security finding (app)
- [ ] [SEC-469](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-469.md) fixed, or refuted with the deciding line

### SEC-470 — Fix security finding (app)
- [ ] [SEC-470](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-470.md) fixed, or refuted with the deciding line

### SEC-471 — Fix security finding (app)
- [ ] [SEC-471](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-471.md) fixed, or refuted with the deciding line

### SEC-472 — Fix security finding (app)
- [ ] [SEC-472](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-472.md) fixed, or refuted with the deciding line

### SEC-473 — Fix security finding (app)
- [ ] [SEC-473](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-473.md) fixed, or refuted with the deciding line

### SEC-474 — Fix security finding (landing)
- [ ] [SEC-474](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-474.md) fixed, or refuted with the deciding line

### SEC-475 — Fix security finding (landing)
- [ ] [SEC-475](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-475.md) fixed, or refuted with the deciding line

### SEC-476 — Fix security finding (landing)
- [ ] [SEC-476](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-476.md) fixed, or refuted with the deciding line

### SEC-477 — Fix security finding (deploy)
- [ ] [SEC-477](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-477.md) fixed, or refuted with the deciding line

### SEC-478 — Fix security finding (scripts)
- [ ] [SEC-478](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-478.md) fixed, or refuted with the deciding line

### SEC-479 — Fix security finding (scripts)
- [ ] [SEC-479](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-479.md) fixed, or refuted with the deciding line

### SEC-480 — Fix security finding (agent-tooling)
- [ ] [SEC-480](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-480.md) fixed, or refuted with the deciding line

### SEC-481 — Fix security finding (agent-tooling)
- [ ] [SEC-481](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-481.md) fixed, or refuted with the deciding line

### SEC-482 — Fix security finding (agent-tooling)
- [ ] [SEC-482](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-482.md) fixed, or refuted with the deciding line

### SEC-483 — Fix security finding (agent-tooling)
- [ ] [SEC-483](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-483.md) fixed, or refuted with the deciding line

### SEC-484 — Fix security finding (ci)
- [ ] [SEC-484](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-484.md) fixed, or refuted with the deciding line

### SEC-485 — Fix security finding (api)
- [ ] [SEC-485](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-485.md) fixed, or refuted with the deciding line

### SEC-486 — Fix security finding (api)
- [ ] [SEC-486](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-486.md) fixed, or refuted with the deciding line

### SEC-487 — Fix security finding (app)
- [ ] [SEC-487](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-487.md) fixed, or refuted with the deciding line

### SEC-488 — Fix security finding (app)
- [ ] [SEC-488](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-488.md) fixed, or refuted with the deciding line

### SEC-489 — Fix security finding (app)
- [ ] [SEC-489](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-489.md) fixed, or refuted with the deciding line

### SEC-490 — Fix security finding (app)
- [ ] [SEC-490](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-490.md) fixed, or refuted with the deciding line

### SEC-491 — Fix security finding (app)
- [ ] [SEC-491](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-491.md) fixed, or refuted with the deciding line

### SEC-492 — Fix security finding (app)
- [ ] [SEC-492](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-492.md) fixed, or refuted with the deciding line

### SEC-493 — Fix security finding (app)
- [ ] [SEC-493](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-493.md) fixed, or refuted with the deciding line

### SEC-494 — Fix security finding (app)
- [ ] [SEC-494](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-494.md) fixed, or refuted with the deciding line

### SEC-495 — Fix security finding (app)
- [ ] [SEC-495](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-495.md) fixed, or refuted with the deciding line

### SEC-496 — Fix security finding (app)
- [ ] [SEC-496](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-496.md) fixed, or refuted with the deciding line

### SEC-497 — Fix security finding (app)
- [ ] [SEC-497](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-497.md) fixed, or refuted with the deciding line

### SEC-498 — Fix security finding (app)
- [ ] [SEC-498](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-498.md) fixed, or refuted with the deciding line

### SEC-499 — Fix security finding (app)
- [ ] [SEC-499](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-499.md) fixed, or refuted with the deciding line

### SEC-500 — Fix security finding (app)
- [ ] [SEC-500](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-500.md) fixed, or refuted with the deciding line

### SEC-501 — Fix security finding (app)
- [ ] [SEC-501](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-501.md) fixed, or refuted with the deciding line

### SEC-502 — Fix security finding (app)
- [ ] [SEC-502](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-502.md) fixed, or refuted with the deciding line

### SEC-503 — Fix security finding (app)
- [ ] [SEC-503](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-503.md) fixed, or refuted with the deciding line

### SEC-504 — Fix security finding (app)
- [ ] [SEC-504](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-504.md) fixed, or refuted with the deciding line

### SEC-505 — Fix security finding (app)
- [ ] [SEC-505](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-505.md) fixed, or refuted with the deciding line

### SEC-506 — Fix security finding (app)
- [ ] [SEC-506](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-506.md) fixed, or refuted with the deciding line

### SEC-507 — Fix security finding (app)
- [ ] [SEC-507](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-507.md) fixed, or refuted with the deciding line

### SEC-508 — Fix security finding (app)
- [ ] [SEC-508](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-508.md) fixed, or refuted with the deciding line

### SEC-509 — Fix security finding (app)
- [ ] [SEC-509](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-509.md) fixed, or refuted with the deciding line

### SEC-510 — Fix security finding (app)
- [ ] [SEC-510](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-510.md) fixed, or refuted with the deciding line

### SEC-511 — Fix security finding (app)
- [ ] [SEC-511](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-511.md) fixed, or refuted with the deciding line

### SEC-512 — Fix security finding (app)
- [ ] [SEC-512](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-512.md) fixed, or refuted with the deciding line

### SEC-513 — Fix security finding (app)
- [ ] [SEC-513](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-513.md) fixed, or refuted with the deciding line

### SEC-514 — Fix security finding (app)
- [ ] [SEC-514](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-514.md) fixed, or refuted with the deciding line

### SEC-515 — Fix security finding (app)
- [ ] [SEC-515](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-515.md) fixed, or refuted with the deciding line

### SEC-516 — Fix security finding (app)
- [ ] [SEC-516](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-516.md) fixed, or refuted with the deciding line

### SEC-517 — Fix security finding (app)
- [ ] [SEC-517](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-517.md) fixed, or refuted with the deciding line

### SEC-518 — Fix security finding (app)
- [ ] [SEC-518](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-518.md) fixed, or refuted with the deciding line

### SEC-519 — Fix security finding (app)
- [ ] [SEC-519](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-519.md) fixed, or refuted with the deciding line

### SEC-520 — Fix security finding (app)
- [ ] [SEC-520](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-520.md) fixed, or refuted with the deciding line

### SEC-521 — Fix security finding (app)
- [ ] [SEC-521](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-521.md) fixed, or refuted with the deciding line

### SEC-522 — Fix security finding (app)
- [ ] [SEC-522](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-522.md) fixed, or refuted with the deciding line

### SEC-523 — Fix security finding (app)
- [ ] [SEC-523](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-523.md) fixed, or refuted with the deciding line

### SEC-524 — Fix security finding (app)
- [ ] [SEC-524](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-524.md) fixed, or refuted with the deciding line

### SEC-525 — Fix security finding (app)
- [ ] [SEC-525](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-525.md) fixed, or refuted with the deciding line

### SEC-526 — Fix security finding (app)
- [ ] [SEC-526](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-526.md) fixed, or refuted with the deciding line

### SEC-527 — Fix security finding (app)
- [ ] [SEC-527](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-527.md) fixed, or refuted with the deciding line

### SEC-528 — Fix security finding (app)
- [ ] [SEC-528](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-528.md) fixed, or refuted with the deciding line

### SEC-529 — Fix security finding (landing)
- [ ] [SEC-529](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-529.md) fixed, or refuted with the deciding line

### SEC-530 — Fix security finding (repo)
- [ ] [SEC-530](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-530.md) fixed, or refuted with the deciding line

### SEC-531 — Fix security finding (scripts)
- [ ] [SEC-531](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-531.md) fixed, or refuted with the deciding line

### SEC-532 — Fix security finding (ci)
- [ ] [SEC-532](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-532.md) fixed, or refuted with the deciding line

### SEC-533 — Fix security finding (ci)
- [ ] [SEC-533](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-533.md) fixed, or refuted with the deciding line

### SEC-534 — Fix security finding (app)
- [ ] [SEC-534](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-534.md) fixed, or refuted with the deciding line

### SEC-535 — Fix security finding (agent-tooling)
- [ ] [SEC-535](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-535.md) fixed, or refuted with the deciding line

### SEC-536 — Fix security finding (api)
- [ ] [SEC-536](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-536.md) fixed, or refuted with the deciding line

### SEC-537 — Fix security finding (api)
- [ ] [SEC-537](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-537.md) fixed, or refuted with the deciding line

### SEC-538 — Fix security finding (api)
- [ ] [SEC-538](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-538.md) fixed, or refuted with the deciding line

### SEC-539 — Fix security finding (app)
- [ ] [SEC-539](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-539.md) fixed, or refuted with the deciding line

### SEC-540 — Fix security finding (app)
- [ ] [SEC-540](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-540.md) fixed, or refuted with the deciding line

### SEC-541 — Fix security finding (app)
- [ ] [SEC-541](https://github.com/BubiApps-LTD/alliswell-ee/blob/main/docs/security/2026-12/SEC-541.md) fixed, or refuted with the deciding line

---
## Epic 35 — Design and UX round (persona + Mobbin review)

Sahip isteği (2026-11-07): tasarım baştan değişmeden core'da UI, UX ve tipografi iyileşsin; landing ve
GitHub ilk ekranı güçlensin. Bulgular, ölçümler ve bulgu kimlikleri (R-xx kabuk, A-xx Android probe,
T-xx tipografi, K-xx landing, N-xx/D-xx GitHub, CT-xx rakip; E-xx/U-xx persona) →
[research/2026-11-design-ux/README.md](research/2026-11-design-ux/README.md). Ayrıntıyı oradan oku,
burada tekrar yok. **Sahip kararları (2026-11-07, STATE'te):** telefon alt barı B+ (eşit 5 yuva, hepsi
etiketli, 64 pt kapsül, sağda mikrofon + "+" kümesi, Hızlı Erişim balonu telefonda varsayılan kapalı —
[ADR-0062](adr/0062-phone-navigation-equal-slot-labelled-capsule.md)); acil alarm varsayılanı açık kalır
(DESIGN §26 C1); landing H1 alarm, alt başlık self-host + Claude/ChatGPT MCP; font ailesi değişmez
([ADR-0063](adr/0063-platform-tracking-glass-type-v1-one-formatter.md)); lisans değişmez, "open source"
ifadeleri kalkar (source-available); ton: core "sen", uzantı/portal/landing/kurumsal "siz"; mikrofon AI
sağlayıcısı yokken dikte; Fikirler/Inbox adları kalır, ikon ampul; herkese açık demo ve landing ölçümü
sonraki tur. Sıra bağımlılıktır. Her iş: test önce, K1, belge, hata düzeltmesinde regresyon testi.
Görsel değişiklikte golden matrisi gerektiği kadar: genişlik 360/375/393/412/430 × metin ölçeği
1.0/1.3/2.0 × TR/EN × koyu/açık. Sürüm, etiket, deploy, GitHub ayarı ve mağaza yüklemesi sahibin.

---

## Epic 36 follow-up — phase-end review findings (PR-1)

Left open by the Epic 36 phase-end review (2026-11-12) and still present in the code; they fix
shipped PR-1 behaviour, so they come first. Each: failing test first, K1, commit body with
`Changelog:` and `Device:` lines.

### OPH-468 — A revoked session's cleanup finishes before any replacement session is exposed

Kritik yol: auth. Found: phase-end review, `apps/app/lib/src/features/auth/data/auth_repository.dart`
(`_doRefresh` deferred branch, `_setSession`).

- [ ] Deferred branch: the old session's `_clearSession` (storage delete) is not awaited by the
      sign-in that takes the cleanup over → a slow delete finishes after B saved and erases B,
      publishing null (reproduced: stored=null, events `[A,B,null]`).
- [ ] Overlapping sign-ins B and C during A's refusal: B consumes `_deferredRevocation`, C sees none
      and exposes its session without awaiting `_revocationCleanup` → A's cleanup halts C's engines
      and drops C's alarms. Every sign-in waits the running cleanup right before exposure.
- **Test first:** `apps/app/test/features/auth/auth_repository_test.dart` — held `SecretStore.delete`;
  two delayed `onSessionUser` hooks. **Verify:** `npm run verify:task -- <those tests>` + auth K1.

### OPH-470 — Ring screen interaction restarts the 60-second quiet minute

Kritik yol: push-notifications. Found: phase-end review, `apps/app/lib/src/notifications/alarm_overlay.dart`
(`interacted()`).

- [ ] Only `silence()` calls `interacted()`; scrolling, pointer, keyboard and picker use on the
      ring screen do not → the sound resumes 60 s after the last action, not after the last touch.
      Wire a `Listener`/scroll notification and the sheets/pickers to `interacted()`.
- **Test first:** widget test — acknowledge one row, scroll at 50 s, no sound at 60 s, sound at 110 s.
  **Verify:** `npm run verify:task -- <that test>` + `check:notify-matrix`.

### OPH-478 — A widget completion leaves counts unchanged where the task was trimmed

Found: phase-end review (`apps/app/ios/Shared/AWSnapshotModel.swift`, `awCompleteInView`). Left
open: minor, heals on the next Dart publish.

- [ ] With 13 tasks due today the whole list holds 12 rows; completing task 13 from a project
      widget skips the whole-list bucket (its rows lack the id), so its count and `openToday`
      stay 13 in every day view. Decrement a counted bucket whose `more` > 0 when the task's due
      day puts it there, even when its row was trimmed.
- **Test first:** XCTest on the Mac — 13 due today, complete the 13th: counts read 12. **Verify:** K1.

### OPH-479 — Completing the next task can show "All caught up" while a trimmed task is open

Found: phase-end review (`apps/app/ios/Shared/AWSnapshotModel.swift`, `awNextOpen`). Left open: minor.

- [ ] 11 events then tasks A and B: the whole list draws 12 rows (A, `more` = 1). Completing A in
      a project widget searches only the drawn rows, finds none and drops `next`, so the
      lock-screen widget says "All caught up" while B is open. When a bucket has `more` > 0 keep
      a stale-but-honest `next` (or take it from another view's rows) instead of removing it.
- **Test first:** XCTest on the Mac with that fixture: `next` is B or kept. **Verify:** K1.

---

## Epic 37 follow-up — PR-2 findings left open

### OPH-483 — A stale widget fetch's cleanup can delete a newer fetch's server view

Found: phase-end review (`apps/app/ios/Shared/AWWidgetFetcher.swift`, `store`). Left open: minor,
needs two overlapping refreshes and heals on the next timeline reload.

- [ ] An old-profile reply writes its envelope, sees the profile changed and the JSON still equal,
      then a current-profile fetch stores its envelope before `removeObject` runs → the newer
      view is deleted while its success time stays, so the widget draws local data and skips
      fetching for 2 min. Make compare-and-remove one step with every envelope writer (a lock or
      a generation stamp checked under it).
- **Test first:** XCTest on the Mac with interleaved stores: the current envelope survives.
  **Verify:** K1 + Mac XCTest.

### OPH-484 — A retried refresh whose first answer was lost signs the device out

Kritik yol: auth. Found: iOS simulator walkthrough of the widget self-fetch fix round, once,
after the API was frozen for the round. Needs a security choice written as an ADR first (I-10).

- [ ] The app sends `POST /auth/refresh`, the server rotates the token but the answer never
      arrives (timeout, app suspended); the retry sends the old token, the server reads it as
      reuse (`AUTH_REFRESH_REUSED`), burns the family and the device is signed out. Decide a
      short reuse leeway (e.g. the token just rotated, same family, within a few seconds, answers
      with the same successor once) against SECURITY.md's reuse detection; ADR + SECURITY.md.
- **Test first:** `auth-refresh.test.js` — rotate, replay the old token inside the leeway: 200
  and the family lives; after it: `AUTH_REFRESH_REUSED`. **Verify:** auth K1.

### OPH-485 — What the widget shows while a widget completion is queued ⏸️ SAHİP

Found: widget self-fetch fix round (#50). Waits on a product decision (STATE "Kullanıcıdan
bekleyen").

- [ ] While a completion from the circle is queued (or within 90 s of it) the extension does not
      fetch (WIDGETS §3.2 step 2), so with the app swiped away the widget keeps the view drawn
      before the tap until the app runs and sends the completion; another device's changes do
      not show meanwhile. The owner picks:
      keep it, or fetch anyway and lay the queued completion over the server's view.
- **Verify:** Mac XCTest on the choice the decision picks · iPhone, app closed.

### OPH-509 — Every account is on Istanbul time

Kritik yol: auth. Found: Epic 39 code review (2026-12-22), pre-existing. Sign-up does not send the
device's time zone, `users.timezone` is `Europe/Istanbul` for everybody and `PATCH /me` only takes
`locale`; all-day calendar events shift for a person outside Türkiye
(`apps/api/src/queue/calendar-sync-job.js`).

- [ ] Sign-up (password and social) takes an IANA zone from the device; `PATCH /me` accepts
      `timezone`; the app corrects it when the device moves; an unknown zone is refused.
- **Test first:** all-day event bounds for `America/New_York`; an invalid zone → 400. **Verify:** auth K1.

---

## Epic 36 follow-up 2 — walkthrough leftovers (minor)

Minor findings of the web and iOS simulator walkthroughs (2026-11-12) that the three polish rounds
left open, each with the reason. None blocks an alarm: every surface can still be silenced and
saved. Each: failing test first where a test can see it, K1, `Changelog:` and `Device:` lines.

### OPH-473 — Turkish date and time pickers speak in "sen"

Found: web walkthrough (W-17), pre-existing. Left open: framework strings, not alarm work.

- [ ] Material's Turkish pickers say "Tarih seçin", "Saat seçin", "Saat girin" while the app says
      "sen". Pass our own `helpText` / field labels from i18n keys through `awShowTimePicker` and
      the date-picker call sites (`core/date_input.dart`, repeat dialog, ring "Saat seç").
- **Test first:** widget test in Turkish: the pickers show the informal labels. **Verify:**
  `npm run verify:task -- <that test>` + `check:i18n`.

### OPH-474 — Web: Noto Color Emoji and Noto Sans Symbols 2 answer 404

Found: web walkthroughs 1 and 2 (W-17). Left open: needs a release web build to measure.

- [ ] The console shows 404 for both families under `fonts/noto/`, then "Could not find a set of
      Noto fonts…"; such a glyph draws as a box. Check that `tool/mirror_noto_fallback.dart` fills
      both into the release build, and fix the mirror list or the build step that skips it.
- **Verify:** `web_fonts_offline_test.dart` + a release web build with no 404 in the console.

### OPH-475 — The iOS AlarmKit banner covers the in-app ring header

Found: iOS simulator walkthrough (IOS-02). Left open: the app cannot hide the system alert; the
fix is a layout choice that needs a device to measure.

- [ ] With the app in front, AlarmKit's own banner (Ertele/Durdur) sits over the ring screen's
      header ("3 ACİL HATIRLATMA · 11:42"). Either surface closes both, so nothing sticks; keep the
      header readable while the system alert shows (top inset or header below the banner area).
- **Verify:** golden of the ring screen with the inset · iPhone or simulator, foreground alarm.

### OPH-477 — The device detail sheet's close control does not close it

Found: iOS simulator walkthrough (IOS-06). Left open: minor, outside the rounds' scope; the
dimmed area above still closes it.

- [ ] On iOS the element exposed as "Kapat" did nothing; tapping the dimmed area above the sheet
      closed it. The close control closes the sheet.
- **Test first:** widget test — tap the close control, the sheet is gone. **Verify:** K1.

### OPH-482 — Overdue tasks are headed "BUGÜN" in the widget

Found: iOS simulator walkthroughs 1 and 3 (IOS-10, Z-03). Left open: a widget grouping change
that touches both platforms and the PR-2 grouping fixture.

- [ ] When every row is overdue the app shows "Geciken 7 · Bugün 0", but the widget heads them
      "BUGÜN" in grey with grey times and no overdue cue. The snapshot has an `overdue` bucket, so
      find where the medium widget's day view folds it under the "BUGÜN" header; draw overdue
      rows as the app does ("Geciken", danger cue) on iOS and Android alike.
- **Test first:** `widget_core_test.dart` (day 0 keeps overdue rows apart) and a Swift layout test
  for the heading. **Verify:** K1 + Mac XCTest.

---

## Sahibin adımını bekleyen işler — ajan için kod işi yok

Kod tarafları kapalı; kalan kutular sahibin hesap/panel adımları (STATE → "Kullanıcıdan bekleyen").

### OPH-142 — Critical-alerts entitlement application (user action; code is ready) ⏸️ SAHİP

_(2026-07-24'te başvuru "gönderiliyor" diye kayıtlı; sonucu kayıtlı değil — gönderildiyse ilk
kutuyu işaretle.)_

- [ ] **Mahir (Account Holder):** submit
      <https://developer.apple.com/contact/request/notifications-critical-alerts-entitlement/> —
      justification draft in NOTIFICATIONS.md §2. Expect refusal for a task manager; AlarmKit
      (OPH-141) is the primary path — this is belt-and-braces for muted phones on iOS < 26.
- [ ] If granted: add `com.apple.developer.usernotifications.critical-alerts` = true to
      `Runner.entitlements`, regenerate provisioning profiles. **No code change** — OPH-139
      already gates on the runtime grant, and the second "Critical Alerts" permission prompt +
      Settings toggle appear automatically.

---

## Backlog / v2 parking lot

Yapılmamış ve bir işe bağlanmamış her şey. Bir madde bir epic'e alınınca buradan silinir.

- **Widget adayları (#50 sonrası, 2026-11-12):** WidgetKit push (APNs, sahibin
  `.p8` anahtarı + widget App ID'sinde Push; uygulama kapalıyken değişikliği dakikalara indirir,
  Apple yine garanti vermez; `apns-topic` ve bütçe cihazda ölçülür) · macOS widget self-fetch
  (bugün yalnız uygulama açıkken yazılan anlık görüntü; iOS'un token + `GET /widget/snapshot`
  yolu, ADR-0070/0071).
- Workspace sharing & roles UI (multi-user workspaces are schema-ready).
- Project documents (block editor) — Phase 5 detail tasks to be expanded when reached.
- Timeline view; smart lists/filters DSL (kanban shipped in Epic 15 — OPH-168).
- Search v2: FTS5 external-content upgrade (bm25 ranking — ADR-0013 upgrade path),
  server-side fold columns for a first-class API `?q=` (the server's FULLTEXT still folds `I`
  but not `ı` — OPH-167), file-name search inside Dosyalar (OPH-170; the global palette
  already finds files by name — OPH-374).
- Task description v2: OG link previews (needs a server-side unfurl proxy — OPH-164, OPH-201),
  rich formatting.
- Tag management v2: merge tags, usage counts, tag colors in board/list filters.
- Files v2: desktop drag-to-move into folders (target-picker sheet is v1), bulk move/delete.
- Attachments v2: multipart >5 GB uploads, thumbnails/transcodes, storage quota in the plain
  build (today only the per-file `maxUploadBytes` ceiling), local binary cache for offline
  viewing, inline video playback, public share links (v1 shipped in Epic 14 — ATTACHMENTS.md §11).
- **Round 9 park kuyruğu:** sunucu tarafı zil sesi dönüştürme (ffmpeg → ≤30 sn caf, mp3
  yüklemelerini iOS bildiriminde kullanılabilir kılar — OPH-181 bilinçli olarak
  doğrulama+dürüst mesajla yetiniyor); **watchOS companion hedefi** (özel long-look +
  `WKInterfaceDevice` haptikleri + complication — kararı OPH-183 veriyor); cihazlar arası
  **sunucu tarafı ayar deposu** (hatırlatıcı profili + tarih biçimi + ses seçimi bugün
  cihaz-yerel, `notification_privacy` kalıbıyla aynı); alarm günlüğünün sunucuya raporlanması.
- **Round 10 park kuyruğu (kararı OPH-195 verir):** alt görevler (`parent_task_id` —
  şema, API ve kaskadlı silme hazır, arayüz yok), görev rengi (`tasks.color_rgb` — widget
  kullanıyor, kullanıcı seçemiyor), **elle sıralama** (`sort_order` sıralamada kullanılıyor ama
  sürükleme yok), gerçek süre (`actual_minutes`),
  proje ikonu/başlangıç-bitiş tarihi; Tamamlananlar ekranında arama + `cancelled`/`archived`
  sekmesi; Pano kartlarında kaydırarak silme (yatay pager jest çakışması); sunucu tarafı
  "tamamlananlar" ucu (bugün tamamen yerel replikadan okunuyor); geri alma olmayan silmeler
  (dosya, checklist öğesi, hatırlatıcı adımı).
- **Round 11 park kuyruğu — Hızlı Erişim (OPH-196'da kesinleşti, 2026-07-29):** Android
  sistem-geneli overlay düğmesi (SYSTEM_ALERT_WINDOW — ayrı izin ve istila, kendi turu;
  Messenger bile chat head'i Android 11'de Bubbles API'sine taşıdı, yani "uygulama dışı
  yüzen düğme" artık OS'un kendi kanalı üzerinden yapılan bir iştir); iOS'ta uygulama dışı
  yüzen düğme (OS üçüncü partiye izin vermez — yazılı sınır); kısayol klasörleri / iç içe
  liste (tek 50'lik liste için ikinci hiyerarşi seviyesi; Slack'in kendi önerisi de "3–5
  bölüm"); dış linklerde OG başlık çekme (unfurl proxy'ye bağlı); workspace-paylaşımlı ekip
  kısayol listesi (ADR-0018 "shared team list" alternatifi — additive, v2); emoji-picker
  paketi (tam ızgara — ADR gerektirir, gerekçesi yok); **kısayol renginde sınırsız palet**
  (`_ColorGridDialog`'un tüm `Colors.primaries` seti — DESIGN §23 Q8a: sınırsız fille
  kontrast garanti edilemiyor, kısayolda yalnız 10'luk palet sunuluyor); **yüzen düğme
  opaklık slider'ı** (AssistiveTouch'ta var; bizde tek anahtar + %40 sabiti yeterli sayıldı);
  kısayol satırından hedefi yeniden adlandırma (kısayol adı hedefin adı değildir — §4.12).
- **Round 11 park kuyruğu — AI (gerekçeler [AI.md](AI.md) + ADR-0019/0022/0023):**
  abonelik-OAuth entegrasyonu (üç sağlayıcıda da kapalı/bekleme listesi — üç ayda bir
  yeniden bakılır; `auth_mode='oauth_subscription'` rezerve); sohbette yazma araçları
  v1.5 (`complete_task`/`reschedule_task` onay-kapılı; **silme kalıcı olarak hariç**);
  yüksek-güvende onay kartını atlama anahtarı (v1.5 opt-in); senkron sohbet geçmişi
  (`conversation` varlığı — gizlilik duruşu değişikliği, bilinçli karar ister);
  sunucu-STT varsayılanı (OpenAI/Gemini ses — v1.5 ayarı); gerçek-zamanlı sesli sohbet
  (speech-to-speech); doğal-dil filtreleri → akıllı liste DSL'i (önce DSL); akıllı
  zamanlama (takvim boş/dolu akıl yürütmesi); otomatik etiket/öncelik önerisi;
  haftalık AI özet e-postası; barındırılan ücretli "AllisWell AI" katmanı (ürün kararı);
  paylaşımda dosya/görsel anlama; günlük/haftalık AI incelemesi + not özetleme +
  toplantı-notu→görevler (v1.5 adayları — Epic 19 çıkarım ucunu yeniden kullanır).
- **Round 17 park kuyruğu — Markdown (gerekçeler [MARKDOWN.md](MARKDOWN.md) §3):**
  `[[wikilink]]`'ler + geri bağlantılar (bir bağlantı indeksi ister — kendi başına bir
  özellik); graf görünümü, PDF üzerine not alma, atıf/BibTeX (**reddedildi** — başka bir
  ürün); yazma hedefleri (Ulysses); editör içi AI ("devam ettir", "yeniden yaz" — Epic 20'nin
  altyapısı hazır, ürün kararı); ePub dışa aktarma (DOCX kapandı — ADR-0048); klasör/vault izleme (**reddedildi** —
  biz markdown'ı iyi okuyan bir görev uygulamasıyız, Obsidian değiliz); Vim/Emacs kısayolları
  ve özel CSS temaları (**reddedildi** — Rule 11, tek tasarım sistemi); göreli yollu görseller
  (`./x.png` bugün sebepli yer tutucuyla çiziliyor — OPH-247); bölünmüş görünümde satır eşlemeli
  senkron kaydırma (bugün oransal — `markdown_forge` reposunda `lib/src/edit/source_mode.dart`, OPH-248);
  dış dosyanın diskte değişmesini canlı izleme (bugün yalnız kaydetmede çatışma + elle
  `reprobe` — OPH-251).
- **Round 18 park kuyruğu (gerekçeler ADR-0031/0032):** **generic OIDC girişi**
  ([issue #2](https://github.com/mahirozdin/alliswell/issues/2) — Authentik/Keycloak/
  PocketID; meşru ve Firebase-sosyal-girişten farklı: sunucu yarısı ucuz çünkü ADR-0026'nın
  `src/lib/oauth-identity.js`'i zaten JWKS+issuer+audience doğrulaması ve subject-öncelikli
  hesap merdiveni taşıyor — iş "güvenilen issuer listesi + OIDC discovery'yi konfigürasyona
  açmak"; pahalı olan istemci yarısı: 6 Flutter platformunda authorization-code+PKCE tarayıcı
  akışı, deep-link dönüşü, ayar/doc yüzeyi. Tetikleyici: çok kullanıcılı workspace UI'ı
  açıldığında ya da talep birikince kendi epic'i olur); markdown'a renk sözdizimi (GFM'de yok
  — `==mark==` vurgusu var, gerisi Live/Delta tarafında; DESIGN §33 R6); Home/Projeler liste
  sıralaması (DESIGN §34 L5 yazılı sebepleri); notlar zip/dosya-başına toplu export (v1 JSON —
  OPH-266); API anahtarlarına scope'lar (v1 bilinçli scope'suz — ADR-0032 revizyonu ister);
  sürüm geçmişinde adlandırılmış/sabitlenmiş sürümler (Google Docs deseni; saklama
  inceltmesinden muafiyet mekanizması hazır, UI ürün kararı bekler); not etiketlerinin not
  push protokolüne girmesi (v1 bilinçli sınır: etiket yalnız REST `PUT /notes/:id/tags` ile
  yazılır, pull okur — OPH-261).
- **Alarm ve widget adayları (Epic 36'dan, 2026-11-12 — ADR-0068/0069 ve ADR-0010/0015 notları):**
  iPhone'da çalan alarmı başka cihazdan susturma — Notification Service Extension +
  `AlarmManager.stop` spike'ı (AlarmKit'in uzak yolu yok, bugün yalnız iPhone'da susar); iOS
  `BGAppRefreshTask` + iOS sessiz push (ADR-0038 §8 kilitli Keychain; başka cihazda kurulan alarmın
  uygulama açılmadan kurulması da buna bağlı); WidgetKit push (doğrudan APNs, sahibin `.p8`
  anahtarı); Android başsız turun ön planla aynı anda token yenileme yarışı / refresh kirası; macOS
  widget'ının kendi verisini çekmesi; alarm-durdurma uyandırmasından onaylayan cihazı çıkarmak
  (sync olayı istemci kimliği taşımıyor).
- ICS export.
- Metrics endpoint (Prometheus), audit log UI, admin panel.
- E2E tests (Patrol/integration_test), F-Droid/TestFlight packaging.
- **İstemci yüklemelerinin taranması** (2026-09-24 incelemesi) — sunucunun kendi aldığı
  dosyalar bir uzantıda taranabiliyor; istemcinin presigned yüklemesi kovaya doğrudan gider
  ve taranmaz. Doğru çözüm kovada asenkron tarama + indirme kapısıdır (`files` satırında
  durum) — kendi turu.
- **CalDAV VTODO görev senkronu** — tasarım [CALDAV.md §9](CALDAV.md); seçenek: bağlayıcının
  VTODO'su ya da AllisWell'in kendisinin CalDAV sunucusu olması (sahip kararı).
- **İçe aktarma önizlemesinin `googleMirror` uyarısı CalDAV hesaplarını saymıyor** (OPH-380) —
  büyük bir içe aktarma bağlı iCloud/Nextcloud takvimini sessizce doldurur.
- **Google bağlantısı kesilince önbellekteki kendi etkinlikleri canlı kalıyor** (OPH-082 takibi,
  2026-10-17 ölçüldü) — `DELETE /integrations/google/accounts/{id}` hesabı soft-delete ediyor,
  `calendar_external_events` satırlarına dokunmuyor (FK CASCADE yalnız sert silmede); takvim
  görünümünde kesilmiş hesabın toplantıları kalıyor. CalDAV'ınki düzeltildi (OPH-380): aynı
  transaction'da `recordSyncWrites` ile mezar taşı.

### Ölçülmüş açıklar ve bilinen sınırlar (2026-09-26 temizliğinde toplandı — hiçbiri bir işe bağlı değildi)

- **Bozulmuş takvim serilerinin onarımı (sahip kararı bekliyor, 2026-10-17)** — `44a9e2e` öncesi her seri düzenlemesi geleceği silip tarihlerini tutuyordu (OPH-205'ten beri, v0.8.0–v1.17.0); bu satırlar kendiliğinden geri gelmez. Önce prod'da etkilenen seri sayısını ölç; onarım = sistemin sildiği satırların tarihini bırakan tek seferlik migration (kullanıcı silmelerinden ayırmak şart).
- **Görev tarihlerinde 100'den küçük yıllar ve aralık denetimi** (QA 2026-10-17 ölçtü, eski) — `PATCH /tasks/{id}` `startAt: 0001-01-01T00:00:00Z` → yanıt `2001-01-01` (mysql2 iki haneli yılı 19xx/20xx okuyor, `db/knexconfig.js` bağlantısı); `9999-…` sınırsız kabul (`routes/tasks.js` yalnız `format: date-time`).
- **Web teslimatı Kapalı iken alarm bandı** — Kapalı düşürülen aboneliği `webPushOff` diye
  raporluyor: bant dırdır ediyor ve "Tekrar kontrol et" kullanıcının Kapalı seçimine rağmen
  yeniden abone ediyor (`gateway_web.alarmSupport`, OPH-316'nın modu okunmuyor). 2026-09-26'da
  #19 turunda ölçüldü.
- **OPH-337** — `LocalKv` okunamazsa "Gizli widget" (ve bildirim gizliliği) hata vermeden
  "hiç ayarlanmamış" okunur → başlıklar widget'a yazılabilir.
- **OPH-226** — AI bağlantısının `baseUrl`'i korumasız bir SSRF yüzeyi (bilinçli kabul; yalnız
  SECURITY.md "AI ayarlarını güvenilen kullanıcılara açın" diyor).
- **ADR-0038 §8** — iOS başsız uyanış ertelendi: kilitli iPhone Keychain'i okuyamıyor
  (`WhenUnlocked`); erişilebilirlik değişikliği kendi güvenlik ADR'sini + yeniden anahtarlama
  göçünü ister.
- **OPH-366 (ölçüldü)** — Flutter web'de Google düğmesi `google_sign_in` `authenticate()`
  çağırıyor; `google_sign_in_web` bunu desteklemiyor (`renderButton`/GIS gerekir) → web'de
  Google ile giriş bugün çalışmıyor.
- **OPH-025** — web'de httpOnly refresh-cookie sertleştirmesi (web oturumu bugün localStorage'da,
  `LocalKvSecretStore`).
- **OPH-324 takibi** — release APK'nın `res/raw` seslerini gerçekten taşıdığını ölçen artefakt
  kapısı hiç yazılmadı (`scripts/android/assert-permissions.sh` kalıbı).
- **OPH-236 (ikon)** — `scripts/design/branding_icons.py --check` hiçbir CI iş akışına bağlı değil.
- **OPH-193** — `check:i18n` yalnız literal kalıpları tarar; `Text(değişken)` ile basılan ham
  enum'u (`Text(project.status)`) göremez — kural ya da lint yok.
- **OPH-318** — uygulama dili değişince Android bildirim kanalının adı eski dilde kalıyor (önce
  ölç: aynı id'yle `createNotificationChannel` adı güncelleyebilir).
- **OPH-336** — widget yapılandırma sayfasının kendi etiketleri ("List", açıklama) İngilizce;
  native metaveri uygulamanın çevirisine ulaşmıyor.
- **OPH-181** — Android'de yüklenen özel ses bildirim kanalının sesi olamaz (FileProvider gerekir;
  bugün yalnız uygulama içi alarmda çalar); AlarmKit'in container'daki (`Library/Sounds`) sesi erken
  iOS 26'da çalmama raporu ölçülmedi — "çalmazsa paketli sese düş" yolu yok.
- **OPH-126** — oturum açılışında uygulama dilini `users.locale`'den tohumlama.
- **OPH-110** — kaskadlı arşivden çıkarma projenin TÜM arşivli öğelerini geri getirir (v1
  sadeleştirmesi; kaskadın dokunduklarını izlemek yeni kolon ister).
- **OPH-261** — proje arşiv kaskadı domain katmanında değil (`routes/projects.js`); MCP'de proje
  arşivleme bu yüzden yok.
- **OPH-168** — Pano: "2/5" konum etiketi ve dikey kenar otomatik kaydırması v1'den kırpıldı.
- **OPH-081** — drift'in üretilmiş şema-test aracına dönüş (drift_dev ↔ drift sürümleri
  hizalanınca); bugün göç testleri elle.
- **OPH-245** — `imageCache` bayt ölçümü hiç alınmadı (büyük fotoğraflarda bellek davranışı varsayım).
- **OPH-256** — macOS Release dağıtım imzası (Developer ID + noterleme) kararı verilmedi.
- **OPH-227** — README/mağaza için AI bubble ve onay kartı ekran görüntüleri yok.
- **`docs/SELF-HOSTING.md` §4** — yükseltme öncesi yedek komutunda `--no-tablespaces` eksik
  (§4b'dekinde var); PROCESS yetkisiz kullanıcıda korkutucu ama zararsız bir "Error:" basar.
