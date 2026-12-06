import { expect, test } from 'vitest'
import { handleRequest } from '../apps/api/worker'
import source from '../release-manifest.json'

const manifest = { ...source, commit: '9771183071bcfd264134fa59bbdff5cabff1a045', build: 'a'.repeat(64), workerBuild: 'b'.repeat(64), sourceDirty: false }
const assets = { fetch: async (request: Request) => new URL(request.url).pathname === '/release.json'
  ? Response.json(manifest) : new Response('World index', { headers: { 'content-type': 'text/html' } }) }

test('reports exact active artifact, protocol identities, and local-only services', async () => {
  const response = await handleRequest(new Request('https://local.test/api/health'), { ASSETS: assets })
  expect(response.status).toBe(200)
  expect(response.headers.get('cache-control')).toBe('no-store')
  expect(await response.json()).toEqual({ ok: true, ...manifest })
  const release = await handleRequest(new Request('https://local.test/release.json'), { ASSETS: assets })
  expect(await release.json()).toEqual(manifest)
})

test('rejects invalid API routes and methods without providing a cloud write surface', async () => {
  const env = { ASSETS: assets }
  expect((await handleRequest(new Request('https://local.test/api/worlds', { method: 'POST' }), env)).status).toBe(404)
  expect((await handleRequest(new Request('https://local.test/api/health', { method: 'POST' }), env)).status).toBe(405)
  expect((await handleRequest(new Request('https://local.test/api/health', { method: 'HEAD' }), env)).status).toBe(200)
  expect((await handleRequest(new Request('https://local.test/'), env)).status).toBe(200)
})

test('returns 503 when version metadata is missing or invalid', async () => {
  const corrupt = { ASSETS: { fetch: async () => Response.json({ gameVersion: 'unknown' }) } }
  expect((await handleRequest(new Request('https://local.test/api/health'), corrupt)).status).toBe(503)
})

test('rejects a mislabeled or uncommitted build before announcing health', async () => {
  for (const mislabeled of [{ ...manifest, ok: false }, { ...manifest, decision: 'DEC-X' }, { ...manifest, sourceDirty: true }]) {
    const binding = { fetch: async () => Response.json(mislabeled) }
    expect((await handleRequest(new Request('https://local.test/api/health'), { ASSETS: binding })).status).toBe(503)
  }
})
