# ADR-0075 — Product metrics come from the operator's own database

- **Status:** Accepted
- **Date:** 2026-12-22
- **Related task:** OPH-507 (`cohort-report`), OPH-508 (the official builds' Analytics events)

## Context

Epic 39 changes the first run and the end of the day. Whether that helps shows only in whether
people come back, and nothing answered that: the server had no report, and the official apps'
Analytics cannot say which sign-up week a person belongs to. A tracking service or an event table
would answer it at the price of the promise the product makes: no data leaves a self-hosted server
and nobody is profiled.

The rows the product writes anyway already hold the answer: when an account, a task or a note was
made, when a task was completed, which door wrote it.

## Decision

1. **A command, not a dashboard.** `cohort-report` (`apps/api/src/cli/cohort-report.js`) is run on
   the server by whoever runs it, like `password-reset-link` (ADR-0064). It opens one `READ ONLY`
   transaction, makes no network call, and adds no column, table or event.
2. **What it counts**, per week of sign-ups (Monday, 00:00 UTC):

   | Column | A person counts when they… |
   | --- | --- |
   | item in 10 min · 2 items in 24 h | made a first item within 10 minutes · two within 24 hours (both bounds included) |
   | week 1 · 2 · 4 | did a core action in days 1–7 · 8–14 · 22–28 after signing up |
   | came back | did a core action after three or more whole UTC days without one, inside the first 28 days |
   | silenced alarms | have a task, not deleted, whose alarms are silenced now |
   | deletion pending | asked for deletion within 30 days and are still inside the grace period (a request that is due no longer counts, swept or not) |
   | app · MCP · import · platforms | wrote through that door at least once · have a device signed in there now |

   An **item** is a task, a repeating task or a note, kept or deleted since. Occurrences the server
   writes for a repeating task are nobody's action. A **core action** is making an item or
   completing a task.
3. **Groups only.** No id, name or address is printed, and a group of one to four people never is:
   `<5` when the cell is that small, `>N` when the rest of the cohort is (size minus cell would
   name it), `*` when a cell is large enough but would let such a group be worked out: the next
   smallest cell of a platform or door breakdown with one small cell, a column that others cover
   (active in week 4 but not in week 2 *is* coming back; whoever did anything, or has a task to
   silence, came through a door), and in a cohort of exactly six every cell of five or six, since
   `>4` could only be five there. **There is no "all weeks" row**, because
   a total beside one hidden week is that week.
4. **Unknown is not zero.** A cell is `—` until everybody in the week has lived through its period.
   Silenced alarms, deletion pending, doors and platforms say how things stand now, from the end of
   the sign-up week on. *Deletion pending* turns to `—` again once every such account would already
   be purged: from then on it could only say 0.
5. **I-12:** neither MCP nor REST gets it. It describes the people on a server, not one person's
   data, and belongs to whoever holds the database.
6. **The official builds' Analytics (OPH-508)** answers only what the database cannot see. A build
   with Firebase configured, never the web app or a self-hosted build, sends four events without
   content: which first-run choice was tapped, which kind of item came first, whether notifications
   were allowed, and that a day's plan was finished. Values come from fixed lists; there is no
   title, text or id, and an account id is never set; screens are not reported, because a route
   holds ids. Settings ▸ About has a switch that stops all of Analytics, the SDK's own events
   included; crash and performance reports are not usage statistics and keep their own rule
   (FIREBASE.md §3). `check:analytics-events` holds the app to the list. The two sources are never
   joined.

## Alternatives considered

- **An event table or a `last_active_at` column.** More exact, and a record of people's habits
  that would exist only to be measured.
- **PostHog, Plausible or a GA4 cohort.** Needs an account id outside the server, and gives
  self-hosters nothing.
- **An "all weeks" row with suppression rules of its own.** The columns end at different weeks and
  are linked to one another, so a safe total would be missing most of the time and hard to prove.
- **Rounding every cell to 5.** One rule instead of three, but it blurs exactly the small
  instances this must serve.

## Consequences

- A server with fewer than five sign-ups a week sees mostly `<5`. That is the intended answer.
- **Accounts already purged leave no row**, so they are missing from every number and a past week's
  size shrinks. The report says so. Counting them would mean keeping something about people who
  asked to be forgotten.
- It undercounts rather than guesses: only a task's latest completion is on record, its last editor
  stands for who completed it, and an item made offline is dated when it arrives. Things made through
  the REST API or the JSON import count as items but show under no door, and a note imported from a
  file leaves the import door with its import version (`NOTE_VERSION_PROTECTED_DAYS`, a year).
- Two small overcounts are accepted: splitting a repeating task ("this and following"), and
  stopping one while keeping its current occurrence, each look like one more item.
- The app's helpers for an account id, a screen observer and one switch over all three collectors
  (`setUser`, `navigatorObserver`, `setCollectionEnabled`, ADR-0025) were never called and are gone.
