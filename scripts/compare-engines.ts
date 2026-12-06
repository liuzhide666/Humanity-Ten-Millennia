import { spawnSync } from 'node:child_process'
import { mkdirSync, writeFileSync } from 'node:fs'
import { dirname } from 'node:path'
import { createWorld, step } from '../packages/engine/simulation'
import { referenceHashes } from '../packages/protocol/reference-hash'

const cases = [
  { seed: '2026120601', quarters: 12, climate: 1 },
  ...['2026120601', '0', '7271720', '9007199254740993', '18446744073709551615'].map(seed => ({ seed, quarters: 2000, climate: undefined })),
]
const python = spawnSync(process.env.HTM_PYTHON ?? 'python', ['qa/cross_engine_reference.py'], {
  encoding: 'utf8', input: JSON.stringify(cases), maxBuffer: 32 * 2 ** 20,
})
if (python.status !== 0) throw new Error(python.stderr || String(python.error))
const oracle = JSON.parse(python.stdout)
const report = cases.map((item, index) => {
  const world = createWorld(item.seed)
  const target = oracle[index]
  const errors: unknown[] = []
  let differingFields = 0
  let maxFloatDelta = 0
  let compared = 0
  function compare(actual: unknown, expected: unknown, path: string) {
    if (typeof expected === 'number' && typeof actual === 'number') {
      compared++
      const delta = Math.abs(actual - expected)
      const discrete = /age_quarters|_id|_index$|_g$|\.quarter$|\.total_pop$|\.births$|\.deaths$|\.season$|_count$|_err$/.test(path) &&
        !path.endsWith('grain_scarcity_index')
      if (!discrete) maxFloatDelta = Math.max(maxFloatDelta, delta)
      if (discrete ? delta === 0 : delta <= 1e-9) return
    } else if (expected !== null && actual !== null && typeof expected === 'object' && typeof actual === 'object') {
      const a = actual as Record<string, unknown>, e = expected as Record<string, unknown>
      const keys = Object.keys(e)
      if (Object.keys(a).length !== keys.length) throw new Error(`Field count differs at ${path}`)
      for (const name of keys) compare(a[name], e[name], `${path}.${name}`)
      return
    } else if (actual === expected) return
    differingFields++
    if (errors.length < 12) errors.push({ path, actual, expected })
  }
  let last
  const start = performance.now()
  for (let q = 1; q <= item.quarters; q++) {
    last = step(world, item.climate, false).summary
    compare(last, target.summaries[q - 1], `quarter${q}.summary`)
    if (target.states[q]) compare(world.state, target.states[q], `quarter${q}.state`)
  }
  const typescript = referenceHashes(world.state, world.config)
  return { ...item, elapsedMs: Math.round(performance.now() - start), compared, differingFields, maxFloatDelta,
    finalPopulation: last?.total_pop, pythonPopulation: target.summaries.at(-1).total_pop, typescript, python: target.hashes, errors }
})
const file = process.env.HTM_CROSS_REPORT ?? 'qa/generated/cross-engine.json'
mkdirSync(dirname(file), { recursive: true }); writeFileSync(file, JSON.stringify(report, null, 2) + '\n')
console.log(JSON.stringify(report.map(({ seed, quarters, compared, differingFields, maxFloatDelta, finalPopulation, errors }) => ({ seed, quarters, compared, differingFields, maxFloatDelta, finalPopulation, errors: errors.slice(0, 2) })), null, 2))
if (report.some(result => result.differingFields > 0)) process.exitCode = 1
