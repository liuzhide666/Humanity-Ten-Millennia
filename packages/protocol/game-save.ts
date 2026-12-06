import { initialSettlements, identity, institutionKeys, laborKeys, MAX_ORDERS, MAX_QUARTER, modelConfig, population, type State } from '../engine/model'
import { createWorld, isLabor, step, validateCommand, type Order, type Policy, type Tick, type World } from '../engine/simulation'
import { canonicalJson, hashText } from './reference-hash'
import { seedText } from './rng'

export const maxSaveBytes = 64 * 1024 * 1024
const format = 'HTM_GAME_SAVE_V1'
const digest = (value: unknown) => hashText(canonicalJson(value))
const IDs = initialSettlements.map(s => s.settlement_id)
const snapshotKeys = ['state', 'config', 'rules', 'ui_telemetry', 'history', 'interventions', 'experiment'] as const

export function getSnapshot(world: World) {
  if (world.history.length !== world.state.quarter_index) throw new Error('缺少完整历史，无法导出存档。')
  const sections = {
    state: { ...world.state, settlements: [...world.state.settlements].sort((a, b) => a.settlement_id - b.settlement_id) },
    config: world.config,
    rules: { policies: world.policies, pending: world.pending },
    ui_telemetry: world.history.at(-1) ?? null,
    history: world.history,
    interventions: world.interventions,
    experiment: world.experiment,
  }
  const sectionHashes = Object.fromEntries(snapshotKeys.map(key => [key, digest(sections[key])])) as Record<typeof snapshotKeys[number], string>
  const manifest = { format, identity, checksums: sectionHashes }
  return structuredClone({ ...sections, format, identity, hashes: { ...sectionHashes, snapshot: digest(manifest) } })
}

function requireValue(ok: unknown, field: string): asserts ok {
  if (!ok) throw new Error(`存档字段无效或缺失（${field}）。`)
}
function object(value: unknown): value is Record<string, unknown> {
  return Boolean(value && typeof value === 'object' && !Array.isArray(value))
}
function keys(value: unknown, required: readonly string[], optional: readonly string[] = []): asserts value is Record<string, unknown> {
  requireValue(object(value) && required.every(key => Object.hasOwn(value, key)) &&
    Object.keys(value).every(key => required.includes(key) || optional.includes(key)), required.join('/'))
}
function isNumber(value: unknown, min: number, max: number): value is number {
  return typeof value === 'number' && Number.isFinite(value) && value >= min && value <= max
}
function isCount(value: unknown, max = 1_000_000_000_000): value is number {
  return isNumber(value, 0, max) && Number.isSafeInteger(value)
}
function isHash(value: unknown): value is string {
  return typeof value === 'string' && /^[0-9a-f]{64}$/.test(value)
}
function validInstitution(value: unknown) {
  keys(value, institutionKeys)
  return institutionKeys.every(k => isNumber(value[k], 0.05, 0.95))
}

const floatBounds = {
  cultivated_ha: [0, 160], soil_fertility: [0.25, 1.25], forest_m3: [0, 18_000], timber_m3: [0, 100_000_000],
  stone_deposit_kg: [0, 600_000], stone_kg: [0, 600_000 + 15_000], tools_units: [0, 50_000_000],
  knowledge_stock: [1, 5], climate_w: [0.15, 1.35],
} as const

