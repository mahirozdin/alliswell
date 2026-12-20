import { describe, it, expect } from 'vitest';
import { buildTestApp, registerUser, addMember } from '../helpers/authed.js';
import { fakeStorage } from '../helpers/fakestorage.js';
import { loadConfig } from '../../src/config.js';

// OPH-498 (ADR-0073) — the per-person storage quota of the hosted service.
// The owner's rule: one personal account holds at most STORAGE_USER_QUOTA_MB
// of files (500 on alliswell.space); unset means no ceiling (self-hosting).
// "Personal" = the workspaces the person owns. A workspace somebody else owns
// is not this person's storage.

const MB = 1024 * 1024;

function configWith(env = {}) {
  return loadConfig({ NODE_ENV: 'test', RATE_LIMIT_AUTH_MAX: '1000', ...env });
}

async function setup({ quotaMb } = {}) {
  const store = fakeStorage();
  const config = configWith(
    quotaMb === undefined ? {} : { STORAGE_USER_QUOTA_MB: String(quotaMb) },
  );
  const { app, tables } = await buildTestApp({ config, storage: store });
  const session = await registerUser(app, { email: `quota-${Math.random()}@example.com` });
  const project = await app.inject({
    method: 'POST',
    url: `/api/v1/workspaces/${session.workspace.id}/projects`,
    headers: session.headers,
    payload: { name: 'Quota project' },
  });
  expect(project.statusCode).toBe(201);
  return { app, tables, store, session, projectId: project.json().id };
}

function declare(ctx, sizeBytes, { session = ctx.session, workspaceId, projectId } = {}) {
  return ctx.app.inject({
    method: 'POST',
    url: `/api/v1/workspaces/${workspaceId ?? session.workspace.id}/files`,
    headers: session.headers,
    payload: {
      targetType: 'project',
      targetId: projectId ?? ctx.projectId,
      name: 'belge.pdf',
      sizeBytes,
      mime: 'application/pdf',
    },
  });
}

async function upload(ctx, sizeBytes, opts = {}) {
  const init = await declare(ctx, sizeBytes, opts);
  expect(init.statusCode).toBe(201);
  const { file } = init.json();
  ctx.store.objects.set(`ws/${file.workspaceId}/${file.id}`, sizeBytes);
  const done = await ctx.app.inject({
    method: 'POST',
    url: `/api/v1/files/${file.id}/complete`,
    headers: (opts.session ?? ctx.session).headers,
  });
  expect(done.statusCode).toBe(200);
  return file;
}

function usage(ctx, session = ctx.session) {
  return ctx.app.inject({ method: 'GET', url: '/api/v1/me/storage', headers: session.headers });
}

describe('config: STORAGE_USER_QUOTA_MB', () => {
  it('is unlimited when unset or 0, bytes when set', () => {
    expect(configWith().storage.userQuotaBytes).toBeNull();
    expect(configWith({ STORAGE_USER_QUOTA_MB: '0' }).storage.userQuotaBytes).toBeNull();
    expect(configWith({ STORAGE_USER_QUOTA_MB: '500' }).storage.userQuotaBytes).toBe(500 * MB);
  });

  it('refuses a negative or non-numeric value', () => {
    expect(() => configWith({ STORAGE_USER_QUOTA_MB: '-1' })).toThrow(/STORAGE_USER_QUOTA_MB/);
    expect(() => configWith({ STORAGE_USER_QUOTA_MB: '500mb' })).toThrow(/STORAGE_USER_QUOTA_MB/);
  });
});

