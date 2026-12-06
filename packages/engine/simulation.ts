import { deriveSeed, Pcg64, seedText } from '../protocol/rng'
import { clearGrain, roundEven, spoilage } from './accounts'
import { archetype, clamp, defaultLabor, defaultSeed, initialPyramid, initialSettlements, laborKeys,
  MAX_ORDERS, MAX_QUARTER, modelConfig, population, quarterDays, type Config, type Institution, type Labor, type Settlement, type State } from './model'

export { population, type Labor } from './model'
export type Priority = 'adaptive' | 'timber' | 'stone'
export type Command =
  | { type: 'labor'; settlement: number; shares: Labor | null }
  | { type: 'reserve'; settlement: number; enabled: boolean }
  | { type: 'granary'; settlement: number; tonnes: number }
  | { type: 'production'; settlement: number; priority: Priority }
  | { type: 'climate'; settlement: number; water: number }
export interface Order { id: number; issuedAt: number; due: number; command: Command }
export interface Receipt extends Order { status: 'applied' | 'limited'; effect?: number }
export interface Policy { labor?: Labor; reserve?: boolean; priority?: Priority }
export interface Migration { from: number; to: number; ageSlot: number }
export interface GrainTransfer { from: number; to: number; grams: number }
export interface QuarterSummary {
  quarter: number; year_offset: number; season: number; total_pop: number; births: number; deaths: number;
  pop_err: number; total_grain_kg: number; grain_err_g: number; grain_scarcity_index: number;
  pop_weighted_kcal_day: number; distinct_archetypes_count: number;
}
export interface SettlementLedger {
  id: number; startPop: number; pop: number; births: number; deaths: number; arriving: number; leaving: number;
  grainBefore: number; grain: number; crop: number; harvest: number; forage: number; bought: number; sold: number; consumed: number; spoiled: number;
  kcal: number; climate: number; workers: number; labor: Labor; build: [number, number, number]; capacityAdded: number;
  timberHarvest: number; stoneHarvest: number; toolsMade: number; institution: Institution; reserve: boolean;
}
export interface Tick {
  summary: QuarterSummary; settlements: SettlementLedger[]; commands: Receipt[]; migrations: Migration[];
  trade: GrainTransfer[]; forcedClimate?: number;
}
export interface World {
  state: State; config: Config; policies: Record<number, Policy>; pending: Order[]; interventions: Order[];
  history: Tick[]; experiment: { label: string; forkQuarter: number; fromSnapshot?: string };
}
export function createWorld(seed: unknown = defaultSeed, options: { reserve?: boolean; coordination?: boolean } = {}): World {
  return {
    state: { quarter_index: 0, grain_scarcity_index: 1, settlements: initialSettlements.map(({ init_pop, init_inst, ...s }) => ({
      ...s, crop_biomass_g: 0, climate_w: 1, knowledge_stock: 1, age_quarters: initialPyramid(init_pop),
      inst: { ...init_inst }, labor_alloc: { ...defaultLabor },
    })) },
    config: modelConfig(seedText(seed), options.reserve, options.coordination),
    policies: {}, pending: [], interventions: [], history: [], experiment: { label: '主世界', forkQuarter: 0 },
  }
}

function assert(condition: unknown, message: string): asserts condition {
  if (!condition) throw new Error(message)
}

export function isLabor(value: unknown): value is Labor {
  if (!value || typeof value !== 'object' || Object.keys(value).length !== laborKeys.length) return false
  const shares = value as Labor
  return laborKeys.every(key => Number.isFinite(shares[key]) && shares[key] >= 0 && shares[key] <= 1) &&
    Math.abs(laborKeys.reduce((total, key) => total + shares[key], 0) - 1) <= 1e-9
}

export function validateCommand(value: unknown): asserts value is Command {
  assert(value && typeof value === 'object', '政策格式无效。')
  const command = value as Command
  assert(initialSettlements.some(s => s.settlement_id === command.settlement), '找不到目标聚落。')
  assert(Object.keys(command).length === 3, '政策包含无法识别的字段。')
  switch (command.type) {
    case 'labor': assert(command.shares === null || isLabor(command.shares), '六部门劳动比例须合计 100%。'); break
    case 'reserve': assert(typeof command.enabled === 'boolean', '公共储备开关无效。'); break
    case 'granary': assert(Number.isFinite(command.tonnes) && command.tonnes >= 0.5 && command.tonnes <= 4, '单季粮仓申请范围为 0.5 至 4 吨。'); break
    case 'production': assert(['adaptive', 'timber', 'stone'].includes(command.priority), '生产优先项无效。'); break
    case 'climate': assert(Number.isFinite(command.water) && command.water >= 0.15 && command.water <= 1.35, '水分系数范围为 0.15 至 1.35。'); break
    default: throw new Error('未知政策。')
  }
}

