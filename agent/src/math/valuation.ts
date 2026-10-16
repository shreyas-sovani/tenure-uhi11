/** Oracle-free valuation — PRD §7.1 (block-open tick ring). */
import { getSqrtPriceAtTick } from './tick';
import { floorDiv } from './wad';

/**
 * Mean of the ring, rounded half up (toward +∞): floor((2·Σ + K) / (2·K)).
 * `ring` holds the most recent block-open ticks (at most K; fewer while the ring is filling).
 */
export function valuationTick(ring: readonly number[]): number {
  if (ring.length === 0) throw new Error('valuation: empty ring');
  const sum = ring.reduce((a, b) => a + BigInt(b), 0n);
  const k = BigInt(ring.length);
  return Number(floorDiv(2n * sum + k, 2n * k));
}

export function valuation(ring: readonly number[]): { valTick: number; sqrtPriceVal: bigint } {
  const valTick = valuationTick(ring);
  return { valTick, sqrtPriceVal: getSqrtPriceAtTick(valTick) };
}

/** Push into a ring of capacity K (drops the oldest). Pure. */
export function pushRing(ring: readonly number[], tick: number, k: number): number[] {
  const next = [...ring, tick];
  return next.length > k ? next.slice(next.length - k) : next;
}