describe('GET /me/storage', () => {
  it('answers 401 without a session', async () => {
    const ctx = await setup({ quotaMb: 1 });
    const res = await ctx.app.inject({ method: 'GET', url: '/api/v1/me/storage' });
    expect(res.statusCode).toBe(401);
    await ctx.app.close();
  });

  it('starts at zero and reports the ceiling', async () => {
    const ctx = await setup({ quotaMb: 500 });
    const res = await usage(ctx);
    expect(res.statusCode).toBe(200);
    expect(res.json()).toEqual({ usedBytes: 0, quotaBytes: 500 * MB, fileCount: 0 });
    await ctx.app.close();
  });

  it('counts ready files only, and a deleted file gives its space back', async () => {
    const ctx = await setup({ quotaMb: 500 });
    const a = await upload(ctx, 300 * 1024);
    await upload(ctx, 200 * 1024);
    // An upload still in flight is not "used" yet.
    expect((await declare(ctx, 50 * 1024)).statusCode).toBe(201);
    expect((await usage(ctx)).json()).toEqual({
      usedBytes: 500 * 1024,
      quotaBytes: 500 * MB,
      fileCount: 2,
    });

    const del = await ctx.app.inject({
      method: 'DELETE',
      url: `/api/v1/files/${a.id}`,
      headers: ctx.session.headers,
    });
    expect(del.statusCode).toBe(204);
    expect((await usage(ctx)).json()).toMatchObject({ usedBytes: 200 * 1024, fileCount: 1 });
    await ctx.app.close();
  });

  it('reports a null ceiling on an instance without a quota', async () => {
    const ctx = await setup();
    await upload(ctx, 1024);
    expect((await usage(ctx)).json()).toEqual({ usedBytes: 1024, quotaBytes: null, fileCount: 1 });
    await ctx.app.close();
  });

  it('counts every workspace the person owns, and none they only belong to', async () => {
    const ctx = await setup({ quotaMb: 500 });
    await upload(ctx, 1000);
    const other = await registerUser(ctx.app, { email: `other-${Math.random()}@example.com` });
    addMember(ctx.tables, { workspaceId: other.workspace.id, user: ctx.session.user });
    const theirProject = await ctx.app.inject({
      method: 'POST',
      url: `/api/v1/workspaces/${other.workspace.id}/projects`,
      headers: other.headers,
      payload: { name: 'Theirs' },
    });
    await upload(ctx, 7000, {
      workspaceId: other.workspace.id,
      projectId: theirProject.json().id,
    });
    expect((await usage(ctx)).json()).toMatchObject({ usedBytes: 1000, fileCount: 1 });
    await ctx.app.close();
  });
});

