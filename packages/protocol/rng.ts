import { blake2b } from '@noble/hashes/blake2.js'
import { normalCutoff, normalDensity, normalWidth } from './ziggurat'

// RNG V1 follows NumPy 2.1.3 PCG64/SeedSequence and the scalar float64
// distributions used by the reference engine. See third-party-notices.txt.
const encoder = new TextEncoder()
const rngPerson = encoder.encode('HTM_V01_RNG_251\0')
const tiePerson = encoder.encode('HTM_V01_TIE_251\0')
const maxSeed = (1n << 64n) - 1n
const multiplier = 47026247687942121848144207491837523525n
const uniformScale = 1 / 9007199254740992

export function seedText(value: unknown): string {
  const text = typeof value === 'bigint' || (typeof value === 'number' && Number.isSafeInteger(value))
    ? String(value) : value
  if (typeof text !== 'string' || !/^(0|[1-9][0-9]{0,19})$/.test(text) || BigInt(text) > maxSeed) {
    throw new RangeError('世界种子须为 0 至 18446744073709551615 的十进制整数。')
  }
  return text
}

function digest(personalization: Uint8Array, words: readonly (number | bigint)[]) {
  const buffer = new Uint8Array(words.length * 8)
  const view = new DataView(buffer.buffer)
  words.forEach((word, i) => view.setBigUint64(i * 8, BigInt(word), true))
  return blake2b(buffer, { dkLen: 16, personalization })
}

export function deriveSeed(seed: bigint, stream: number, quarter: number, entity: number) {
  if (seed < 0n || seed > maxSeed) throw new RangeError('Invalid uint64 seed')
  const bytes = digest(rngPerson, [seed, stream, quarter, entity])
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength)
  return (view.getBigUint64(8, true) << 64n) | view.getBigUint64(0, true)
}

export function tieKey(seed: bigint, quarter: number, entity: number) {
  const view = new DataView(digest(tiePerson, [seed, quarter, entity]).buffer)
  return (view.getBigUint64(0) << 64n) | view.getBigUint64(8)
}

function seedSequence(entropy: bigint) {
  let salt = 0x43b0d7e5
  function hashMix(word: number) {
    const x = word ^ salt
    salt = Math.imul(salt, 0x931e8875)
    const value = Math.imul(x, salt)
    return value ^ (value >>> 16)
  }
  const pool = new Uint32Array(4)
  for (let i = 0; i < 4; i++) pool[i] = hashMix(Number((entropy >> BigInt(32 * i)) & 0xffffffffn))
  for (let source = 0; source < 4; source++) {
    for (let target = 0; target < 4; target++) {
      if (source === target) continue
      const value = Math.imul(0xca01f9dd, pool[target]) - Math.imul(0x4973f715, hashMix(pool[source]))
      pool[target] = value ^ (value >>> 16)
    }
  }
  salt = 0x8b51f9dd
  const words = new Uint32Array(8)
  for (let i = 0; i < 8; i++) {
    const x = pool[i % 4] ^ salt
    salt = Math.imul(salt, 0x58f38ded)
    const value = Math.imul(x, salt)
    words[i] = value ^ (value >>> 16)
  }
  const uint64 = (i: number) => (BigInt(words[i + 1]) << 32n) | BigInt(words[i])
  return [(uint64(0) << 64n) | uint64(2), (uint64(4) << 64n) | uint64(6)]
}

const gammaTerms = [8.333333333333333e-2, -2.777777777777778e-3, 7.936507936507937e-4,
  -5.952380952380952e-4, 8.417508417508418e-4, -1.917526917526918e-3,
  6.410256410256410e-3, -2.955065359477124e-2, 1.796443723688307e-1, -1.39243221690590]

function logGamma(x: number) {
  if (x === 1 || x === 2) return 0
  let y = Math.max(x, 7)
  const inv = 1 / y
  const inv2 = inv * inv
  let series = gammaTerms[9]
  for (let i = 8; i >= 0; i--) series = series * inv2 + gammaTerms[i]
  let result = series / y + 0.5 * 1.8378770664093453 + (y - 0.5) * Math.log(y) - y
  for (; y > x; y--) result -= Math.log(y - 1)
  return result
}

function stirlingTail(x: number) {
  const s = x * x
  return (13680 - (462 - (132 - (99 - 140 / s) / s) / s) / s) / x / 166320
}

export class Pcg64 {
  private state: bigint
  private readonly increment: bigint
  private inversion?: { n: number; p: number; mass: number; bound: number }

  constructor(seed: bigint) {
    const [initial, stream] = seedSequence(seed)
    this.increment = BigInt.asUintN(128, (stream << 1n) | 1n)
    this.state = BigInt.asUintN(128, (initial + this.increment) * multiplier + this.increment)
  }

  raw(): bigint {
    this.state = BigInt.asUintN(128, this.state * multiplier + this.increment)
    const high = this.state >> 64n
    const x = (this.state & maxSeed) ^ high
    const rotation = high >> 58n
    return (x >> rotation) | BigInt.asUintN(64, x << (64n - rotation))
  }

  uniform(): number { return Number(this.raw() >> 11n) * uniformScale }

