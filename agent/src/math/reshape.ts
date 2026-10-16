/**
 * Swap-free reshape — PRD §7.10 (`ReshapeLib.compute`).
 *
 * Differences from the PRD pseudo-code that make it implementable (documented in docs/fixtures.md):
 *  - the current sqrt price is an explicit input (`tick` must equal `getTickAtSqrtPrice(sqrtPriceX96)`);
 *  - liquidity is rounded DOWN, amounts consumed are rounded UP (what PoolManager charges) and then
 *    clamped to the inventory; idle = inventory − clamped amount;
 *  - legs with zero liquidity are omitted;
 *  - if the price sits exactly on the core bucket's lower edge (sqrtP == sqrt(tf)) the token1 bound
 *    L1max is treated as unbounded (the core then holds token0 only).
 */
import {
  getAmountsForLiquidityUp,
  getLiquidityForAmount0,
  getLiquidityForAmount1,
} from './liquidity';
import { floorToSpacing, getSqrtPriceAtTick, getTickAtSqrtPrice, isAligned } from './tick';
import { BPS, MAX_UINT256, min } from './wad';

export const LEG_CORE = 0;
export const LEG_LOWER_WING = 1;
export const LEG_UPPER_WING = 2;
export type LegKind = 0 | 1 | 2;

export interface Target {
  lower: number;
  upper: number;
  coreWeightBps: number;
}

export interface Leg {
  lower: number;
  upper: number;
  liquidity: bigint;
  kind: LegKind;
}

export interface ReshapeInput {
  b0: bigint;
  b1: bigint;
  target: Target;
  sqrtPriceX96: bigint;
  tick: number;
  spacing: number;
}

export interface ReshapeResult {
  legs: Leg[];
  idle0: bigint;
  idle1: bigint;
}

function clampSub(a: bigint, b: bigint): bigint {
  return a > b ? a - b : 0n;
}

export function reshape(input: ReshapeInput): ReshapeResult {
  const { b0, b1, target, sqrtPriceX96: sqrtP, tick, spacing } = input;
  const { lower: a, upper: b, coreWeightBps } = target;
  if (!(a < b)) throw new Error('reshape: lower must be < upper');
  if (!isAligned(a, spacing) || !isAligned(b, spacing))
    throw new Error('reshape: unaligned target');
  if (coreWeightBps < 0 || coreWeightBps > 10_000) throw new Error('reshape: bad coreWeightBps');
  if (getTickAtSqrtPrice(sqrtP) !== tick) throw new Error('reshape: tick/sqrtPrice mismatch');

  const sqA = getSqrtPriceAtTick(a);
  const sqB = getSqrtPriceAtTick(b);

  if (tick < a) {
    // Entirely above price: only token0 can be placed.
    const L = getLiquidityForAmount0(sqA, sqB, b0);
    const used = getAmountsForLiquidityUp(sqrtP, sqA, sqB, L);
    const legs: Leg[] = L > 0n ? [{ lower: a, upper: b, liquidity: L, kind: LEG_UPPER_WING }] : [];
    return { legs, idle0: b0 - min(used.amount0, b0), idle1: b1 };
  }
  if (tick >= b) {
    // Entirely below price: only token1.
    const L = getLiquidityForAmount1(sqA, sqB, b1);
    const used = getAmountsForLiquidityUp(sqrtP, sqA, sqB, L);
    const legs: Leg[] = L > 0n ? [{ lower: a, upper: b, liquidity: L, kind: LEG_LOWER_WING }] : [];
    return { legs, idle0: b0, idle1: b1 - min(used.amount1, b1) };
  }

  const tf = floorToSpacing(tick, spacing);
  const tcu = tf + spacing;
  const sqTf = getSqrtPriceAtTick(tf);
  const sqTcu = getSqrtPriceAtTick(tcu);

  const l0max = getLiquidityForAmount0(sqrtP, sqTcu, b0);
  // At the exact lower edge of the core bucket no token1 is needed: the bound is unbounded.
  const l1max = sqrtP > sqTf ? getLiquidityForAmount1(sqTf, sqrtP, b1) : MAX_UINT256;
  const lCore = (min(l0max, l1max) * BigInt(coreWeightBps)) / BPS;
  const core = getAmountsForLiquidityUp(sqrtP, sqTf, sqTcu, lCore);
  const c0 = min(core.amount0, b0);
  const c1 = min(core.amount1, b1);
  let idle0 = b0 - c0;
  let idle1 = b1 - c1;

  const legs: Leg[] = [];
  if (lCore > 0n) legs.push({ lower: tf, upper: tcu, liquidity: lCore, kind: LEG_CORE });

  if (tcu < b && idle0 > 0n) {
    const L = getLiquidityForAmount0(sqTcu, sqB, idle0);
    if (L > 0n) {
      const used = getAmountsForLiquidityUp(sqrtP, sqTcu, sqB, L);
      legs.push({ lower: tcu, upper: b, liquidity: L, kind: LEG_UPPER_WING });
      idle0 = clampSub(idle0, used.amount0);
    }
  }
  if (a < tf && idle1 > 0n) {
    const L = getLiquidityForAmount1(sqA, sqTf, idle1);
    if (L > 0n) {
      const used = getAmountsForLiquidityUp(sqrtP, sqA, sqTf, L);
      legs.push({ lower: a, upper: tf, liquidity: L, kind: LEG_LOWER_WING });
      idle1 = clampSub(idle1, used.amount1);
    }
  }
  return { legs, idle0, idle1 };
}
