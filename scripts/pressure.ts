import { arch, cpus, platform } from 'node:os'
import { mkdirSync, writeFileSync } from 'node:fs'
import { dirname } from 'node:path'
import { createWorld, step } from '../packages/engine/simulation'
import { referenceHashes } from '../packages/protocol/reference-hash'

const seeds = Array.from({ length: 100 }, (_, i) => BigInt.asUintN(64, 0x9e3779b97f4a7c15n * BigInt(i) + 2026120601n).toString())
const runStart = performance.now()
const result = []
for (const seed of seeds) {
  const world = createWorld(seed)
  const started = performance.now()
  let maxPopError = 0, maxGrainError = 0, lastPopulation = 1200, minPopulation = 1200, meanKcal = 0
  let maxLaborExcess = 0, minStock = Infinity, quarters = 0, error: string | undefined
  try {
    for (; quarters < 2000; quarters++) {
      const tick = step(world, undefined, false)
      const { summary } = tick
      maxPopError = Math.max(maxPopError, Math.abs(summary.pop_err))
      maxGrainError = Math.max(maxGrainError, Math.abs(summary.grain_err_g))
      lastPopulation = summary.total_pop
      minPopulation = Math.min(minPopulation, lastPopulation)
      meanKcal += summary.pop_weighted_kcal_day
      for (const row of tick.settlements) {
        maxLaborExcess = Math.max(maxLaborExcess, Object.values(row.labor).reduce((a, b) => a + b, 0) - row.workers)
        minStock = Math.min(minStock, row.grain)
      }
    }
  } catch (e) { error = e instanceof Error ? e.message : String(e) }
  const elapsedMs = performance.now() - started
  result.push({ seed, quarters, error, elapsedMs, maxPopError, maxGrainError, maxLaborExcess, minStock,
    lastPopulation, minPopulation, meanKcal: quarters ? meanKcal / quarters : null, finalHash: referenceHashes(world.state, world.config).H_snapshot })
  if (result.length % 20 === 0) console.log(`${result.length}/${seeds.length} completed`)
}
const elapsed = result.map(row => row.elapsedMs).sort((a, b) => a - b)
const summary = { environment: { node: process.version, platform: platform(), arch: arch(), cpu: cpus()[0]?.model },
  planned: seeds.length, passed: result.filter(row => row.quarters === 2000 && !row.error).length,
  totalRuntimeMs: performance.now() - runStart, p50Ms: elapsed[49], p95Ms: elapsed[94], maxMs: elapsed.at(-1),
  maxPopError: Math.max(...result.map(row => row.maxPopError)), maxGrainError: Math.max(...result.map(row => row.maxGrainError)) }
const output = process.env.HTM_PRESSURE_REPORT ?? 'qa/generated/pressure-500-years.json'
mkdirSync(dirname(output), { recursive: true }); writeFileSync(output, JSON.stringify({ summary, seeds: result }, null, 2) + '\n')
console.log(summary)
if (summary.passed !== seeds.length || summary.maxPopError || summary.maxGrainError) process.exitCode = 1