  normal(): number {
    const tail = 3.6541528853610087963519472518
    const inverseTail = 0.27366123732975827203338247596
    while (true) {
      const bits = this.raw()
      const layer = Number(bits & 255n)
      const magnitude = Number((bits >> 9n) & 0xfffffffffffffn)
      const x = magnitude * normalWidth[layer] * ((bits & 256n) ? -1 : 1)
      if (magnitude < normalCutoff[layer]) return x
      if (layer === 0) {
        while (true) {
          const a = -inverseTail * Math.log1p(-this.uniform())
          const b = -Math.log1p(-this.uniform())
          if (b + b > a * a) return ((magnitude >>> 8) & 1) ? -(tail + a) : tail + a
        }
      }
      if ((normalDensity[layer - 1] - normalDensity[layer]) * this.uniform() + normalDensity[layer] < Math.exp(-0.5 * x * x)) return x
    }
  }

  poisson(mean: number): number {
    if (mean === 0) return 0
    if (mean < 10) {
      const threshold = Math.exp(-mean)
      let product = 1
      let count = 0
      while ((product *= this.uniform()) > threshold) count++
      return count
    }
    const logMean = Math.log(mean)
    const b = 0.931 + 2.53 * Math.sqrt(mean)
    const a = -0.059 + 0.02483 * b
    const invAlpha = 1.1239 + 1.1328 / (b - 3.4)
    const quickAccept = 0.9277 - 3.6224 / (b - 2)
    while (true) {
      const u = this.uniform() - 0.5
      const v = this.uniform()
      const distance = 0.5 - Math.abs(u)
      if (distance === 0) continue
      const k = Math.floor((2 * a / distance + b) * u + mean + 0.43)
      if (distance >= 0.07 && v <= quickAccept) return k
      if (k < 0 || (distance < 0.013 && v > distance)) continue
      if (Math.log(v) + Math.log(invAlpha) - Math.log(a / (distance * distance) + b) <= -mean + k * logMean - logGamma(k + 1)) return k
    }
  }

  binomial(n: number, probability: number): number {
    if (n === 0 || probability === 0) return 0
    const flip = probability > 0.5
    const p = flip ? 1 - probability : probability
    const successes = n * p <= 30 ? this.invertBinomial(n, p) : this.btpe(n, p)
    return flip ? n - successes : successes
  }

  private invertBinomial(n: number, p: number): number {
    const q = 1 - p
    if (this.inversion?.n !== n || this.inversion.p !== p) {
      this.inversion = { n, p, mass: Math.exp(n * Math.log(q)), bound: Math.floor(Math.min(n, n * p + 10 * Math.sqrt(n * p * q + 1))) }
    }
    const { mass, bound } = this.inversion
    let count = 0
    let weight = mass
    let u = this.uniform()
    while (u > weight) {
      count++
      if (count > bound) {
        count = 0
        weight = mass
        u = this.uniform()
      } else {
        u -= weight
        weight = (n - count + 1) * p * weight / (count * q)
      }
    }
    return count
  }

  private btpe(n: number, p: number): number {
    // NumPy's four-region transformed rejection algorithm, including its squeeze.
    const q = 1 - p
    const mean = n * p + p
    const mode = Math.floor(mean)
    const variance = n * p * q
    const triangle = Math.floor(2.195 * Math.sqrt(variance) - 4.6 * q) + 0.5
    const center = mode + 0.5
    const left = center - triangle
    const right = center + triangle
    const c = 0.134 + 20.5 / (15.3 + mode)
    const aLeft = (mean - left) / (mean - left * p)
    const aRight = (right - mean) / (right * q)
    const lambdaLeft = aLeft * (1 + aLeft / 2)
    const lambdaRight = aRight * (1 + aRight / 2)
    const parallelogram = triangle * (1 + 2 * c)
    const leftExtent = parallelogram + c / lambdaLeft
    const rightExtent = leftExtent + c / lambdaRight
    while (true) {
      const u = this.uniform() * rightExtent
      let v = this.uniform()
      let y: number
      if (u <= triangle) return Math.floor(center - triangle * v + u)
      if (u <= parallelogram) {
        const x = left + (u - triangle) / c
        v = v * c + 1 - Math.abs(mode - x + 0.5) / triangle
        if (v > 1) continue
        y = Math.floor(x)
      } else if (u <= leftExtent) {
        y = Math.floor(left + Math.log(v) / lambdaLeft)
        if (y < 0 || v === 0) continue
        v = v * (u - parallelogram) * lambdaLeft
      } else {
        y = Math.floor(right - Math.log(v) / lambdaRight)
        if (y > n || v === 0) continue
        v = v * (u - leftExtent) * lambdaRight
      }
      const k = Math.abs(y - mode)
      if (k <= 20 || k >= variance / 2 - 1) {
        const s = p / q
        const a = s * (n + 1)
        let ratio = 1
        for (let i = mode + 1; i <= y; i++) ratio *= a / i - s
        for (let i = y + 1; i <= mode; i++) ratio /= a / i - s
        if (v <= ratio) return y
        continue
      }
      const rho = (k / variance) * ((k * (k / 3 + 0.625) + 0.16666666666666666) / variance + 0.5)
      const t = -k * k / (2 * variance)
      const logV = Math.log(v)
      if (logV < t - rho) return y
      if (logV > t + rho) continue
      const x1 = y + 1
      const f1 = mode + 1
      const z = n + 1 - mode
      const w = n - y + 1
      const limit = center * Math.log(f1 / x1) + (n - mode + 0.5) * Math.log(z / w) +
        (y - mode) * Math.log(w * p / (x1 * q)) + stirlingTail(f1) + stirlingTail(z) + stirlingTail(x1) + stirlingTail(w)
      if (logV <= limit) return y
    }
  }
}