export function applyCommand(world: World, command: Command, due = world.state.quarter_index): Order {
  validateCommand(command)
  assert(Number.isInteger(due) && due >= world.state.quarter_index && due < MAX_QUARTER, '指令执行季度无效。')
  assert(world.interventions.length < MAX_ORDERS, '干预总量已达存档上限。')
  assert(!world.pending.some(order => order.due === due && order.command.type === command.type && order.command.settlement === command.settlement),
    '该聚落在同一季度已有同类型指令。')
  const order = { id: world.interventions.length + 1, issuedAt: world.state.quarter_index, due, command: structuredClone(command) }
  world.pending.push(order)
  world.interventions.push(order)
  return structuredClone(order)
}

interface Production { workers: number; labor: Labor; water: number; crop: number; harvest: number; forage: number; reserve: boolean }

function grow(s: Settlement, cfg: Config, policy: Policy, season: number, water: number): Production {
  const workers = population(s.age_quarters, cfg.work_slot_lo, cfg.work_slot_hi)
  const allocation = policy.labor ?? s.labor_alloc
  const sum = laborKeys.reduce((total, key) => total + allocation[key], 0)
  const alloc = Object.fromEntries(laborKeys.map(key => [key, sum > 0 ? allocation[key] / sum : 0])) as Labor
  const { A, C, P, U } = s.inst
  const admin = clamp(0.02 + 0.10 * A + 0.08 * C - 0.05 * U, 0.02, 0.22)
  const publicShare = Math.max(alloc.public, admin)
  const otherShare = 1 - publicShare
  const otherTotal = Math.max(1e-9, alloc.agr + alloc.forage + alloc.craft + alloc.build + alloc.knowledge)
  const labor = Object.fromEntries(laborKeys.map(key => [key, key === 'public' ? workers * publicShare : workers * otherShare * (alloc[key] / otherTotal)])) as Labor
  assert(laborKeys.reduce((total, key) => total + labor[key], 0) <= workers + 1e-6, 'Labor budget exceeded')
  const coordination = cfg.factor_org_coord_bonus ? 0.14 * C + 0.12 * P * U : 0
  const toolMultiplier = labor.agr > 0 ? 0.65 + 0.50 * Math.min(1.5, s.tools_units / Math.max(labor.agr, 1)) : 0
  const knowledgeMultiplier = 1 + 0.18 * Math.log1p(Math.max(0, s.knowledge_stock - 1))
  let crop = s.crop_biomass_g
  let harvest = 0
  if (season === 0) {
    const land = s.cultivated_ha * cfg.grain_yield_base_kg_ha_yr * s.soil_fertility * 1000
    const work = labor.agr * cfg.grain_labor_cap_kg_worker_yr * 1000
    crop = roundEven(Math.min(land, work) * toolMultiplier * knowledgeMultiplier * (1 + coordination) * 0.55 * Math.sqrt(water))
  } else if (season === 1) {
    const tending = Math.min(1.15, (labor.agr / Math.max(s.cultivated_ha * 0.45, 1)) ** 0.35)
    crop = labor.agr > 0 ? crop + roundEven(crop * 0.85 * tending * (water ** 0.75)) : roundEven(crop * 0.60)
  } else {
    if (season === 2) harvest = Math.min(crop, roundEven(labor.agr * cfg.grain_labor_cap_kg_worker_yr * 1.40 * toolMultiplier * 1000))
    crop = 0
  }
  const forest = Math.min(1.2, s.forest_m3 / Math.max(cfg.forest_max_m3 * 0.65, 1))
  const forage = roundEven((cfg.forage_max_kg_yr * cfg.dt_years) * Math.sqrt(forest) * ((labor.forage / 22) ** 0.6) * Math.sqrt(water) * 1000)
  return { workers, labor, water, crop, harvest, forage, reserve: policy.reserve ?? cfg.factor_granary_reserve }
}