export function validateState(input: unknown): asserts input is State {
  keys(input, ['quarter_index', 'grain_scarcity_index', 'settlements'])
  const cfg = modelConfig()
  requireValue(isCount(input.quarter_index, MAX_QUARTER) && isNumber(input.grain_scarcity_index, cfg.scarcity_min, cfg.scarcity_max), '季度或稀缺指数')
  requireValue(Array.isArray(input.settlements) && input.settlements.length === IDs.length, '聚落数量')
  const seen = new Set<number>()
  for (const value of input.settlements) {
    keys(value, ['settlement_id', 'name', 'arable_ha', 'crop_biomass_g', 'granary_cap_g', 'grain_stock_g', 'inst', 'labor_alloc', 'age_quarters', ...Object.keys(floatBounds)])
    const id = value.settlement_id as number
    const initial = initialSettlements.find(s => s.settlement_id === id)
    requireValue(initial && !seen.has(id) && value.name === initial.name && value.arable_ha === initial.arable_ha, '聚落身份或土地')
    seen.add(id)
    for (const [key, [min, max]] of Object.entries(floatBounds)) requireValue(isNumber(value[key], min, max), key)
    requireValue((value.cultivated_ha as number) <= initial.arable_ha && (value.stone_deposit_kg as number) <= initial.stone_deposit_kg &&
      (value.stone_deposit_kg as number) + (value.stone_kg as number) <= initial.stone_deposit_kg + initial.stone_kg + 1e-7, '土地或石料总量')
    requireValue(isCount(value.granary_cap_g, cfg.granary_max_cap_g) && value.granary_cap_g >= initial.granary_cap_g &&
      isCount(value.grain_stock_g) && isCount(value.crop_biomass_g), '整数克库存')
    requireValue(Array.isArray(value.age_quarters) && value.age_quarters.length === 400 &&
      value.age_quarters.every(count => isCount(count, 1_000_000)) && population(value.age_quarters) <= 1_000_000, '400 槽人口')
    requireValue(validInstitution(value.inst) && isLabor(value.labor_alloc), '制度与劳动')
  }
}

function checkedOrder(value: unknown, current: number, receipt = false): asserts value is Order {
  keys(value, receipt ? ['id', 'issuedAt', 'due', 'command', 'status'] : ['id', 'issuedAt', 'due', 'command'], receipt ? ['effect'] : [])
  requireValue(isCount(value.id, MAX_ORDERS) && value.id > 0 && isCount(value.issuedAt, current) && isCount(value.due, MAX_QUARTER - 1) && value.due >= value.issuedAt, '指令时序')
  validateCommand(value.command)
  if (receipt) requireValue((value.status === 'applied' || (value.status === 'limited' && value.command.type === 'granary')) &&
    (value.command.type === 'granary' ? isCount(value.effect, 4_000_000) : value.effect === undefined), '执行回执')
}

