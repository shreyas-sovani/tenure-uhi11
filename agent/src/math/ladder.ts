/** Ladder rules — PRD §7.7 (evaluated in `settle`). Stats are the *current stage's* stats. */
import { BPS, intLog2, WAD } from './wad';

export type Stage = 'None' | 'Shadow' | 'Seeded' | 'Funded' | 'Frozen' | 'Retired';

export interface LadderParams {
  n1: number;
  n2: number;
  /** Evidence thresholds (WAD). */
  t1: bigint;
  t2: bigint;
  /** Max relative drawdown (bps). */
  d1: number;
  d2: number;
  /** Min consistency (bps). */
  c1: number;
  dKill: number;
  wKill: number;
  tKill: bigint;
  dSlash: number;
  slashBps: number;
  mEarly: number;
  /** Deflation slope in bps (5000 = 0.5). */
  kDeflate: number;
  nMax: number;
  maxFundedStrategies: number;
}

export interface LadderStats {
  n: number;
  t: bigint;
  /** Evidence over the last `wKill` observations (computed with `evidenceScore`). */
  tWindow: bigint;
  maxDDBps: number;
  consBps: number;
}

export interface LadderInput {
  stage: Stage;
  stats: LadderStats;
  params: LadderParams;
  shadowsByManager: number;
  fundedCount: number;
}

export interface LadderResult {
  /** Stage after `settle` (note: Shadow→Seeded is completed by `postBond`, not by settle). */
  next: Stage;
  /** Shadow only: thresholds met, manager may `postBond`. */
  eligibleSeeded: boolean;
  /** Seeded only: promotion to Funded blocked because the funded set is full. */
  fundedBlocked: boolean;
  frozen: boolean;
  slash: boolean;
  retired: boolean;
}

/** t1 + kDeflate · log2(shadowsByManager); log2 = bit-length − 1, WAD-scaled. */
export function deflatedT1(t1: bigint, kDeflate: number, shadowsByManager: number): bigint {
  const lg = BigInt(intLog2(BigInt(shadowsByManager)));
  return t1 + (BigInt(kDeflate) * lg * WAD) / BPS;
}

export function evaluateLadder(i: LadderInput): LadderResult {
  const { stage, stats: s, params: p } = i;
  const out: LadderResult = {
    next: stage,
    eligibleSeeded: false,
    fundedBlocked: false,
    frozen: false,
    slash: false,
    retired: false,
  };

  if (stage === 'Shadow') {
    out.eligibleSeeded =
      s.n >= p.n1 &&
      s.t >= deflatedT1(p.t1, p.kDeflate, i.shadowsByManager) &&
      s.maxDDBps <= p.d1 &&
      s.consBps >= p.c1;
    if (s.n >= p.nMax && !out.eligibleSeeded) {
      out.next = 'Retired';
      out.retired = true;
    }
  } else if (stage === 'Seeded') {
    if (s.maxDDBps >= p.dKill) {
      out.next = 'Frozen';
      out.frozen = true;
    } else if (s.n >= p.n2 && s.t >= p.t2 && s.maxDDBps <= p.d2) {
      if (i.fundedCount < p.maxFundedStrategies) out.next = 'Funded';
      else out.fundedBlocked = true;
    }
  } else if (stage === 'Funded') {
    if (s.maxDDBps >= p.dKill || (s.n >= p.wKill && s.tWindow < p.tKill)) {
      out.next = 'Frozen';
      out.frozen = true;
    }
    if (s.maxDDBps >= p.dSlash || (out.frozen && s.n < p.mEarly)) out.slash = true;
  }
  return out;
}