const seniorAgeScale = Array.from({ length: 199 }, (_, slot) => Math.exp(0.048 * (slot * 0.25)))
function age(s: Settlement, cfg: Config, previous: number, ratio: number, rng: Pcg64) {
  if (previous === 0) return { births: 0, deaths: 0 }
  const famine = 1 + cfg.famine_alpha * (clamp(1 - ratio, 0, 1) ** cfg.famine_gamma)
  const crowd = 1 + cfg.crowding_k_mu * Math.max(0, previous / Math.max(s.arable_ha * 3, 1) - 1)
  const threshold = cfg.starvation_threshold_ratio
  const starve = ratio < threshold ? cfg.starvation_max_mu_yr * (((threshold - Math.max(0, ratio)) / threshold) ** 2) : 0
  const next = Array<number>(400).fill(0)
  let deaths = 0
  let parents = 0
  for (let slot = 0; slot < 400; slot++) {
    const count = s.age_quarters[slot]
    if (count === 0) continue
    const base = slot < 4 ? cfg.infant_mu_yr : slot < 60 ? cfg.child_mu_yr : slot < 200 ? cfg.adult_mu_yr :
      slot === 399 ? cfg.open_399_mu_yr : cfg.senior_mu_yr * seniorAgeScale[slot - 200]
    const chance = clamp(1 - Math.exp(-cfg.dt_years * (base * famine * crowd + starve)), 0, 1)
    const dead = rng.binomial(count, chance)
    const alive = count - dead
    deaths += dead
    if (slot >= cfg.repro_slot_lo && slot < cfg.repro_slot_hi) parents += alive
    next[Math.min(399, slot + 1)] += alive
  }
  const fertility = ratio < 0.35 ? 0 : clamp(ratio ** 1.2, 0.10, 1.08)
  const births = rng.poisson(parents * 0.5 * cfg.fert_nat_yr * cfg.dt_years * fertility)
  next[0] = births
  assert(population(next) === previous + births - deaths, 'Age accounts disagree')
  s.age_quarters = next
  return { births, deaths }
}

function buildAndCraft(s: Settlement, cfg: Config, production: Production, pop: number, requestedTonnes: number | undefined, priority: Priority) {
  const { build, craft, knowledge } = production.labor
  const previousCap = s.granary_cap_g
  let construction = 0
  if (s.granary_cap_g < cfg.granary_max_cap_g && build >= 2 && (requestedTonnes !== undefined || (production.reserve && s.grain_stock_g > s.granary_cap_g * 0.72))) {
    const tonnes = Math.min(requestedTonnes ?? 4, (cfg.granary_max_cap_g - s.granary_cap_g) / 1e6,
      s.timber_m3 / cfg.granary_timber_m3_per_ton, s.stone_kg / cfg.granary_stone_kg_per_ton, build * 0.50 / cfg.granary_labor_per_ton)
    if (tonnes >= 0.5) {
      construction = tonnes * cfg.granary_labor_per_ton
      s.timber_m3 -= tonnes * cfg.granary_timber_m3_per_ton
      s.stone_kg -= tonnes * cfg.granary_stone_kg_per_ton
      s.granary_cap_g = Math.min(cfg.granary_max_cap_g, s.granary_cap_g + roundEven(tonnes * 1e6))
    }
  }
  const available = Math.max(0, build - construction)
  const logShare = priority === 'timber' ? 1 : priority === 'stone' ? 0 : s.timber_m3 < 60 ? 0.55 : 0.45
  const logging = s.forest_m3 <= 0 ? 0 : s.stone_deposit_kg <= 0 ? available : available * logShare
  const quarry = s.stone_deposit_kg <= 0 ? 0 : available - logging
  assert(construction + logging + quarry <= build + 1e-6, 'Construction labor budget exceeded')
  const fuel = pop * cfg.fuel_m3_per_cap_yr * cfg.dt_years
  const cut = Math.min(s.forest_m3, fuel + logging * cfg.logging_timber_m3_per_worker_q)
  const regrowth = cfg.dt_years * cfg.forest_regen_r_yr * (1 + 0.15 * s.inst.U) * s.forest_m3 * (1 - s.forest_m3 / cfg.forest_max_m3)
  s.forest_m3 = clamp(s.forest_m3 + regrowth - cut, 0, cfg.forest_max_m3)
  const timberHarvest = Math.max(0, cut - fuel)
  s.timber_m3 = Math.max(0, s.timber_m3 + timberHarvest)
  const stoneHarvest = Math.min(s.stone_deposit_kg, quarry * cfg.quarry_stone_kg_per_worker_q)
  s.stone_deposit_kg = Math.max(0, s.stone_deposit_kg - stoneHarvest)
  s.stone_kg = Math.max(0, s.stone_kg + stoneHarvest)
  const toolsMade = Math.max(0, Math.min(craft * cfg.tool_max_per_worker_q * (1 + 0.10 * Math.log1p(Math.max(0, s.knowledge_stock - 1))),
    s.timber_m3 / cfg.tool_timber_m3, s.stone_kg / cfg.tool_stone_kg))
  s.timber_m3 = Math.max(0, s.timber_m3 - toolsMade * cfg.tool_timber_m3)
  s.stone_kg = Math.max(0, s.stone_kg - toolsMade * cfg.tool_stone_kg)
  s.tools_units = Math.max(0, s.tools_units * (1 - cfg.tool_depreciation_q) + toolsMade)
  s.knowledge_stock = knowledge > 0 ? Math.min(5, s.knowledge_stock + 0.0007 * Math.sqrt(knowledge) * (0.85 + 0.30 * s.inst.P)) : Math.max(1, s.knowledge_stock * 0.999)
  return { build: [construction, logging, quarry] as SettlementLedger['build'], capacityAdded: s.granary_cap_g - previousCap, timberHarvest, stoneHarvest, toolsMade }
}

