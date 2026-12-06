import registry from '../model-spec/v01_canonical_registry_v251.json' with { type: 'json' }
import { seedText } from '../protocol/rng'

export const laborKeys = ['agr', 'forage', 'craft', 'build', 'public', 'knowledge'] as const
export const institutionKeys = ['C', 'P', 'A', 'R', 'U'] as const
export type Labor = Record<typeof laborKeys[number], number>
export type Institution = Record<typeof institutionKeys[number], number>
export const defaultSeed = '2026120601'
export const identity = {
  model: registry.model_identity, modelVersion: registry.registry_version, decision: registry.submission_id,
  game: registry.game_target_version, save: registry.save_schema_version, rng: registry.rng_protocol_version,
  data: 'dec-0009-qa1-world.1', engine: '0.1.0-alpha.1', api: 1,
} as const
export const dt = registry.time_step.dt_years
export const quarterDays = registry.time_step.days_per_quarter
export const seasonNames = ['春播', '夏耘', '秋收', '冬歇'] as const
export const MAX_QUARTER = 4_000
export const MAX_ORDERS = 60_000

const { parameters, io_production_recipes: recipes, default_labor_allocation: base } = registry
export const defaultLabor: Readonly<Labor> = Object.freeze({
  agr: base.agr, forage: base.forage, craft: base.craft, build: base.build,
  public: base.public, knowledge: base.knowledge,
})

type ParameterKey = { [K in keyof typeof parameters]: (typeof parameters)[K]['value'] extends number ? K : never }[keyof typeof parameters]
const values = Object.fromEntries(Object.entries(parameters).flatMap(([name, param]) =>
  typeof param.value === 'number' ? [[name, param.value]] : [],
)) as Record<ParameterKey, number>
const parameterValues = Object.freeze({
  ...values,
  dt_years: dt,
  repro_slot_lo: parameters.repro_age_slots.value[0], repro_slot_hi: parameters.repro_age_slots.value[1],
  work_slot_lo: parameters.working_age_slots.value[0], work_slot_hi: parameters.working_age_slots.value[1],
  scarcity_min: parameters.scarcity_bounds.value[0], scarcity_max: parameters.scarcity_bounds.value[1],
  tool_timber_m3: recipes.tool_craft.timber_m3_per_unit, tool_stone_kg: recipes.tool_craft.stone_kg_per_unit,
  tool_max_per_worker_q: recipes.tool_craft.max_units_per_craft_worker_q,
  granary_timber_m3_per_ton: recipes.granary_expand_per_ton.timber_m3_per_ton,
  granary_stone_kg_per_ton: recipes.granary_expand_per_ton.stone_kg_per_ton,
  granary_labor_per_ton: recipes.granary_expand_per_ton.build_labor_per_ton,
  quarry_stone_kg_per_worker_q: recipes.stone_quarry.stone_kg_per_quarry_worker_q,
  logging_timber_m3_per_worker_q: recipes.timber_logging.timber_m3_per_logging_worker_q,
  fuel_m3_per_cap_yr: recipes.timber_logging.fuel_m3_per_cap_yr,
})
export const integerConfigKeys = new Set(['granary_max_cap_g', 'repro_slot_lo', 'repro_slot_hi', 'work_slot_lo', 'work_slot_hi'])

export function modelConfig(seed = defaultSeed, reserve = true, coordination = true) {
  return {
    ...parameterValues, world_seed: seedText(seed), model_identity: identity.model,
    registry_version: identity.modelVersion, factor_granary_reserve: reserve,
    factor_org_coord_bonus: coordination, strict_assertions: true,
  }
}
export type Config = ReturnType<typeof modelConfig>

export interface Settlement {
  settlement_id: number
  name: string
  arable_ha: number
  cultivated_ha: number
  soil_fertility: number
  forest_m3: number
  timber_m3: number
  stone_deposit_kg: number
  stone_kg: number
  tools_units: number
  knowledge_stock: number
  crop_biomass_g: number
  granary_cap_g: number
  grain_stock_g: number
  climate_w: number
  inst: Institution
  labor_alloc: Labor
  age_quarters: number[]
}
export interface State { quarter_index: number; grain_scarcity_index: number; settlements: Settlement[] }
export const initialSettlements = registry.initial_settlements
export const clamp = (n: number, min: number, max: number) => Math.max(min, Math.min(max, n))
export function population(ages: number[], start = 0, end = ages.length): number {
  let total = 0
  for (let i = start; i < end; i++) total += ages[i]
  return total
}

export function initialPyramid(total: number): number[] {
  const weights = Array.from({ length: 400 }, (_, i) => Math.exp(-0.040 * (i * 0.25)) * (i < 4 ? 1.10 : 1))
  const sum = weights.reduce((a, b) => a + b, 0)
  const raw = weights.map(weight => weight / sum * total)
  const ages = raw.map(Math.floor)
  const order = raw.map((n, i) => ({ fraction: n - ages[i], i })).sort((a, b) => b.fraction - a.fraction)
  const leftover = total - population(ages)
  for (let i = 0; i < leftover; i++) ages[order[i].i]++
  return ages
}

export function archetype({ C, P, A, R, U }: Institution) {
  if (C >= 0.55 && A >= 0.50) return 'BUREAUCRATIC_PROTO_STATE'
  if (C >= 0.45 && R >= 0.50 && P < 0.45) return 'REDISTRIBUTIVE_CHIEFDOM'
  if (P >= 0.60 && U >= 0.60 && A >= 0.30) return 'COUNCIL_CONFEDERATION'
  if (U >= 0.65 && C < 0.30) return 'EGALITARIAN_COMMONS'
  return 'HYBRID_POLITY'
}
