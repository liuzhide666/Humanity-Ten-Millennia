import { sha256 } from '@noble/hashes/sha2.js'
import { bytesToHex } from '@noble/hashes/utils.js'
import { integerConfigKeys, type Config, type State } from '../engine/model'

const utf8 = new TextEncoder()
export const hashText = (text: string): string => bytesToHex(sha256(utf8.encode(text)))

export function canonicalJson(value: unknown, ascii = false): string {
  if (typeof value === 'bigint') return value.toString(10)
  if (Array.isArray(value)) return `[${value.map(item => canonicalJson(item, ascii)).join(',')}]`
  if (value && typeof value === 'object') {
    const object = value as Record<string, unknown>
    return `{${Object.keys(object).sort().map(key => `${canonicalJson(key, ascii)}:${canonicalJson(object[key], ascii)}`).join(',')}}`
  }
  if (value === undefined || (typeof value === 'number' && !Number.isFinite(value))) throw new TypeError('Invalid canonical JSON value')
  const literal = JSON.stringify(value)
  return ascii ? literal.replace(/[\u007f-\uffff]/g, character => `\\u${character.charCodeAt(0).toString(16).padStart(4, '0')}`) : literal
}

const bits = new DataView(new ArrayBuffer(8))
export function floatHex(value: number): string {
  if (!Number.isFinite(value)) throw new TypeError('A finite float is required')
  bits.setFloat64(0, value, false)
  const data = bits.getBigUint64(0, false)
  const negative = data >> 63n ? '-' : ''
  const mantissa = data & 0xfffffffffffffn
  const exponentBits = Number((data >> 52n) & 0x7ffn)
  if (exponentBits === 0 && mantissa === 0n) return `${negative}0x0.0p+0`
  const exponent = exponentBits === 0 ? -1022 : exponentBits - 1023
  return `${negative}0x${exponentBits === 0 ? 0 : 1}.${mantissa.toString(16).padStart(13, '0')}p${exponent >= 0 ? '+' : ''}${exponent}`
}

const stateIntegers = new Set(['settlement_id', 'crop_biomass_g', 'granary_cap_g', 'grain_stock_g'])
export function encodeReferenceState(state: State) {
  return {
    quarter_index: state.quarter_index,
    grain_scarcity_index: floatHex(state.grain_scarcity_index),
    settlements: [...state.settlements].sort((a, b) => a.settlement_id - b.settlement_id).map(settlement =>
      Object.fromEntries(Object.entries(settlement).map(([key, value]) => {
        if (typeof value === 'number' && !stateIntegers.has(key)) return [key, floatHex(value)]
        if (key === 'inst' || key === 'labor_alloc') return [key, Object.fromEntries(Object.entries(value as Record<string, number>).map(([k, v]) => [k, floatHex(v)]))]
        return [key, value]
      }))),
  }
}

export function referenceHashes(state: State, config: Config) {
  const encoded = Object.fromEntries(Object.entries(config).map(([key, value]) => {
    if (key === 'world_seed') return [key, BigInt(value)]
    return [key, typeof value === 'number' && !integerConfigKeys.has(key) ? floatHex(value) : value]
  }))
  const H_X = hashText(canonicalJson(encodeReferenceState(state), true))
  const H_M = hashText(canonicalJson(encoded, true))
  return { H_X, H_M, H_snapshot: hashText(`${H_X}|${H_M}|${state.quarter_index}`) }
}
