import { createHash } from 'node:crypto'
import { readFileSync, readdirSync, writeFileSync } from 'node:fs'
import path from 'node:path'
import { execFileSync } from 'node:child_process'

const mode = process.argv[2] ?? 'deploy'
const base = 'https://api.cloudflare.com/client/v4'
const release = JSON.parse(readFileSync('dist/release.json', 'utf8'))
const worker = readFileSync('build-worker/worker.mjs')
const name = `htm-candidate-${release.commit.slice(0, 12)}-${release.build.slice(0, 8)}`
const hash = content => createHash('sha256').update(content).digest('hex')
const account = process.env.HTM_CF_ACCOUNT
const mime = new Map([['.js', 'text/javascript; charset=utf-8'], ['.html', 'text/html; charset=utf-8'],
  ['.css', 'text/css; charset=utf-8'], ['.json', 'application/json; charset=utf-8'], ['.txt', 'text/plain; charset=utf-8']])
const assets = readdirSync('dist', { withFileTypes: true, recursive: true }).filter(entry => entry.isFile() && entry.name !== '_headers')
  .map(entry => {
    const relative = path.relative('dist', path.join(entry.parentPath, entry.name)).split(path.sep).join('/')
    const bytes = readFileSync(path.join('dist', relative))
    return { url: `/${relative}`, bytes, hash: hash(bytes).slice(0, 32), size: bytes.byteLength, mime: mime.get(path.extname(relative)) }
  })
const manifest = Object.fromEntries(assets.map(({ url, hash, size }) => [url, { hash, size }]))
const compatibility_date = '2025-09-15'
const config = { html_handling: 'auto-trailing-slash', not_found_handling: 'none',
  run_worker_first: ['/', '/api', '/api/*', '/release.json'], _headers: readFileSync('dist/_headers', 'utf8') }

if (release.channel !== 'candidate' || release.independentAcceptance !== null || release.sourceDirty !== false || release.services.cloudSave !== false ||
  release.workerBuild !== hash(worker) || !assets.every(asset => asset.mime)) throw new Error('Invalid isolated candidate artifact')

async function api(token, method, route, payload) {
  const headers = new Headers({ Authorization: `Bearer ${token}` })
  const isForm = payload instanceof FormData
  if (payload && !isForm) headers.set('Content-Type', 'application/json')
  const response = await fetch(base + route, { method, headers, signal: AbortSignal.timeout(60_000),
    body: payload ? (isForm ? payload : JSON.stringify(payload)) : undefined })
  const body = await response.json().catch(() => ({}))
  if (!response.ok || body.success !== true) {
    throw new Error(`${method} ${route} HTTP ${response.status} (${body.errors?.map(e => e.code).join(', ') || 'no error code'})`)
  }
  return body.result
}

async function uploadBuckets(token, buckets, accountId) {
  let completion = token
  for (const bucket of buckets) {
    const form = new FormData()
    for (const key of bucket) {
      const asset = assets.find(asset => asset.hash === key)
      if (!asset) throw new Error('Unknown asset hash in upload session')
      form.append(key, new Blob([asset.bytes.toString('base64')], { type: asset.mime }), key)
    }
    const result = await api(token, 'POST', `/accounts/${accountId}/workers/assets/upload?base64=true`, form)
    if (result?.jwt) completion = result.jwt
  }
  return completion
}

if (mode === 'manifest') {
  console.log(JSON.stringify({ name, manifest, config, compatibility_date }))
} else if (mode === 'upload-assets') {
  // The session JWT is passed on stdin. Workers credentials never enter a build artifact.
  const { token, buckets, accountId } = JSON.parse(readFileSync(0, 'utf8'))
  const completion = await uploadBuckets(token, buckets, accountId)
  writeFileSync(1, JSON.stringify({ jwt: completion }))
} else if (mode === 'deploy') {
  const token = process.env.HTM_CF_TOKEN
  if (!token || !account || !/^[0-9a-f]{32}$/.test(account)) throw new Error('Set HTM_CF_TOKEN and HTM_CF_ACCOUNT in a secure local environment')
  const git = execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim()
  if (git !== release.commit || execFileSync('git', ['status', '--porcelain'], { encoding: 'utf8' }).trim()) {
    throw new Error('Build and deploy the verified clean source commit')
  }
  const prefix = `/accounts/${account}/workers`
  const subdomain = await api(token, 'GET', `${prefix}/subdomain`)
  const project = `${prefix}/scripts/${name}`
  const pending = await api(token, 'POST', `${project}/assets-upload-session`, { manifest })
  const jwt = await uploadBuckets(pending.jwt, pending.buckets, account)
  const form = new FormData()
  form.append('metadata', new Blob([JSON.stringify({ main_module: 'worker.mjs', compatibility_date,
    assets: { jwt, config }, bindings: [{ name: 'ASSETS', type: 'assets' }] })], { type: 'application/json' }))
  form.append('worker.mjs', new Blob([worker], { type: 'application/javascript+module' }), 'worker.mjs')
  const uploaded = await api(token, 'PUT', project, form)
  await api(token, 'POST', `${project}/subdomain`, { enabled: true, previews_enabled: false })
  const enabled = await api(token, 'GET', `${project}/subdomain`)
  if (!enabled.enabled || !subdomain.subdomain) throw new Error('Candidate address is not enabled')
  const url = `https://${uploaded.id ?? name}.${subdomain.subdomain}.workers.dev/`
  const health = await fetch(new URL('api/health', url), { cache: 'no-store', signal: AbortSignal.timeout(15_000) })
  const body = await health.json().catch(() => ({}))
  if (!health.ok || !body.ok || body.commit !== release.commit || body.build !== release.build) throw new Error(`Candidate HTTP verification pending: ${health.status}`)
  console.log(JSON.stringify({ id: uploaded.id, url, commit: release.commit, build: release.build }, null, 2))
} else {
  throw new Error('Unknown candidate deploy operation')
}