function checkHistory(history: unknown[], state: State, orders: Map<number, Order>) {
  const prior = new Map(initialSettlements.map(s => [s.settlement_id, { pop: s.init_pop, grain: s.grain_stock_g, capacity: s.granary_cap_g }]))
  const receipts = new Set<number>()
  const expectedPolicies: Record<number, Policy> = {}
  for (const [quarter, item] of history.entries()) {
    keys(item, ['summary', 'settlements', 'commands', 'migrations', 'trade'], ['forcedClimate'])
    requireValue(item.forcedClimate === undefined || isNumber(item.forcedClimate, 0.15, 1.35), '实验季气候')
    keys(item.summary, ['quarter', 'year_offset', 'season', 'total_pop', 'births', 'deaths', 'pop_err', 'total_grain_kg', 'grain_err_g', 'grain_scarcity_index', 'pop_weighted_kcal_day', 'distinct_archetypes_count'])
    const s = item.summary
    requireValue(s.quarter === quarter && s.season === quarter % 4 && s.year_offset === quarter * 0.25 && s.pop_err === 0 && s.grain_err_g === 0 &&
      isNumber(s.total_grain_kg, 0, 6e9) && isNumber(s.grain_scarcity_index, 0.15, 25) && isNumber(s.pop_weighted_kcal_day, 0, 2200) &&
      isCount(s.total_pop, 6_000_000) && isCount(s.births, 6_000_000) && isCount(s.deaths, 6_000_000) && isCount(s.distinct_archetypes_count, 6), '历史季度汇总')
    requireValue(Array.isArray(item.settlements) && item.settlements.length === IDs.length && Array.isArray(item.commands) &&
      Array.isArray(item.migrations) && item.migrations.length <= 5 && Array.isArray(item.trade) && item.trade.length <= 10, '季度账本结构')
    const countKeys = ['startPop', 'pop', 'births', 'deaths', 'arriving', 'leaving', 'workers', 'grainBefore', 'grain', 'crop', 'harvest', 'forage', 'bought', 'sold', 'consumed', 'spoiled', 'capacityAdded'] as const
    const tick = item as unknown as Tick
    const people = new Map(IDs.map(id => [id, { in: 0, out: 0, bought: 0, sold: 0 }]))
    for (const entry of tick.migrations) {
      keys(entry, ['from', 'to', 'ageSlot'])
      requireValue(people.has(entry.from) && people.has(entry.to) && entry.from !== entry.to && isCount(entry.ageSlot, 159) && entry.ageSlot >= 80, '迁移引用')
      people.get(entry.from)!.out++; people.get(entry.to)!.in++
    }
    for (const entry of tick.trade) {
      keys(entry, ['from', 'to', 'grams'])
      requireValue(people.has(entry.from) && people.has(entry.to) && entry.from !== entry.to && isCount(entry.grams) && entry.grams > 0, '粮食调剂引用')
      people.get(entry.from)!.sold += entry.grams; people.get(entry.to)!.bought += entry.grams
    }
    let pop = 0, grain = 0, births = 0, deaths = 0
    for (const [i, row] of tick.settlements.entries()) {
      keys(row, ['id', ...countKeys, 'kcal', 'climate', 'labor', 'build', 'timberHarvest', 'stoneHarvest', 'toolsMade', 'institution', 'reserve'])
      const prev = prior.get(IDs[i])!
      const transfers = people.get(IDs[i])!
      requireValue(row.id === IDs[i] && countKeys.every(k => isCount(row[k])) &&
        row.startPop === prev.pop && row.grainBefore === prev.grain && row.workers <= row.startPop && row.deaths <= row.startPop &&
        row.pop === row.startPop + row.births - row.deaths + row.arriving - row.leaving &&
        row.grain === row.grainBefore + row.harvest + row.bought - row.sold - row.consumed - row.spoiled &&
        transfers.in === row.arriving && transfers.out === row.leaving && transfers.bought === row.bought && transfers.sold === row.sold, '聚落账本或守恒')
      keys(row.labor, laborKeys)
      requireValue(laborKeys.every(k => isNumber(row.labor[k], 0, row.workers)) &&
        laborKeys.reduce((sum, k) => sum + row.labor[k], 0) <= row.workers + 1e-6 && Array.isArray(row.build) && row.build.length === 3 &&
        row.build.every(n => isNumber(n, 0, row.workers)) && row.build.reduce((a, b) => a + b, 0) <= row.labor.build + 1e-6 &&
        isNumber(row.kcal, 0, 2200) && isNumber(row.climate, 0.15, 1.35) && row.capacityAdded <= 4_000_000 &&
        [row.timberHarvest, row.stoneHarvest, row.toolsMade].every(n => isNumber(n, 0, 1e9)) &&
        validInstitution(row.institution) && typeof row.reserve === 'boolean', '资源、劳动或制度遥测')
      prior.set(row.id, { pop: row.pop, grain: row.grain, capacity: prev.capacity + row.capacityAdded })
      pop += row.pop; grain += row.grain; births += row.births; deaths += row.deaths
    }
    requireValue(pop === s.total_pop && grain / 1000 === s.total_grain_kg && births === s.births && deaths === s.deaths, '地区汇总不一致')
    for (const receipt of tick.commands) {
      checkedOrder(receipt, quarter, true)
      const original = orders.get(receipt.id)
      const { status, effect, ...order } = receipt
      requireValue(original && order.due === quarter && !receipts.has(order.id) && digest(order) === digest(original), '回执与指令不一致')
      receipts.add(order.id)
      const command = order.command
      const policy = expectedPolicies[command.settlement] ??= {}
      if (command.type === 'labor') {
        if (command.shares) policy.labor = command.shares
        else delete policy.labor
      } else if (command.type === 'reserve') policy.reserve = command.enabled
      else if (command.type === 'production') policy.priority = command.priority
      else if (command.type === 'granary') requireValue(effect === tick.settlements.find(row => row.id === command.settlement)?.capacityAdded, '储仓扩建回执')
    }
  }
  const latest = (history.at(-1) as Tick | undefined)?.settlements
  for (const settlement of state.settlements) {
    const prev = prior.get(settlement.settlement_id)!
    const row = latest?.find(r => r.id === settlement.settlement_id)
    requireValue(population(settlement.age_quarters) === prev.pop && settlement.grain_stock_g === prev.grain &&
      settlement.granary_cap_g === prev.capacity && (!row || (settlement.crop_biomass_g === row.crop && settlement.climate_w === row.climate &&
      institutionKeys.every(k => settlement.inst[k] === row.institution[k]))), '存档状态与末季账本不一致')
  }
  return { receipts, expectedPolicies }
}

