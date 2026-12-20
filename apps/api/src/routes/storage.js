import { personalStorageUsage, userQuotaBytes } from '../lib/storage-quota.js';

/**
 * Deployment-level storage status (Epic 14, ATTACHMENTS.md §6) — the app's
 * honest "are attachments on?" probe. Deployment state, not workspace state:
 * one bucket serves the whole install, so there is nothing per-workspace to
 * ask. Limits ride along so clients can fail oversized picks fast, before
 * wasting an upload round-trip.
 *
 * OPH-498 adds the person's own side: `/me/storage` — how much of their
 * ceiling the workspaces they own hold (ADR-0073). The meter in the rail and
 * in Settings reads it.
 */
export default async function storageRoutes(app) {
  app.get(
    '/storage',
    {
      onRequest: [app.authenticate],
      schema: {
        response: {
          200: {
            type: 'object',
            properties: {
              configured: { type: 'boolean' },
              maxUploadBytes: { type: 'integer' },
              presignTtlSec: { type: 'integer' },
            },
          },
        },
      },
    },
    async () => ({
      configured: app.storage.enabled,
      maxUploadBytes: app.storage.maxUploadBytes,
      presignTtlSec: app.storage.presignTtlSec,
    }),
  );

  app.get(
    '/me/storage',
    {
      onRequest: [app.authenticate],
      schema: {
        response: {
          200: {
            type: 'object',
            properties: {
              // Ready files in the workspaces this person owns.
              usedBytes: { type: 'integer' },
              // The ceiling, or null when the instance sets none.
              quotaBytes: { type: ['integer', 'null'] },
              fileCount: { type: 'integer' },
            },
          },
        },
      },
    },
    async (request) => {
      const usage = await personalStorageUsage(app.db, {
        userId: request.user.id,
        presignTtlSec: app.config.storage.presignTtlSec,
      });
      return {
        usedBytes: usage.usedBytes,
        quotaBytes: userQuotaBytes(app.config),
        fileCount: usage.fileCount,
      };
    },
  );
}
