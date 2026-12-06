import { MAX_QUARTER, population } from '../../packages/engine/model'
import { applyCommand, createWorld, step, type Command, type World } from '../../packages/engine/simulation'
import { forkWorld, getSnapshot, maxSaveBytes, replay, restoreSnapshot } from '../../packages/protocol/game-save'
import { canonicalJson, hashText } from '../../packages/protocol/reference-hash'
import type { LabPoint, LabResult, WorkerReply, WorkerRequest, WorkerResponse, WorldView } from './messages'

let world = createWorld()

function view(source: World): WorldView {
  const history = source.history
  const interval = Math.max(1, Math.ceil(history.length / 180))
  return {
    quarter: source.state.quarter_index, seed: source.config.world_seed, region: source.state.settlements, policy: source.policies,
    reserve: source.config.factor_granary_reserve, pending: source.pending, experiment: source.experiment,
    last: history.at(-1) ?? null, recent: history.slice(-12),
    trend: history.filter((_, i) => i % interval === 0 || i === history.length - 1).map(tick => tick.summary),
    plotQuarter: source.state.quarter_index,
  }
}

function exportWorld(source: World) {
  const raw = JSON.stringify(getSnapshot(source))
  if (new Blob([raw]).size > maxSaveBytes) throw new Error('存档超过 64 MiB 上限。原有存档仍可读取。')
  return { raw, quarter: source.state.quarter_index, seed: source.config.world_seed, name: source.experiment.label }
}

function experiment(years: number, settlement: number): LabResult {
  if (!Number.isInteger(years) || years < 1 || years > 500 || world.state.quarter_index + years * 4 > MAX_QUARTER) throw new Error('实验长度须为 1 至 500 年，且在存档支持范围内。')
  const from = world.state.quarter_index
  const source = getSnapshot(world).hashes.snapshot
  const started = performance.now()
  const policies: Command[] = [{ type: 'reserve', settlement, enabled: true }, { type: 'reserve', settlement, enabled: false }]
  const commonInterventions = world.pending.filter(order => order.due < from + years * 4)
  const reserved = commonInterventions.filter(order => order.command.type === 'reserve' && order.command.settlement === settlement)
  const interventionQuarter = Math.max(from, ...reserved.map(order => order.due + 1))
  if (interventionQuarter >= from + years * 4) throw new Error('已登记的储备指令占满实验窗口，可延长实验年数。')
  const traces = policies.map((policy, i) => {
    const fork = forkWorld(world, i === 0 ? 'A · 保持储备' : 'B · 关闭储备')
    const order = applyCommand(fork, policy, interventionQuarter)
    const initial = fork.state.settlements.find(s => s.settlement_id === settlement)!
    const last = fork.history.at(-1)?.settlements.find(row => row.id === settlement)
    const points: LabPoint[] = [{ q: from, pop: population(initial.age_quarters), grain: initial.grain_stock_g, kcal: last?.kcal ?? 2050, deaths: 0, migration: 0, ...initial.inst }]
    let deaths = 0, migration = 0
    for (let q = 1; q <= years * 4; q++) {
      const tick = step(fork, undefined, false)
      const row = tick.settlements.find(entry => entry.id === settlement)!
      deaths += row.deaths
      migration += row.arriving - row.leaving
      points.push({ q: from + q, pop: row.pop, grain: row.grain, kcal: row.kcal, deaths, migration, ...row.institution })
    }
    return { points, order }
  })
  return { id: hashText(canonicalJson({ source, policies, years, interventionQuarter })), source, seed: world.config.world_seed, from, years, settlement,
    model: world.config, durationMs: Math.round(performance.now() - started), commonInterventions,
    interventions: traces.map(trace => trace.order), a: traces[0].points, b: traces[1].points }
}

function handle(input: WorkerRequest): WorkerResponse {
  switch (input.kind) {
    case 'new': world = createWorld(input.seed); return view(world)
    case 'load': {
      const candidate = restoreSnapshot(input.raw)
      // Recompute the future-determining state independently of the supplied hashes.
      replay(candidate)
      world = candidate
      return view(world)
    }
    case 'step': {
      if (!Number.isInteger(input.count) || input.count < 1 || input.count > 2000 || world.state.quarter_index + input.count > MAX_QUARTER) {
        throw new Error('推进季度超出可用范围。')
      }
      for (let i = 0; i < input.count; i++) step(world)
      return view(world)
    }
    case 'command': applyCommand(world, input.command, input.due); return view(world)
    case 'current': return view(world)
    case 'snapshot': return exportWorld(world)
    case 'fork': return exportWorld(forkWorld(world, input.label))
    case 'replay': return view(replay(world, input.quarter))
    case 'lab': return experiment(input.years, input.settlement)
  }
}

globalThis.addEventListener('message', (event: MessageEvent<{ id: number; request: WorkerRequest }>) => {
  const { id, request } = event.data
  let reply: WorkerReply
  try { reply = { id, value: handle(request) } }
  catch (err) { reply = { id, error: err instanceof Error ? err.message : String(err) } }
  globalThis.postMessage(reply)
})
