/** Realized volatility — PRD §7.12. EWMA of squared block-open tick changes, λ = 0.97. */
import { sqrtWad, WAD } from './wad';

export const LAMBDA = 970_000_000_000_000_000n; // 0.97 WAD

/** One update: ewma' = λ·ewma/WAD + (WAD − λ)·d²; ewma is the variance in ticks², WAD-scaled. */
export function volUpdate(ewmaVarWad: bigint, d: number): bigint {
  const dd = BigInt(d) * BigInt(d);
  return (LAMBDA * ewmaVarWad) / WAD + (WAD - LAMBDA) * dd;
}

/** σ in ticks per block, WAD-scaled. */
export function sigmaTicksWad(ewmaVarWad: bigint): bigint {
  return sqrtWad(ewmaVarWad);
}

/** Replays a block-open tick series; returns (ewma, sigma) after each new block-open tick. */
export function volSeries(
  ticks: readonly number[],
): Array<{ d: number; ewmaVarWad: bigint; sigmaWad: bigint }> {
  const out: Array<{ d: number; ewmaVarWad: bigint; sigmaWad: bigint }> = [];
  let ewma = 0n;
  for (let i = 1; i < ticks.length; i++) {
    const d = (ticks[i] as number) - (ticks[i - 1] as number);
    ewma = volUpdate(ewma, d);
    out.push({ d, ewmaVarWad: ewma, sigmaWad: sigmaTicksWad(ewma) });
  }
  return out;
}
