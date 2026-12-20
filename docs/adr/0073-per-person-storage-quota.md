# ADR-0073 — A per-person storage ceiling, measured over the workspaces a person owns

- **Status:** Accepted
- **Date:** 2026-12-20
- **Related task:** OPH-498 (API), OPH-499 (the meter in the app)

## Context

The hosted service is free for personal use, with no tier and no item caps. File
bytes are the one thing it pays for per person, and nothing bounded them: a single
account could fill the bucket. The owner's rule (2026-12-20): a person on
alliswell.space keeps at most **500 MB** of files, and sees how much is used, as a
percentage, the way a drive shows it. A self-hosted instance keeps no ceiling.

An installed extension may refuse uploads through its own guards (OPH-331), and core
does not know what any shared space is (I-14), so the personal rule has to leave
workspaces the person does not own alone without naming them.

## Decision

1. **`STORAGE_USER_QUOTA_MB`**, default 0 = no ceiling. The hosted deploy sets 500
   through the deploy-managed env lines, so no server is edited by hand.
2. **Whose storage a file is:** the **owner of the workspace** it lives in. A person's
   usage is the ready files of every workspace they own; an upload is measured only
   when the uploader owns the target workspace. A workspace somebody else owns is
   never this person's storage, and core needs to know nothing about why.
3. **Two checks, like the upload guards.** At *declare*, the claimed size against ready
   **plus in-flight** bytes, so parallel uploads cannot each fit and together cross the
   line; an attempt older than the presigned URL's lifetime holds nothing. At *commit*,
   the size storage measured against ready bytes. A commit over the ceiling removes the
   object and the attempt at once, instead of leaving them to hold space until the sweep.
   A file the server writes on a person's behalf (`lib/server-files.js`) is weighed the
   same way.
4. **Refusal:** `403 STORAGE_QUOTA_EXCEEDED`. Only the next upload is refused; nothing
   stored is deleted or hidden.
5. **`GET /me/storage`** → `{ usedBytes, quotaBytes|null, fileCount }`. The app draws a
   meter only when `quotaBytes` is set: at the foot of the wide rail, and on the
   Settings index on a phone.
6. **I-12:** no MCP tool. The connector never moves file bytes (ADR-0022), so it can
   never hit the ceiling, and the number is shown where uploads happen.

## Alternatives considered

- **Count by `uploaded_by`.** Would charge a member for what they put in someone
  else's workspace, and nothing for what others put in theirs. The owner holds the storage.
- **Reuse the per-workspace usage route.** A person may own several workspaces; the
  ceiling is theirs, not one workspace's.
- **An extension guard.** The ceiling belongs to the free hosted service, which is core
  behaviour on every instance that sets the variable.

## Consequences

- An account already over 500 MB on the day of the deploy keeps every file and can still
  read and delete; it cannot add until it is under.
- When workspace sharing arrives, an upload by a guest into someone's personal space is
  not measured against anyone; that task must decide whether the owner pays for it.
