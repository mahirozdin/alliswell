import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { buildApp } from '../../src/app.js';
import { loadConfig } from '../../src/config.js';
import { storageTestEnv, ensureBucket } from '../helpers/minio.js';

// OPH-498 (ADR-0073) — the per-person ceiling over REAL MySQL rows and MinIO
// objects: what the unit suite proves on the fake db, measured here on the
// queries production runs.
const enabled = process.env.INTEGRATION === '1';
const MB = 1024 * 1024;

describe.runIf(enabled)('integration: per-person storage quota (MySQL + MinIO)', () => {
  let app;
  let headers;
  let workspaceId;
  let projectId;

  beforeAll(async () => {
    const config = loadConfig({
      ...process.env,
      ...storageTestEnv(),
      STORAGE_USER_QUOTA_MB: '1',
      NODE_ENV: 'test',
    });
    await ensureBucket(config.storage);
    app = await buildApp({ config });

    const reg = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/register',
      payload: { email: `quota-int-${Date.now()}@example.com`, password: 'integration-pass-1' },
    });
    expect(reg.statusCode).toBe(201);
    headers = { authorization: `Bearer ${reg.json().tokens.accessToken}` };
    workspaceId = reg.json().workspace.id;
    const project = await app.inject({
      method: 'POST',
      url: `/api/v1/workspaces/${workspaceId}/projects`,
      headers,
      payload: { name: 'Quota integration' },
    });
    projectId = project.json().id;
  });

  afterAll(async () => {
    if (app) await app.close();
  });

  const declare = (sizeBytes) =>
    app.inject({
      method: 'POST',
      url: `/api/v1/workspaces/${workspaceId}/files`,
      headers,
      payload: { targetType: 'project', targetId: projectId, name: 'q.txt', sizeBytes },
    });

  it('a landed file is counted, and the upload that would cross the ceiling is refused', async () => {
    const body = 'twenty-six bytes exactly!!';
    const init = await declare(26);
    expect(init.statusCode).toBe(201);
    const { file, upload } = init.json();
    const put = await fetch(upload.url, { method: 'PUT', headers: upload.headers, body });
    expect(put.status).toBe(200);
    const done = await app.inject({
      method: 'POST',
      url: `/api/v1/files/${file.id}/complete`,
      headers,
    });
    expect(done.statusCode).toBe(200);

    const usage = await app.inject({ method: 'GET', url: '/api/v1/me/storage', headers });
    expect(usage.json()).toEqual({ usedBytes: 26, quotaBytes: MB, fileCount: 1 });

    const over = await declare(MB - 25);
    expect(over.statusCode).toBe(403);
    expect(over.json().code).toBe('STORAGE_QUOTA_EXCEEDED');
    expect((await declare(MB - 26)).statusCode).toBe(201);
  });
});