function evolveSociety(s: Settlement, cfg: Config, pop: number, stockCoverage: number, kcalRatio: number, reserve: boolean) {
  const use = s.cultivated_ha / Math.max(s.arable_ha, 1)
  const fertilityDelta = cfg.dt_years * (cfg.soil_rec_yr * (1.15 - 0.55 * use) * (1.10 - s.soil_fertility) - cfg.soil_dep_yr * (use ** 1.3) * 0.25)
  s.soil_fertility = clamp(s.soil_fertility + fertilityDelta, 0.25, 1.25)
  if (pop > 0) {
    const target = Math.min(s.arable_ha * 0.92, Math.max(20, pop * 0.44))
    s.cultivated_ha += 0.04 * (target - s.cultivated_ha)
    const { C, P, A, R, U } = s.inst
    const dC = 0.0025 * (C - 0.35) * (Math.min(3, stockCoverage) - 1) - 0.0020 * (U - 0.55)
    const dP = 0.0020 * (U - C) + 0.0010 * (s.knowledge_stock - 1) * (1 - C)
    const dA = 0.0018 * (pop / 300 - 0.5) * (0.5 * C + 0.5 * P) - 0.0010 * Math.max(0, 1 - kcalRatio)
    const dR = reserve ? 0.0020 * (Math.min(3.5, stockCoverage) - 1.5) * (0.6 * C + 0.4 * P) : -0.001
    const dU = 0.0022 * (P - C) - 0.0015 * Math.max(0, C - 0.45)
    s.inst = { C: clamp(C + dC, 0.05, 0.95), P: clamp(P + dP, 0.05, 0.95), A: clamp(A + dA, 0.05, 0.95),
      R: clamp(R + dR, 0.05, 0.95), U: clamp(U + dU, 0.05, 0.95) }
  }
  if (stockCoverage < 2) s.labor_alloc = { agr: 0.50, forage: 0.18, craft: 0.10, build: 0.10, public: 0.07, knowledge: 0.05 }
  else if (stockCoverage > 4) s.labor_alloc = { agr: 0.38, forage: 0.12, craft: 0.16, build: 0.14, public: 0.10, knowledge: 0.10 }
  else s.labor_alloc = { agr: 0.44, forage: 0.15, craft: 0.13, build: 0.13, public: 0.08, knowledge: 0.07 }
}

function migrate(settlements: Settlement[], rows: SettlementLedger[]) {
  const transfers: Migration[] = []
  const target = rows.filter(row => row.grain > 15_000_000 && row.kcal >= 1950).sort((a, b) => b.grain - a.grain || a.id - b.id)[0]
  if (!target) return transfers
  const destination = settlements.find(s => s.settlement_id === target.id)!
  for (const [index, origin] of settlements.entries()) {
    const source = rows[index]
    if (source.id === target.id || source.pop <= 20 || source.kcal >= 1650) continue
    const slot = origin.age_quarters.findIndex((count, i) => i >= 80 && i < 160 && count > 0)
    if (slot === -1) continue
    origin.age_quarters[slot]--
    destination.age_quarters[slot]++
    source.leaving++
    target.arriving++
    source.pop--
    target.pop++
    transfers.push({ from: source.id, to: target.id, ageSlot: slot })
  }
  return transfers
}

