/** Observation statistics — PRD §7.6. All values are integers (WAD-scaled unless noted). */
import { BPS, EPSILON, isqrt, max, sqrtWad, WAD } from './wad';

export interface Stats {
  n: number;
  nPos: number;
  sumA: bigint;
  sumA2: bigint;
  R: bigint;
  peakR: bigint;
  maxDDBps: number;
}

export interface Observation {
  alpha: bigint;
  rS: bigint;
  rB: bigint;
  /** Evidence score t (WAD). */
  t: bigint;
  /** Drawdown of the relative index, bps. */
  ddBps: number;
  /** Consistency: share of positive-alpha observations, bps. */
  consBps: number;
  mean: bigint;
  std: bigint;
}

export function initStats(): Stats {
  return { n: 0, nPos: 0, sumA: 0n, sumA2: 0n, R: WAD, peakR: WAD, maxDDBps: 0 };
}

/** Evidence score for n observations: mean·√n/std; 0 when n < 3. */
export function evidenceFromSums(
  n: number,
  sumA: bigint,
  sumA2: bigint,
): { t: bigint; mean: bigint; std: bigint } {
  const nn = BigInt(n);
  if (n === 0) return { t: 0n, mean: 0n, std: 0n };
  const mean = sumA / nn;
  const variance = sumA2 / nn - (mean * mean) / WAD;
  const std = sqrtWad(max(variance, EPSILON));
  if (n < 3) return { t: 0n, mean, std };
  const sqrtN = isqrt(nn * WAD * WAD); // sqrt(n), WAD-scaled
  return { t: (mean * sqrtN) / std, mean, std };
}

/** Evidence score over a plain alpha series (used for windowed tWindow in the freeze rule). */
export function evidenceScore(alphas: readonly bigint[]): bigint {
  let sumA = 0n;
  let sumA2 = 0n;
  for (const a of alphas) {
    sumA += a;
    sumA2 += (a * a) / WAD;
  }
  return evidenceFromSums(alphas.length, sumA, sumA2).t;
}

export interface ObserveInput {
  stats: Stats;
  /** S_{t−1}, S_t: NAV per share; B_{t−1}, B_t: benchmark NAV (all > 0). */
  sPrev: bigint;
  sNow: bigint;
  bPrev: bigint;
  bNow: bigint;
}

export function observe(i: ObserveInput): { stats: Stats; obs: Observation } {
  if (i.sPrev <= 0n || i.bPrev <= 0n || i.bNow <= 0n) throw new Error('observe: non-positive base');
  const rS = (i.sNow * WAD) / i.sPrev - WAD;
  const rB = (i.bNow * WAD) / i.bPrev - WAD;
  const alpha = rS - rB;
  const s = i.stats;
  const n = s.n + 1;
  const sumA = s.sumA + alpha;
  const sumA2 = s.sumA2 + (alpha * alpha) / WAD;
  const nPos = s.nPos + (alpha > 0n ? 1 : 0);
  const R = (s.R * (WAD + rS)) / (WAD + rB);
  const peakR = max(s.peakR, R);
  const ddBps = Number(((peakR - R) * BPS) / peakR);
  const maxDDBps = Math.max(s.maxDDBps, ddBps);
  const { t, mean, std } = evidenceFromSums(n, sumA, sumA2);
  const consBps = Math.floor((nPos * 10_000) / n);
  return {
    stats: { n, nPos, sumA, sumA2, R, peakR, maxDDBps },
    obs: { alpha, rS, rB, t, ddBps, consBps, mean, std },
  };
}
