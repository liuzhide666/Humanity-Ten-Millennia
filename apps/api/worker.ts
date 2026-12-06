import release from '../../release-manifest.json'

interface Env { ASSETS: { fetch(request: Request): Promise<Response> } }
const policy = "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; connect-src 'self'; worker-src 'self'; img-src 'self' data:; base-uri 'none'; frame-ancestors 'none'; object-src 'none'"

function response(request: Request, body: object, status = 200, headers: HeadersInit = {}) {
  return new Response(request.method === 'HEAD' ? null : JSON.stringify(body), {
    status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store',
      'x-content-type-options': 'nosniff', ...headers },
  })
}

export async function handleRequest(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url)
  const health = url.pathname === '/api/health'
  if (health || url.pathname === '/release.json') {
    if (request.method !== 'GET' && request.method !== 'HEAD') return response(request, { error: 'method_not_allowed' }, 405, { Allow: 'GET, HEAD' })
    try {
      const asset = await env.ASSETS.fetch(new Request(new URL('/release.json', url)))
      if (!asset.ok) throw new Error('version manifest unavailable')
      const manifest = await asset.json() as Record<string, unknown>
      if (!manifest || Object.keys(manifest).length !== Object.keys(release).length + 4 ||
        !Object.entries(release).every(([key, expected]) => JSON.stringify(manifest[key]) === JSON.stringify(expected)) ||
        typeof manifest.commit !== 'string' || !/^(?:[0-9a-f]{40}|[0-9a-f]{64})$/.test(manifest.commit) ||
        typeof manifest.build !== 'string' || !/^[0-9a-f]{64}$/.test(manifest.build) ||
        typeof manifest.workerBuild !== 'string' || !/^[0-9a-f]{64}$/.test(manifest.workerBuild) || manifest.sourceDirty !== false) {
        throw new Error('version manifest invalid')
      }
      return response(request, health ? { ...manifest, ok: true } : manifest)
    } catch { return response(request, { ok: false, error: 'release_manifest_invalid' }, 503) }
  }
  if (url.pathname === '/api' || url.pathname.startsWith('/api/')) return response(request, { error: 'route_not_found' }, 404)
  if (request.method !== 'GET' && request.method !== 'HEAD') return response(request, { error: 'method_not_allowed' }, 405, { Allow: 'GET, HEAD' })
  const asset = await env.ASSETS.fetch(request)
  const headers = new Headers(asset.headers)
  headers.set('x-content-type-options', 'nosniff')
  headers.set('referrer-policy', 'strict-origin-when-cross-origin')
  if (headers.get('content-type')?.includes('text/html')) {
    headers.set('content-security-policy', policy)
    headers.set('cache-control', 'no-cache')
  }
  return new Response(request.method === 'HEAD' ? null : asset.body, { status: asset.status, headers })
}

export default { fetch: handleRequest }