function traceClearing(rows: SettlementLedger[]): GrainTransfer[] {
  // The reference clears a common pool. Pairing its debits and credits in ID order provides a reproducible display route.
  const recipients = rows.filter(row => row.bought > 0).map(row => ({ id: row.id, remaining: row.bought }))
  const transfers: GrainTransfer[] = []
  let receiver = 0
  for (const seller of rows) {
    let remaining = seller.sold
    while (remaining > 0) {
      const buyer = recipients[receiver]
      const grams = Math.min(remaining, buyer.remaining)
      transfers.push({ from: seller.id, to: buyer.id, grams })
      buyer.remaining -= grams
      remaining -= grams
      if (buyer.remaining === 0) receiver++
    }
  }
  return transfers
}

export function step(world: World, forcedClimate?: number, recordHistory = true): Tick {
  const { state, config: cfg } = world
  const q = state.quarter_index
  assert(q < MAX_QUARTER, '已达到当前存档支持的季度上限。')
  assert(forcedClimate === undefined || (Number.isFinite(forcedClimate) && forcedClimate >= 0.15 && forcedClimate <= 1.35), 'Invalid experimental climate')
  const season = q % 4
  const seed = BigInt(cfg.world_seed)
  const due = world.pending.filter(order => order.due === q)
  const requests: Record<number, number> = {}
  const weather: Record<number, number> = {}
  for (const { command } of due) {
    const policy = world.policies[command.settlement] ??= {}
    if (command.type === 'labor') {
      if (command.shares) policy.labor = { ...command.shares }
      else delete policy.labor
    } else if (command.type === 'reserve') policy.reserve = command.enabled
    else if (command.type === 'production') policy.priority = command.priority
    else if (command.type === 'granary') requests[command.settlement] = command.tonnes
    else weather[command.settlement] = command.water
  }
  const settlements = [...state.settlements].sort((a, b) => a.settlement_id - b.settlement_id)
  const outputs = settlements.map(s => {
    const id = s.settlement_id
    const water = weather[id] ?? forcedClimate ?? clamp(1 + cfg.clim_ar1_rho * (s.climate_w - 1) + cfg.clim_sigma_q * new Pcg64(deriveSeed(seed, 1, q, id)).normal(), 0.15, 1.35)
    return grow(s, cfg, world.policies[id] ?? {}, season, water)
  })
  const buyers: [number, number][] = []
  const sellers: [number, number][] = []
  const untilHarvest = (6 - season) % 4 || 4
  const pops = settlements.map(s => population(s.age_quarters))
  const initialPopulation = pops.reduce((a, b) => a + b, 0)
  const initialGrain = settlements.reduce((n, s) => n + s.grain_stock_g, 0)
  for (const [i, s] of settlements.entries()) {
    if (pops[i] === 0) continue
    const p = outputs[i]
    const need = Math.ceil(Math.max(0, (pops[i] * cfg.kcal_demand_per_cap_q - p.forage / 1000 * cfg.kcal_per_kg_fresh) / cfg.kcal_per_kg_grain) * 1000)
    const available = s.grain_stock_g + p.harvest
    const reserveQuarters = p.reserve ? 1.2 + 3.5 * s.inst.R : 1
    const target = roundEven(need * Math.max(untilHarvest, reserveQuarters))
    if (available < need * 1.15) buyers.push([s.settlement_id, Math.trunc(need * 1.25) - available])
    else if (available > target) sellers.push([s.settlement_id, Math.trunc((available - target) * 0.45)])
  }
  const clearing = clearGrain(buyers, sellers, seed, q)
  const excess = (clearing.demand - clearing.supply) / Math.max(clearing.demand + clearing.supply, 250_000)
  const adjustment = cfg.scarcity_adjust_k * excess - cfg.scarcity_reversion_lambda * Math.log(Math.max(state.grain_scarcity_index, 0.05))
  state.grain_scarcity_index = clamp(state.grain_scarcity_index * Math.exp(clamp(adjustment, -cfg.scarcity_clip_a, cfg.scarcity_clip_a)), cfg.scarcity_min, cfg.scarcity_max)
  const insideRate = 1 - (1 - cfg.annual_spoilage_in) ** 0.25
  const outsideRate = 1 - (1 - cfg.annual_spoilage_over) ** 0.25
  const rows = settlements.map((s, i): SettlementLedger => {
    const p = outputs[i]
    const id = s.settlement_id
    const startPop = pops[i]
    const grainBefore = s.grain_stock_g
    const bought = clearing.bought.get(id) ?? 0
    const sold = clearing.sold.get(id) ?? 0
    const available = grainBefore + p.harvest + bought - sold
    assert(available >= 0 && Number.isSafeInteger(available), 'Available grain outside integer account')
    const need = startPop * cfg.kcal_demand_per_cap_q
    const fresh = Math.min(need, p.forage / 1000 * cfg.kcal_per_kg_fresh)
    const required = roundEven(Math.max(0, need - fresh) / cfg.kcal_per_kg_grain * 1000)
    const consumed = Math.min(available, required)
    const [retained, spoiled] = spoilage(available - consumed, s.granary_cap_g,
      insideRate * (1 - (p.reserve ? 0.38 * s.inst.A : 0)), outsideRate)
    const totalKcal = fresh + consumed / 1000 * cfg.kcal_per_kg_grain
    const kcal = startPop ? totalKcal / (startPop * quarterDays) : 0
    const kcalRatio = need ? totalKcal / need : 1
    s.grain_stock_g = retained
    s.crop_biomass_g = p.crop
    s.climate_w = p.water
    const { births, deaths } = age(s, cfg, startPop, kcalRatio, new Pcg64(deriveSeed(seed, 2, q, id)))
    const work = buildAndCraft(s, cfg, p, startPop, requests[id], world.policies[id]?.priority ?? 'adaptive')
    evolveSociety(s, cfg, startPop, retained / Math.max(required, 1), kcalRatio, p.reserve)
    return { id, startPop, pop: startPop + births - deaths, births, deaths, arriving: 0, leaving: 0,
      grainBefore, grain: retained, crop: p.crop, harvest: p.harvest, forage: p.forage, bought, sold, consumed, spoiled, kcal,
      climate: p.water, workers: p.workers, labor: p.labor, ...work, institution: { ...s.inst }, reserve: p.reserve }
  })
  const migrations = migrate(settlements, rows)
  const trade = traceClearing(rows)
  const sum = (field: 'pop' | 'births' | 'deaths' | 'grain' | 'harvest' | 'consumed' | 'spoiled') => rows.reduce((n, row) => n + row[field], 0)
  const total_pop = sum('pop')
  const grain = sum('grain')
  const births = sum('births')
  const deaths = sum('deaths')
  const pop_err = total_pop - (initialPopulation + births - deaths)
  const grain_err_g = grain - (initialGrain + sum('harvest') - sum('consumed') - sum('spoiled'))
  assert(pop_err === 0 && grain_err_g === 0 && rows.every((row, i) => population(settlements[i].age_quarters) === row.pop &&
    row.grain === row.grainBefore + row.harvest + row.bought - row.sold - row.consumed - row.spoiled), 'Quarter conservation failed')
  const commands = due.map((order): Receipt => {
    if (order.command.type !== 'granary') return { ...order, status: 'applied' }
    const effect = rows.find(row => row.id === order.command.settlement)!.capacityAdded
    return { ...order, status: effect >= roundEven(order.command.tonnes * 1e6) ? 'applied' : 'limited', effect }
  })
  world.pending = world.pending.filter(order => order.due !== q)
  state.quarter_index++
  const tick: Tick = { summary: { quarter: q, year_offset: q * cfg.dt_years, season, total_pop, births, deaths, pop_err,
    total_grain_kg: grain / 1000, grain_err_g, grain_scarcity_index: Number(state.grain_scarcity_index.toFixed(6)),
    pop_weighted_kcal_day: Number((initialPopulation ? rows.reduce((n, row) => n + row.kcal * row.startPop, 0) / initialPopulation : 0).toFixed(2)),
    distinct_archetypes_count: new Set(settlements.map(s => archetype(s.inst))).size,
  }, settlements: rows, commands, migrations, trade }
  if (forcedClimate !== undefined) tick.forcedClimate = forcedClimate
  if (recordHistory) world.history.push(tick)
  return tick
}
