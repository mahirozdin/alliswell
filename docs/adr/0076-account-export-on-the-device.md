# ADR-0076 — The account export is built on the device, from the replica

- **Status:** Accepted
- **Date:** 2026-12-22
- **Related task:** OPH-506

## Context

A person could bring their work in (ADR-0052) but not take it out: notes left one at a time, or
as JSON through an API key, and tasks not at all. The product's promise is that the data is
theirs, on our server and on their own, with a connection and without one.

## Decision

1. **The device builds the file.** Settings ▸ Data ▸ "Export everything" reads the local replica
   and writes one zip (`features/export/`). It works offline, needs no server version, no job and
   no storage, and our servers never hold a copy of somebody's whole account.
2. **Everything `/me` lists, one folder each**, the hidden workspace of an organisation's member
   included. A workspace no engine keeps in sync gets one sync round for the export.
3. **It waits for the first pull**, the whole of it: the round is awaited, because `lastPulledAt`
   is already stamped by a first pull's first page. A workspace the device already holds waits
   at most 10 s for news, unless the server has said that more pages are coming: then it waits
   for them. A first pull that breaks off is noted on the device
   (`alliswell_first_pull_unfinished::<workspace>`, gone at sign-out) until its last page lands;
   until then, after a restart too, that workspace counts as one that never arrived and is left
   out. A later round that breaks off leaves an older copy of the whole, which is exported. What
   could not be refreshed, and what was left out, is said on the sheet and in `README.txt`. With no
   whole workspace on the device there is no file.
4. **The files:** `tasks.json`, `tasks.csv`, `projects.json`, `tags.json`, `notes/*.md`, and a
   `README.txt` at the top. JSON is the complete form, in the `{"tasks": […]}` shape of the
   public API, with the checklist, the tag ids and the repeat rule; the CSV is the readable
   one. Times are UTC. Fields are named one by one, so a column the replica gains later stays
   out until somebody adds it: sync state, unsent writes, the assistant's chat and tokens never
   enter the file.
5. **CSV:** UTF-8 with a byte order mark, RFC 4180. A cell that starts with `=`, `+`, `-`, `@`, a
   tab or a carriage return gets an apostrophe in front, so a title cannot run as a formula. JSON
   keeps the title as it is.
6. **File names** are safe on Windows (forbidden characters, reserved device names, trailing dots,
   length in bytes) and unique without case, by the search fold, which also settles I/ı/İ/i.
   Turkish letters stay.
7. **Attachments are not in it.** The replica holds their names, not their bytes; fetching them
   would turn an offline action into a download of any size. The screen and the README say so.
8. **The UI stays alive.** Rows are read in pages and the work gives the event loop a turn every
   8 ms. The zip is packed in an isolate; the web has none, so there it is packed file by file and
   a file over 128 KB is stored instead of deflated, because `archive` deflates a file in one go.
9. **The same way out as a note export:** `NoteFileSink` and the ready sheet (DESIGN §27 E3).
10. **No MCP tool (I-12).** The export is a file, and file bytes never cross MCP (ADR-0022,
    ADR-0052). The public REST API carries the content as JSON pages:
    `GET /workspaces/:id/export/tasks` beside `/export/notes`.

## Alternatives considered

- **A server-side export job** (build, store, mail a link): a queue, storage and an expiring link
  to somebody's whole account, for data the device already has. It would not work offline or on a
  self-hosted server without storage.
- **`jsonEncode` and `ZipEncoder` in one call:** simple, and a frozen screen for seconds on a large
  account in the browser.
- **The browser's `CompressionStream`:** a second zip path to keep right, to save bytes in a file
  that is not uploaded.

## Consequences

- A note's pin, project and dates are not in its Markdown file; `GET /export/notes` has them.
- On the web the zip is larger than elsewhere for the same account.
- A synced entity or field a person would miss has to be added to `account_export.dart` by hand.
