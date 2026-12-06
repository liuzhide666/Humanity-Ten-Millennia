import type { World, Command, Order, Policy, QuarterSummary, Tick } from '../../packages/engine/simulation'
import type { Settlement } from '../../packages/engine/model'

export interface WorldView {
  quarter: number; seed: string; region: Settlement[]; policy: Record<number, Policy>; reserve: boolean;
  pending: World['pending']; experiment: World['experiment']; last: Tick | null; recent: Tick[];
  trend: QuarterSummary[]; plotQuarter: number;
}
export interface LabPoint { q: number; pop: number; grain: number; kcal: number; deaths: number; migration: number; C: number; P: number; A: number; R: number; U: number }
export interface LabResult {
  id: string; source: string; seed: string; from: number; years: number; settlement: number;
  model: World['config']; durationMs: number; interventions: Order[]; commonInterventions: Order[]; a: LabPoint[]; b: LabPoint[];
}
export type WorkerRequest =
  | { kind: 'new'; seed: string } | { kind: 'load'; raw: string } | { kind: 'step'; count: number }
  | { kind: 'command'; command: Command; due?: number } | { kind: 'current' } | { kind: 'snapshot' }
  | { kind: 'fork'; label: string } | { kind: 'replay'; quarter: number }
  | { kind: 'lab'; years: number; settlement: number }
export type WorkerResponse = WorldView | { raw: string; quarter: number; seed: string; name: string } | LabResult
export interface WorkerReply { id: number; value?: WorkerResponse; error?: string }
