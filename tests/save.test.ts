import { expect, test } from 'vitest'
import { createWorld, step, applyCommand } from '../packages/engine/simulation'
import { canonicalJson, hashText } from '../packages/protocol/reference-hash'
import { forkWorld, getSnapshot, replay, restoreSnapshot } from '../packages/protocol/game-save'

test('restores full unsigned seed, policy history, future interventions and deterministic continuation', () => {
  const world = createWorld('18446744073709551615')
  applyCommand(world, { type: 'reserve', settlement: 101, enabled: false })
  applyCommand(world, { type: 'climate', settlement: 102, water: 0.21 }, 10)
  for (let q = 0; q < 8; q++) step(world)
  const saved = getSnapshot(world)
  const loaded = restoreSnapshot(JSON.stringify(saved))
  expect(loaded).toEqual(world)
  expect(replay(loaded)).toEqual(world)
  for (let q = 0; q < 15; q++) expect(step(loaded)).toEqual(step(world))
  expect(getSnapshot(loaded).hashes).toEqual(getSnapshot(world).hashes)
})

test('fork applies its own policies and replay reconstructs an intermediate checkpoint', () => {
  const main = createWorld()
  for (let q = 0; q < 4; q++) step(main)
  const before = getSnapshot(main).hashes.snapshot
  const fork = forkWorld(main, '关闭储备')
  expect(fork.experiment.fromSnapshot).toBe(before)
  applyCommand(fork, { type: 'reserve', settlement: 103, enabled: false })
  for (let q = 0; q < 8; q++) step(fork)
  expect(getSnapshot(main).hashes.snapshot).toBe(before)
  expect(fork.state.settlements[2].inst.R).not.toBe(main.state.settlements[2].inst.R)
  expect(replay(fork, 4).state).toEqual(main.state)
  expect(replay(fork)).toEqual(fork)
})

test('rejects missing sections, a forged hash, invalid uint64, and rehashed impossible inventories', () => {
  const world = createWorld()
  step(world)
  const packet = getSnapshot(world)
  const without = structuredClone(packet) as Partial<typeof packet>
  delete without.config
  expect(() => restoreSnapshot(JSON.stringify(without))).toThrow()
  const brokenHash = structuredClone(packet)
  brokenHash.history[0].settlements[0].climate = 1.2
  expect(() => restoreSnapshot(JSON.stringify(brokenHash))).toThrow()
  const negative = structuredClone(packet)
  negative.state.settlements[0].grain_stock_g = -1
  negative.hashes.state = hashText(canonicalJson(negative.state))
  expect(() => restoreSnapshot(JSON.stringify(negative))).toThrow()
  const unsafe = structuredClone(packet)
  unsafe.config.world_seed = '18446744073709551616'
  expect(() => restoreSnapshot(JSON.stringify(unsafe))).toThrow()
})

test('irregular batches and reverse storage order give identical logical snapshots', () => {
  const a = createWorld(); const b = createWorld()
  b.state.settlements.reverse()
  for (let q = 0; q < 42; q++) step(a)
  for (const count of [1, 8, 11, 17, 5]) for (let i = 0; i < count; i++) step(b)
  expect(getSnapshot(a).hashes).toEqual(getSnapshot(b).hashes)
})

test('replay detects materially altered telemetry even when section hashes match', () => {
  const world = createWorld()
  step(world)
  world.history[0].settlements[0].kcal = 800
  const plausible = restoreSnapshot(JSON.stringify(getSnapshot(world)))
  expect(() => replay(plausible)).toThrow(/回放/)
})
