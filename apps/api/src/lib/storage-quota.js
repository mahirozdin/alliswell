/**
 * OPH-498 (ADR-0073) — how much one person may keep.
 *
 * The hosted service is free, and file bytes are the one thing it pays for per
 * person, so a personal account holds at most `STORAGE_USER_QUOTA_MB` of files
 * (500 on alliswell.space). Unset means no ceiling: on a self-hosted instance
 * the disk is the operator's own business.
 *
 * Whose storage a file is: the OWNER of the workspace it lives in. A personal
 * workspace is owned by its person; a workspace somebody else owns is not this
 * person's storage, so uploading into it is never measured against them — the
 * owner of that workspace (or whatever governs it) decides. That keeps this
 * rule out of every shared space without core knowing what such a space is.
 *
 * What is refused, and what is never touched: over the ceiling the NEXT upload
 * is refused. Files already stored stay where they are and stay readable — a
 * limit that deletes to make room sacrifices data to a number.
 */
export const STORAGE_QUOTA_CODE = 'STORAGE_QUOTA_EXCEEDED';

/** The ceiling in bytes, or null when the instance sets none. */
export function userQuotaBytes(config) {
  return config.storage?.userQuotaBytes ?? null;
}

/**
 * One person's footprint across the workspaces they own.
 *
 * `usedBytes`/`fileCount` are the ready files — what the person sees.
 * `pendingBytes` are uploads in flight whose presigned PUT can still land:
 * they hold space at declare time, or two uploads opened together would each
 * fit and both land past the ceiling. An attempt older than the URL's lifetime
 * can never land, so it holds nothing (the 24h sweep removes the row later).
 *
 * Summed in JS like the workspace usage route: a person holds hundreds of
 * files, not millions, and the test db has no aggregates.
 *
 * @param {import('knex').Knex} db
 * @param {{ userId: string, presignTtlSec: number, excludeFileId?: string }} opts
 */
export async function personalStorageUsage(db, { userId, presignTtlSec, excludeFileId }) {
  const owned = await db('workspaces').where({ owner_id: userId }).select('id');
  if (owned.length === 0) return { usedBytes: 0, pendingBytes: 0, fileCount: 0 };
  const rows = await db('files')
    .whereIn(
      'workspace_id',
      owned.map((w) => w.id),
    )
    .whereNull('deleted_at')
    .select('id', 'size_bytes', 'status', 'created_at');
  const liveSince = Date.now() - presignTtlSec * 1000;
  let usedBytes = 0;
  let pendingBytes = 0;
  let fileCount = 0;
  for (const row of rows) {
    if (row.id === excludeFileId) continue;
    const size = Number(row.size_bytes);
    if (row.status === 'ready') {
      usedBytes += size;
      fileCount += 1;
    } else if (new Date(row.created_at).getTime() >= liveSince) {
      pendingBytes += size;
    }
  }
  return { usedBytes, pendingBytes, fileCount };
}

/**
 * The decision, used at both phases of an upload. Returns a refusal or null.
 *
 * - `declare`: the caller's claimed size, against ready + in-flight bytes.
 * - `commit`: storage's measured size, against ready bytes only — this file
 *   is itself the in-flight one, and the others have been weighed when they
 *   were declared.
 *
 * @param {{ db: import('knex').Knex, config: object }} app
 * @param {{ workspaceId: string, userId: string|null, sizeBytes: number,
 *   phase: 'declare'|'commit', fileId?: string }} ctx
 */
export async function storageQuotaRefusal(app, { workspaceId, userId, sizeBytes, phase, fileId }) {
  const quota = userQuotaBytes(app.config);
  if (quota == null || !userId) return null;
  const workspace = await app.db('workspaces').where({ id: workspaceId }).first('owner_id');
  if (!workspace || workspace.owner_id !== userId) return null;
  const usage = await personalStorageUsage(app.db, {
    userId,
    presignTtlSec: app.config.storage.presignTtlSec,
    excludeFileId: fileId,
  });
  const held = phase === 'commit' ? usage.usedBytes : usage.usedBytes + usage.pendingBytes;
  if (held + Number(sizeBytes) <= quota) return null;
  return {
    code: STORAGE_QUOTA_CODE,
    message:
      'Your storage is full. Files you already have are untouched — delete some to make room, then try again.',
    usedBytes: usage.usedBytes,
    quotaBytes: quota,
  };
}