export function restoreSnapshot(raw: string): World {
  requireValue(typeof raw === 'string' && raw.length <= maxSaveBytes && new TextEncoder().encode(raw).byteLength <= maxSaveBytes, '存档大小')
  let parsed: unknown
  try { parsed = JSON.parse(raw) } catch { throw new Error('无法读取 JSON 存档。') }
  if (object(parsed) && parsed.format !== format) throw new Error('存档格式不受支持。请使用此版本导出的 SAVE V1 游戏存档。')
  keys(parsed, ['format', 'identity', 'hashes', ...snapshotKeys])
  requireValue(parsed.format === format && digest(parsed.identity) === digest(identity), '游戏、模型或协议版本')
  keys(parsed.config, Object.keys(modelConfig()))
  const config = parsed.config
  requireValue(typeof config.world_seed === 'string' && seedText(config.world_seed) === config.world_seed &&
    typeof config.factor_granary_reserve === 'boolean' && typeof config.factor_org_coord_bonus === 'boolean' &&
    digest(config) === digest(modelConfig(config.world_seed, config.factor_granary_reserve, config.factor_org_coord_bonus)), '模型配置')
  validateState(parsed.state)
  const state = parsed.state
  const q = state.quarter_index
  requireValue(Array.isArray(parsed.history) && parsed.history.length === q && Array.isArray(parsed.interventions) && parsed.interventions.length <= MAX_ORDERS, '历史或干预条数')
  keys(parsed.rules, ['policies', 'pending'])
  requireValue(object(parsed.rules.policies) && Array.isArray(parsed.rules.pending) && parsed.rules.pending.length <= parsed.interventions.length, '政策与待执行指令')
  const orders = new Map<number, Order>()
  const uniqueSchedule = new Set<string>()
  let latestIssue = 0
  for (const [i, order] of parsed.interventions.entries()) {
    checkedOrder(order, q)
    const slot = `${order.due}/${order.command.settlement}/${order.command.type}`
    requireValue(order.id === i + 1 && !uniqueSchedule.has(slot) && order.issuedAt >= latestIssue, '重复或乱序指令')
    latestIssue = order.issuedAt
    uniqueSchedule.add(slot)
    orders.set(order.id, order)
  }
  const { receipts, expectedPolicies } = checkHistory(parsed.history, state, orders)
  for (const [id, policy] of Object.entries(parsed.rules.policies)) {
    requireValue(IDs.includes(Number(id)) && String(Number(id)) === id, '政策聚落')
    keys(policy, [], ['labor', 'reserve', 'priority'])
    requireValue((policy.labor === undefined || isLabor(policy.labor)) && (policy.reserve === undefined || typeof policy.reserve === 'boolean') &&
      (policy.priority === undefined || ['adaptive', 'timber', 'stone'].includes(String(policy.priority))), '政策状态')
  }
  for (const order of parsed.rules.pending) checkedOrder(order, q)
  requireValue(digest(expectedPolicies) === digest(parsed.rules.policies) && receipts.size === [...orders.values()].filter(order => order.due < q).length &&
    digest([...orders.values()].filter(order => order.due >= q)) === digest(parsed.rules.pending), '政策重放或待执行引用')
  requireValue(digest(parsed.ui_telemetry) === digest(parsed.history.at(-1) ?? null), '最新遥测与历史不一致')
  keys(parsed.experiment, ['label', 'forkQuarter'], ['fromSnapshot'])
  requireValue(typeof parsed.experiment.label === 'string' && parsed.experiment.label.trim().length > 0 && parsed.experiment.label.length <= 64 &&
    isCount(parsed.experiment.forkQuarter, q) && (parsed.experiment.fromSnapshot === undefined ? parsed.experiment.forkQuarter === 0 : isHash(parsed.experiment.fromSnapshot)), '分叉元数据')
  keys(parsed.hashes, [...snapshotKeys, 'snapshot'])
  const sectionHashes = Object.fromEntries(snapshotKeys.map(key => [key, digest(parsed[key])]))
  for (const key of snapshotKeys) requireValue(sectionHashes[key] === parsed.hashes[key], `${key} 校验值`)
  requireValue(digest({ format, identity, checksums: sectionHashes }) === parsed.hashes.snapshot, '完整存档校验值')
  return { state, config, ...parsed.rules, history: parsed.history, interventions: parsed.interventions, experiment: parsed.experiment } as World
}

