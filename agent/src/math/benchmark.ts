/** Passive benchmark — PRD §7.5. Quote currency q defaults to 1 (token1). */
import { getLiquidityForAmounts } from './liquidity';
import {
  ceilToSpacing,
  floorToSpacing,
  getSqrtPriceAtTick,
  maxUsableTick,
  minUsableTick,
} from './tick';
import { legValue, quoteValue, token0ToToken1, token1ToToken0, type Quote } from './value';
import { mulDiv, Q128 } from './wad';

export type BenchmarkType = 'FullRange' | 'Band';

export interface BenchmarkInit {
  navB0: bigint;
  sqrtPriceVal: bigint;
  valTick: number;
  spacing: number;
  type: BenchmarkType;
  /** Half-width in ticks for Band(w). */
  bandWidth?: number;
  q?: Quote;
}

export interface BenchmarkState {
  xB: bigint;
  yB: bigint;
  liquidity: bigint;
  lower: number;
  upper: number;
}

/** Initial 50/50-by-value split: returns (x_b, y_b) in token units. */
export function splitHalf(
  navB0: bigint,
  sqrtPriceVal: bigint,
  q: Quote = 1,
): { xB: bigint; yB: bigint } {
  const half = navB0 / 2n;
  return q === 1
    ? { xB: token1ToToken0(half, sqrtPriceVal), yB: half }
    : { xB: half, yB: token0ToToken1(half, sqrtPriceVal) };
}

export function benchmarkRange(
  type: BenchmarkType,
  spacing: number,
  valTick: number,
  bandWidth = 0,
): { lower: number; upper: number } {
  if (type === 'FullRange') return { lower: minUsableTick(spacing), upper: maxUsableTick(spacing) };
  const lower = Math.max(floorToSpacing(valTick - bandWidth, spacing), minUsableTick(spacing));
  const upper = Math.min(ceilToSpacing(valTick + bandWidth, spacing), maxUsableTick(spacing));
  if (!(lower < upper)) throw new Error('benchmark: degenerate band');
  return { lower, upper };
}

export function initBenchmark(i: BenchmarkInit): BenchmarkState {
  const q = i.q ?? 1;
  const { xB, yB } = splitHalf(i.navB0, i.sqrtPriceVal, q);
  const { lower, upper } = benchmarkRange(i.type, i.spacing, i.valTick, i.bandWidth);
  const liquidity = getLiquidityForAmounts(
    i.sqrtPriceVal,
    getSqrtPriceAtTick(lower),
    getSqrtPriceAtTick(upper),
    xB,
    yB,
  );
  return { xB, yB, liquidity, lower, upper };
}

/** Fee delta since checkpoint: L_b × (fg_now − fg_cp) / Q128. Growth counters are mod 2^256. */
export function benchmarkFeeDelta(liquidity: bigint, fgNow: bigint, fgCp: bigint): bigint {
  const mod = 1n << 256n;
  const delta = (fgNow - fgCp + mod) % mod;
  return mulDiv(liquidity, delta, Q128);
}

export interface BenchmarkNavInput {
  liquidity: bigint;
  lower: number;
  upper: number;
  bFees0: bigint;
  bFees1: bigint;
  sqrtPriceVal: bigint;
  q?: Quote;
}

/** NAV_b = value(L_b range, sqrtPriceVal) + bFees_q + bFees_¬q · P. */
export function benchmarkNav(i: BenchmarkNavInput): bigint {
  const q = i.q ?? 1;
  const principal = legValue(
    { lower: i.lower, upper: i.upper, liquidity: i.liquidity },
    i.sqrtPriceVal,
    q,
  );
  return principal + quoteValue(i.bFees0, i.bFees1, i.sqrtPriceVal, q);
}

/** HODL value (display only): quote value of the initial (x_b, y_b) at the current price. */
export function hodlNav(xB: bigint, yB: bigint, sqrtPriceVal: bigint, q: Quote = 1): bigint {
  return quoteValue(xB, yB, sqrtPriceVal, q);
}
