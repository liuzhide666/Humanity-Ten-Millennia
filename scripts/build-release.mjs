import { createHash } from 'node:crypto'
import { execFileSync } from 'node:child_process'
import { readFileSync, readdirSync, writeFileSync } from 'node:fs'
import path from 'node:path'

const release = JSON.parse(readFileSync('release-manifest.json', 'utf8'))
const commit = execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim()
const sourceDirty = Boolean(execFileSync('git', ['status', '--porcelain'], { encoding: 'utf8' }).trim())
if (!/^(?:[0-9a-f]{40}|[0-9a-f]{64})$/.test(commit)) throw new Error('Expected a verified Git SHA')
const root = 'dist'
const files = readdirSync(root, { recursive: true, withFileTypes: true }).filter(entry => entry.isFile() && entry.name !== 'release.json')
  .map(entry => path.relative(root, path.join(entry.parentPath, entry.name)).split(path.sep).join('/')).sort()
const entries = files.map(file => [file, createHash('sha256').update(readFileSync(path.join(root, file))).digest('hex')])
const workerBuild = createHash('sha256').update(readFileSync('build-worker/worker.mjs')).digest('hex')
const build = createHash('sha256').update(JSON.stringify({ entries, workerBuild })).digest('hex')
writeFileSync(path.join(root, 'release.json'), JSON.stringify({ ...release, commit, build, workerBuild, sourceDirty }, null, 2) + '\n')
console.log(`${release.gameVersion} / ${commit} / ${build}`)