describe('the quota at upload time', () => {
  it('lets an upload through that lands exactly on the ceiling', async () => {
    const ctx = await setup({ quotaMb: 1 });
    await upload(ctx, MB - 100);
    await upload(ctx, 100);
    expect((await usage(ctx)).json()).toMatchObject({ usedBytes: MB });
    await ctx.app.close();
  });

  it('refuses the declaration that would cross it, and stores nothing', async () => {
    const ctx = await setup({ quotaMb: 1 });
    await upload(ctx, MB - 100);
    const res = await declare(ctx, 101);
    expect(res.statusCode).toBe(403);
    expect(res.json().code).toBe('STORAGE_QUOTA_EXCEEDED');
    expect(ctx.tables.files).toHaveLength(1);
    await ctx.app.close();
  });

  it('a single file larger than the whole quota is refused up front', async () => {
    const ctx = await setup({ quotaMb: 1 });
    const res = await declare(ctx, MB + 1);
    expect(res.statusCode).toBe(403);
    expect(res.json().code).toBe('STORAGE_QUOTA_EXCEEDED');
    await ctx.app.close();
  });

  it('uploads in flight count, so parallel uploads cannot walk past it', async () => {
    const ctx = await setup({ quotaMb: 1 });
    expect((await declare(ctx, 600 * 1024)).statusCode).toBe(201);
    const second = await declare(ctx, 600 * 1024);
    expect(second.statusCode).toBe(403);
    expect(second.json().code).toBe('STORAGE_QUOTA_EXCEEDED');
    await ctx.app.close();
  });

  it('an abandoned upload whose URL has expired holds no space', async () => {
    const ctx = await setup({ quotaMb: 1 });
    expect((await declare(ctx, 900 * 1024)).statusCode).toBe(201);
    // Older than the presigned PUT's lifetime: those bytes can never land.
    ctx.tables.files[0].created_at = new Date(Date.now() - 2 * 60 * 60 * 1000);
    expect((await declare(ctx, 900 * 1024)).statusCode).toBe(201);
    await ctx.app.close();
  });

  it('is checked again at completion against what storage measured', async () => {
    const ctx = await setup({ quotaMb: 1 });
    const init = await declare(ctx, 600 * 1024);
    expect(init.statusCode).toBe(201);
    const { file } = init.json();
    // Space taken behind the declaration's back (another door, a race).
    ctx.tables.files.push({
      ...ctx.tables.files[0],
      id: '01JQUOTAOTHERREADYFILE0000',
      storage_key: 'ws/x/other',
      size_bytes: 600 * 1024,
      status: 'ready',
    });
    ctx.store.objects.set(`ws/${file.workspaceId}/${file.id}`, 600 * 1024);
    const done = await ctx.app.inject({
      method: 'POST',
      url: `/api/v1/files/${file.id}/complete`,
      headers: ctx.session.headers,
    });
    expect(done.statusCode).toBe(403);
    expect(done.json().code).toBe('STORAGE_QUOTA_EXCEEDED');
    // Refused for good: the attempt and its bytes are gone, not left to hold space.
    expect(ctx.tables.files.find((r) => r.id === file.id)).toBeUndefined();
    expect(ctx.store.removed).toContain(`ws/${file.workspaceId}/${file.id}`);
    await ctx.app.close();
  });

  it('never limits an upload into a workspace the person does not own', async () => {
    const ctx = await setup({ quotaMb: 1 });
    await upload(ctx, MB);
    const owner = await registerUser(ctx.app, { email: `owner-${Math.random()}@example.com` });
    addMember(ctx.tables, { workspaceId: owner.workspace.id, user: ctx.session.user });
    const theirProject = await ctx.app.inject({
      method: 'POST',
      url: `/api/v1/workspaces/${owner.workspace.id}/projects`,
      headers: owner.headers,
      payload: { name: 'Shared' },
    });
    const res = await declare(ctx, 5 * MB, {
      workspaceId: owner.workspace.id,
      projectId: theirProject.json().id,
    });
    expect(res.statusCode).toBe(201);
    await ctx.app.close();
  });

  it('leaves an instance without a quota exactly as it was', async () => {
    const ctx = await setup();
    await upload(ctx, 400 * MB);
    expect((await declare(ctx, 400 * MB)).statusCode).toBe(201);
    await ctx.app.close();
  });
});

describe("a file the server writes on a person's behalf", () => {
  const PNG_TYPE = { mime: 'image/png', ext: 'png', match: (b) => b[0] === 0x89 };

  it('counts against the same ceiling, and over it nothing is written', async () => {
    const { storeServerFile } = await import('../../src/lib/server-files.js');
    const ctx = await setup({ quotaMb: 1 });
    await upload(ctx, MB - 10);
    const body = Buffer.alloc(11, 0x89);
    const err = await storeServerFile(ctx.app, {
      workspaceId: ctx.session.workspace.id,
      targetType: 'project',
      targetId: ctx.projectId,
      body,
      types: [PNG_TYPE],
      uploadedBy: ctx.session.user.id,
    }).then(
      () => null,
      (e) => e,
    );
    expect(err?.code).toBe('STORAGE_QUOTA_EXCEEDED');
    expect(ctx.tables.files).toHaveLength(1);

    // Ten bytes still fit.
    const row = await storeServerFile(ctx.app, {
      workspaceId: ctx.session.workspace.id,
      targetType: 'project',
      targetId: ctx.projectId,
      body: Buffer.alloc(10, 0x89),
      types: [PNG_TYPE],
      uploadedBy: ctx.session.user.id,
    });
    expect(row.status).toBe('ready');
    await ctx.app.close();
  });
});
