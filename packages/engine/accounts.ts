import { tieKey } from '../protocol/rng'

export function roundEven(value: number): number {
  const integer = Math.floor(value)
  const fraction = value - integer
  return fraction > 0.5 || (fraction === 0.5 && integer % 2 !== 0) ? integer + 1 : integer
}

export function spoilage(stock: number, capacity: number, insideRate: number, outsideRate: number): [number, number] {
  if (stock <= 0) return [0, 0]
  const spoiled = Math.min(stock, roundEven(Math.min(stock, capacity) * insideRate) + roundEven(Math.max(0, stock - capacity) * outsideRate))
  return [stock - spoiled, spoiled]
}

type Order = readonly [entity: number, grams: number]

function aggregate(orders: readonly Order[]) {
  const quantities = new Map<number, number>()
  for (const [id, grams] of orders) {
    if (!Number.isSafeInteger(grams)) throw new RangeError('Non-integer grain order')
    if (grams > 0) quantities.set(id, (quantities.get(id) ?? 0) + grams)
  }
  return quantities
}

function apportion(orders: Map<number, number>, total: number, target: number, seed: bigint, quarter: number) {
  if (target === total) return orders
  if (target === 0) return new Map(Array.from(orders.keys(), id => [id, 0]))
  const denominator = BigInt(total)
  const allocation = new Map<number, number>()
  const surplus: { id: number; remainder: bigint; key?: bigint }[] = []
  let assigned = 0
  for (const [id, request] of orders) {
    const weighted = BigInt(request) * BigInt(target)
    const floor = Number(weighted / denominator)
    allocation.set(id, floor)
    surplus.push({ id, remainder: weighted % denominator })
    assigned += floor
  }
  surplus.sort((a, b) => {
    if (a.remainder !== b.remainder) return a.remainder > b.remainder ? -1 : 1
    const first = a.key ??= tieKey(seed, quarter, a.id)
    const second = b.key ??= tieKey(seed, quarter, b.id)
    return first < second ? -1 : first > second ? 1 : 0
  })
  for (let i = 0; i < target - assigned; i++) {
    const { id } = surplus[i]
    allocation.set(id, allocation.get(id)! + 1)
  }
  return allocation
}

export function clearGrain(buy: readonly Order[], sell: readonly Order[], seed: bigint, quarter: number) {
  const buys = aggregate(buy)
  const sells = aggregate(sell)
  const demand = [...buys.values()].reduce((total, grams) => total + grams, 0)
  const supply = [...sells.values()].reduce((total, grams) => total + grams, 0)
  if (!Number.isSafeInteger(demand) || !Number.isSafeInteger(supply)) throw new RangeError('Grain orders exceed integer budget')
  const traded = Math.min(demand, supply)
  return { bought: apportion(buys, demand, traded, seed, quarter), sold: apportion(sells, supply, traded, seed, quarter), demand, supply }
}