export function forkWorld(world: World, label: string): World {
  const name = label.trim()
  requireValue(name.length > 0 && name.length <= 64, '分支名称')
  return { ...structuredClone(world), experiment: { label: name, forkQuarter: world.state.quarter_index, fromSnapshot: getSnapshot(world).hashes.snapshot } }
}

function matchesReplay(actual: unknown, expected: unknown): boolean {
  if (actual === expected) return true
  if (typeof actual === 'number' && typeof expected === 'number') {
    if (Number.isInteger(actual) && Number.isInteger(expected)) return false
    // Float operations may round differently across JavaScript engines.
    return Math.abs(actual - expected) <= 32 * Number.EPSILON * Math.max(1, Math.abs(actual), Math.abs(expected))
  }
  if (Array.isArray(actual) && Array.isArray(expected)) {
    return actual.length === expected.length && actual.every((entry, i) => matchesReplay(entry, expected[i]))
  }
  if (!object(actual) || !object(expected)) return false
  const names = Object.keys(actual)
  return names.length === Object.keys(expected).length && names.every(key => Object.hasOwn(expected, key) && matchesReplay(actual[key], expected[key]))
}

export function replay(source: World, through = source.state.quarter_index): World {
  requireValue(isCount(through, source.state.quarter_index), '回放目标季度')
  const world = createWorld(source.config.world_seed, { reserve: source.config.factor_granary_reserve, coordination: source.config.factor_org_coord_bonus })
  world.experiment = through >= source.experiment.forkQuarter ? { ...source.experiment } : { label: '分叉前的历史', forkQuarter: 0 }
  let index = 0
  for (let q = 0; q <= through; q++) {
    while (source.interventions[index]?.issuedAt === q) {
      // Runtime orders enter via applyCommand; imported orders have already
      // passed the unique schedule and sequence checks in restoreSnapshot.
      const order = structuredClone(source.interventions[index++])
      world.interventions.push(order)
      world.pending.push(order)
    }
    if (q < through && !matchesReplay(step(world, source.history[q].forcedClimate), source.history[q])) {
      throw new Error(`历史回放第 ${q + 1} 季的账本与存档不一致。`)
    }
  }
  const ordered = [...source.state.settlements].sort((a, b) => a.settlement_id - b.settlement_id)
  if (through === source.state.quarter_index && !matchesReplay(world.state, { ...source.state, settlements: ordered })) {
    throw new Error('历史回放无法重现当前核心状态。')
  }
  return world
}
