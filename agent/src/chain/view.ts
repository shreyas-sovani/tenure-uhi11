/** Chain-struct helpers shared by the web pool views. Integers stay exact until the last step. */
import { evidenceFromSums } from '../math/scoring';
import type { StageName } from '../ux/reasons';

export const STAGE_BY_INDEX: readonly StageName[] = [
  'None',
  'Shadow',
  'Seeded',
  'Funded',
  'Frozen',
  'Retired',
];

export function stageFromIndex(stage: number): StageName {
  return STAGE_BY_INDEX[stage] ?? 'None';
}

export function num(v: bigint | number): number {
  return typeof v === 'bigint' ? Number(v) : v;
}

export function asBig(v: bigint | number): bigint {
  return typeof v === 'bigint' ? v : BigInt(Math.trunc(v));
}

/** WAD (1e18) → JS number. Whole units stay exact; the fraction uses the remainder. */
export function wadToNumber(w: bigint): number {
  const neg = w < 0n;
  const v = neg ? -w : w;
  const scale = 10n ** 18n;
  const n = Number(v / scale) + Number(v % scale) / 1e18;
  return neg ? -n : n;
}

/** Token units → JS number using the token's decimals. */
export function unitsToNumber(amount: bigint, decimals: number): number {
  if (decimals < 0 || decimals > 36) throw new Error(`bad decimals ${decimals}`);
  const neg = amount < 0n;
  const v = neg ? -amount : amount;
  const scale = 10n ** BigInt(decimals);
  const n = Number(v / scale) + Number(v % scale) / 10 ** decimals;
  return neg ? -n : n;
}

export function benchmarkLabel(kind: number): 'Full range' | 'Band' {
  return kind === 1 ? 'Band' : 'Full range';
}

/** Evidence score t from on-chain sums. 0 until three observations exist. */
export function evidenceNumber(n: number, sumA: bigint, sumA2: bigint): number {
  return wadToNumber(evidenceFromSums(n, sumA, sumA2).t);
}

export function consistencyBps(n: number, nPos: number): number {
  if (n <= 0) return 0;
  return Math.round((nPos * 10_000) / n);
}

export function nextStageTargets(
  stage: StageName,
  ladder: { n1: number; n2: number; nMax: number; t1: number; t2: number; d1: number; d2: number },
): { nRequired: number; evidenceRequired: number; ddLimitBps: number } {
  if (stage === 'Shadow') {
    return { nRequired: ladder.n1, evidenceRequired: ladder.t1, ddLimitBps: ladder.d1 };
  }
  if (stage === 'Seeded') {
    return { nRequired: ladder.n2, evidenceRequired: ladder.t2, ddLimitBps: ladder.d2 };
  }
  return { nRequired: ladder.nMax, evidenceRequired: ladder.t2, ddLimitBps: ladder.d2 };
}
