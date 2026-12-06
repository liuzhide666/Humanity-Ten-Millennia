import { describe, expect, test } from 'vitest'
import vectors from '../research/experiments/cross_engine_test_vectors_v251.json'
import draws from './rng-v1-vectors.json'
import { deriveSeed, Pcg64, seedText } from '../packages/protocol/rng'
import { clearGrain, spoilage } from '../packages/engine/accounts'
import { createWorld, step, applyCommand, population, type Labor } from '../packages/engine/simulation'
import { referenceHashes } from '../packages/protocol/reference-hash'

describe('DEC-0009 RNG V1 (NumPy 2.1.3)', () => {
  test('BLAKE2b framing and full width seeds', () => {
    for (const f of vectors.rng_vectors_blake2b_16B) {
      expect(deriveSeed(BigInt(f.world_seed), f.stream_id, f.quarter_index, f.entity_stable_id)).toBe(BigInt(f.seed_128_hex))
    }
    expect(seedText('18446744073709551615')).toBe('18446744073709551615')
    for (const value of ['18446744073709551616', '-1', '01', '1e2', 9007199254740992]) {
      expect(() => seedText(value)).toThrow()
    }
  })
  test('matches raw initialization and mixed distribution samples including BTPE/PTRS', () => {
    for (const f of draws) {
      const seed = deriveSeed(BigInt(f.world_seed), f.stream_id, f.quarter, f.entity)
      expect(seed.toString(16)).toBe(f.derived)
      const rng = new Pcg64(seed)
      expect(f.raw.map(() => rng.raw().toString(16))).toEqual(f.raw)
      const actual = f.samples.map(s => s.kind === 'normal' ? rng.normal() : s.kind === 'poisson' ? rng.poisson(s.x) : rng.binomial(s.x, s.p!))
      f.samples.forEach((s, i) => s.kind === 'normal' ? expect(actual[i]).toBeCloseTo(s.value, 14) : expect(actual[i]).toBe(s.value))
    }
  })
})

describe('approved quarterly model', () => {
  test('matches independent two-bin spoilage and duplicate orders', () => {
    const split = spoilage(40_000_000, 35_000_000, 1 - 0.88 ** 0.25, 1 - 0.75 ** 0.25)
    expect(split).toEqual([vectors.granary_40k_35k_exact_g.retained_g, vectors.granary_40k_35k_exact_g.spoiled_g])
    const sale = clearGrain([[101, 500], [101, 500], [102, 1000], [103, 1000]], [[201, 1000]], 999n, 5)
    expect(Object.fromEntries(sale.bought)).toEqual(vectors.hamilton_clearing_3b_1s_g.bought_by_id)
    expect(Object.fromEntries(sale.sold)).toEqual(vectors.hamilton_clearing_3b_1s_g.sold_by_id)
  })
  test('creates the hashed reference initial world and follows twelve fixed-climate vectors', () => {
    const world = createWorld()
    const expected = vectors.deterministic_12q_fixed_climate_1_0
    expect(referenceHashes(world.state, world.config)).toEqual(expected.initial_hashes)
    expect(world.state.settlements.map(s => population(s.age_quarters))).toEqual([200, 200, 200, 200, 200, 200])
    expect(expected.quarters.map(() => step(world, 1).summary)).toEqual(expected.quarters)
    expect(referenceHashes(world.state, world.config).H_M).toBe(expected.q12_hashes.H_M)
  })
  test('builds only from allocated labor and real resources', () => {
    const world = createWorld()
    const colony = world.state.settlements[0]
    const capacity = colony.granary_cap_g
    applyCommand(world, { type: 'labor', settlement: 101, shares: { agr: 0.30, forage: 0.15, craft: 0.05, build: 0.40, public: 0.05, knowledge: 0.05 } })
    applyCommand(world, { type: 'granary', settlement: 101, tonnes: 4 })
    expect(colony.granary_cap_g).toBe(capacity)
    const tick = step(world, 1)
    const ledger = tick.settlements[0]
    expect(colony.granary_cap_g).toBeGreaterThan(capacity)
    expect(ledger.labor.public).toBeGreaterThan(ledger.workers * 0.05)
    expect(ledger.build.reduce((a, b) => a + b, 0)).toBeLessThanOrEqual(ledger.labor.build + 1e-8)
    expect(ledger.capacityAdded).toBe(colony.granary_cap_g - capacity)
    expect(tick.commands.find(c => c.command.type === 'granary')?.status).toMatch(/applied|limited/)
    const empty = createWorld()
    empty.state.settlements[0].timber_m3 = 0
    empty.state.settlements[0].stone_kg = 0
    applyCommand(empty, { type: 'granary', settlement: 101, tonnes: 2 })
    expect(step(empty, 1).commands[0].status).toBe('limited')
    expect(empty.state.settlements[0].granary_cap_g).toBe(capacity)
  })
  test('autumn work cannot recover a field with no spring planting', () => {
    const world = createWorld()
    const labor: Labor = { agr: 0, forage: 0.6, craft: 0.05, build: 0.2, public: 0.1, knowledge: 0.05 }
    applyCommand(world, { type: 'labor', settlement: 101, shares: labor })
    expect(step(world, 1).settlements[0].crop).toBe(0)
    step(world, 1)
    applyCommand(world, { type: 'labor', settlement: 101, shares: { ...labor, agr: 0.6, forage: 0 } })
    expect(step(world, 1).settlements[0].harvest).toBe(0)
  })
  test('keeps the last age slot open and zero populations viable as state', () => {
    const world = createWorld()
    const [s1, s2] = world.state.settlements
    s1.age_quarters.fill(0); s2.age_quarters.fill(0)
    s2.age_quarters[398] = 40; s2.age_quarters[399] = 90
    const tick = step(world, 1)
    expect(population(s1.age_quarters)).toBe(0)
    expect(s2.age_quarters.slice(0, 399).every(n => n === 0)).toBe(true)
    expect(s2.age_quarters[399]).toBe(130 - tick.settlements[1].deaths)
    expect(tick.summary.pop_err).toBe(0)
  })
  test('rejects unsupported intervention and resource account values', () => {
    const world = createWorld()
    expect(() => applyCommand(world, { type: 'granary', settlement: 900, tonnes: 2 })).toThrow()
    expect(() => applyCommand(world, { type: 'production', settlement: 101, priority: 'quarrying' } as never)).toThrow()
    expect(() => applyCommand(world, { type: 'labor', settlement: 101, shares: { agr: 0.9 } } as never)).toThrow()
    expect(world.pending).toHaveLength(0)
  })
})
