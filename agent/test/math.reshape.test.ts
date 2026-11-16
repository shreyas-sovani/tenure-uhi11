import { describe, expect, it } from 'vitest';
import {
  getAmountsForLiquidity,
  getAmountsForLiquidityUp,
  getLiquidityForAmounts,
  getSqrtPriceAtTick,
  getTickAtSqrtPrice,
  maxUsableTick,
  minUsableTick,
  reshape,
  LEG_CORE,
  LEG_LOWER_WING,
  LEG_UPPER_WING,
  Q96,
  WAD,
  legValue,
  quoteValue,
  toQuote,
  token0ToToken1,
  token1ToToken0,
} from '../src/math';
import { Rng } from '../src/fixtures/rng';

const E18 = WAD;

function run(
  b0: bigint,
  b1: bigint,
  a: number,
  b: number,
  core: number,
  sqrtP: bigint,
  spacing: number,
) {
  const tick = getTickAtSqrtPrice(sqrtP);
  return reshape({
    b0,
    b1,
    target: { lower: a, upper: b, coreWeightBps: core },
    sqrtPriceX96: sqrtP,
    tick,
    spacing,
  });
}

describe('liquidity amounts', () => {
  it('round trip floors liquidity and amounts', () => {
    const sp = getSqrtPriceAtTick(500);
    const a = getSqrtPriceAtTick(-1000);
    const b = getSqrtPriceAtTick(2000);
    const L = getLiquidityForAmounts(sp, a, b, 10n * E18, 30_000n * E18);
    const am = getAmountsForLiquidity(sp, a, b, L);
    const up = getAmountsForLiquidityUp(sp, a, b, L);
    expect(am.amount0 <= 10n * E18 && am.amount1 <= 30_000n * E18).toBe(true);
    expect(up.amount0 >= am.amount0 && up.amount1 >= am.amount1).toBe(true);
    expect(up.amount0 - am.amount0 <= 2n && up.amount1 - am.amount1 <= 1n).toBe(true);
  });

  it('covers below / inside / above for every function', () => {
    const a = getSqrtPriceAtTick(-100);
    const b = getSqrtPriceAtTick(100);
    for (const t of [-500, 0, 500]) {
      const sp = getSqrtPriceAtTick(t);
      const L = getLiquidityForAmounts(sp, b, a, 10n ** 20n, 10n ** 20n); // reversed order accepted
      expect(L > 0n).toBe(true);
      const f = getAmountsForLiquidity(sp, b, a, L);
      const u = getAmountsForLiquidityUp(sp, b, a, L);
      if (t < 0) expect(f.amount1).toBe(0n);
      if (t > 0) expect(f.amount0).toBe(0n);
      expect(u.amount0 >= f.amount0).toBe(true);
      expect(u.amount1 >= f.amount1).toBe(true);
    }
  });
});

describe('value helpers', () => {
  it('quote conversions', () => {
    const sp = getSqrtPriceAtTick(69082); // ~ 1000 token1 per token0
    const one = E18;
    const v = token0ToToken1(one, sp);
    expect(v > 990n * E18 && v < 1010n * E18).toBe(true);
    expect(token1ToToken0(v, sp) <= one).toBe(true);
    expect(quoteValue(one, 5n, sp, 1)).toBe(v + 5n);
    expect(quoteValue(7n, v, sp, 0) >= 7n + one - 2n).toBe(true);
    expect(toQuote(9n, true, sp)).toBe(9n);
    expect(toQuote(one, false, sp, 1)).toBe(v);
    expect(toQuote(v, false, sp, 0) <= one).toBe(true);
    const lv = legValue({ lower: 60000, upper: 80000, liquidity: 10n ** 18n }, sp, 1);
    expect(lv > 0n).toBe(true);
  });
});

describe('reshape (PRD §7.10)', () => {
  const spacing = 10;
  const sp = getSqrtPriceAtTick(1005);

  it('price above range → only token1 placed (lower wing)', () => {
    const r = run(5n * E18, 9_000n * E18, 100, 500, 10_000, sp, spacing);
    expect(r.legs).toHaveLength(1);
    expect(r.legs[0]?.kind).toBe(LEG_LOWER_WING);
    expect(r.idle0).toBe(5n * E18);
    expect(r.idle1 < 3n).toBe(true);
  });

  it('price below range → only token0 placed (upper wing)', () => {
    const r = run(5n * E18, 9_000n * E18, 2000, 3000, 10_000, sp, spacing);
    expect(r.legs).toHaveLength(1);
    expect(r.legs[0]?.kind).toBe(LEG_UPPER_WING);
    expect(r.idle1).toBe(9_000n * E18);
    expect(r.idle0 < 3n).toBe(true);
  });

  it('price inside → core + wings; core contains the current tick', () => {
    const r = run(5n * E18, 9_000n * E18, 500, 1500, 10_000, sp, spacing);
    const kinds = r.legs.map((l) => l.kind);
    expect(kinds).toContain(LEG_CORE);
    const core = r.legs.find((l) => l.kind === LEG_CORE)!;
    expect(core.lower).toBe(1000);
    expect(core.upper).toBe(1010);
  });

  it('coreWeight 0 yields wings only, no zero-liquidity legs', () => {
    const r = run(5n * E18, 9_000n * E18, 500, 1500, 0, sp, spacing);
    expect(r.legs.every((l) => l.kind !== LEG_CORE && l.liquidity > 0n)).toBe(true);
  });

  it('range edge cases: a == tf and tcu == b drop wings', () => {
    const r = run(1n * E18, 1_000n * E18, 1000, 1010, 10_000, sp, spacing);
    expect(r.legs.map((l) => l.kind)).toEqual([LEG_CORE]);
  });

  it('zero inventories', () => {
    expect(run(0n, 0n, 500, 1500, 10_000, sp, spacing).legs).toEqual([]);
    const only0 = run(5n * E18, 0n, 500, 1500, 10_000, sp, spacing);
    expect(only0.legs.every((l) => l.kind === LEG_UPPER_WING || l.kind === LEG_CORE)).toBe(true);
    expect(run(0n, 5n * E18, 2000, 3000, 10_000, sp, spacing).legs).toEqual([]);
    expect(run(5n * E18, 0n, 100, 500, 10_000, sp, spacing).legs).toEqual([]);
  });

  it('extreme usable ticks', () => {
    for (const s of [1, 10, 60]) {
      const lo = minUsableTick(s);
      const hi = maxUsableTick(s);
      const mid = getSqrtPriceAtTick(0);
      const r = run(10n ** 24n, 10n ** 24n, lo, hi, 5_000, mid, s);
      expect(r.legs.length).toBeGreaterThan(0);
      const top = run(10n ** 24n, 10n ** 24n, lo, hi, 5_000, getSqrtPriceAtTick(hi - 1), s);
      expect(top.legs.length).toBeGreaterThan(0);
    }
  });

  it('price exactly on the core bucket lower edge', () => {
    const edge = getSqrtPriceAtTick(1000);
    const r = run(5n * E18, 9_000n * E18, 500, 1500, 10_000, edge, spacing);
    const core = r.legs.find((l) => l.kind === LEG_CORE)!;
    expect(core.lower).toBe(1000);
    expect(r.idle1 < 9_000n * E18).toBe(true);
  });

  it('validation errors', () => {
    expect(() => run(1n, 1n, 100, 100, 10_000, sp, spacing)).toThrow();
    expect(() => run(1n, 1n, 105, 200, 10_000, sp, spacing)).toThrow();
    expect(() => run(1n, 1n, 100, 200, 10_001, sp, spacing)).toThrow();
    expect(() =>
      reshape({
        b0: 1n,
        b1: 1n,
        target: { lower: 100, upper: 200, coreWeightBps: 1 },
        sqrtPriceX96: sp,
        tick: 3,
        spacing,
      }),
    ).toThrow();
  });

  it('fuzz: never exceeds inventory, aligned, no hole at current tick', () => {
    const rng = new Rng(7);
    for (let i = 0; i < 4000; i++) {
      const spacingF = rng.pick([1, 10, 60]);
      const tick = rng.int(-200_000, 200_000);
      const sqrtP =
        getSqrtPriceAtTick(tick) +
        rng.big(0n, (getSqrtPriceAtTick(tick + 1) - getSqrtPriceAtTick(tick)) / 2n);
      const curTick = getTickAtSqrtPrice(sqrtP);
      const a = Math.floor((curTick + rng.int(-5000, 3000)) / spacingF) * spacingF;
      const b = a + spacingF * rng.int(1, 600);
      const core = rng.pick([0, 1, 2500, 5000, 7500, 10_000]);
      const b0 = rng.logBig(1n, 10n ** 27n);
      const b1 = rng.logBig(1n, 10n ** 30n);
      const r = run(b0, b1, a, b, core, sqrtP, spacingF);
      let used0 = 0n;
      let used1 = 0n;
      for (const leg of r.legs) {
        expect(leg.lower % spacingF === 0).toBe(true);
        expect(leg.upper % spacingF === 0).toBe(true);
        expect(leg.lower < leg.upper).toBe(true);
        expect(leg.lower >= a && leg.upper <= b).toBe(true);
        expect(leg.liquidity > 0n).toBe(true);
        const u = getAmountsForLiquidityUp(
          sqrtP,
          getSqrtPriceAtTick(leg.lower),
          getSqrtPriceAtTick(leg.upper),
          leg.liquidity,
        );
        used0 += u.amount0;
        used1 += u.amount1;
      }
      // PoolManager charges rounded-up amounts: bounded overshoot of ≤ 1 wei per leg.
      expect(used0 <= b0 + 3n).toBe(true);
      expect(used1 <= b1 + 3n).toBe(true);
      expect(r.idle0 >= 0n && r.idle1 >= 0n).toBe(true);
      expect(r.idle0 <= b0 && r.idle1 <= b1).toBe(true);
      const hasCore = r.legs.some((l) => l.kind === LEG_CORE);
      if (hasCore) {
        expect(r.legs.some((l) => l.lower <= curTick && curTick < l.upper)).toBe(true);
      }
      // Conservation of value (sanity): idle + placed ≈ inventory (placed amounts are ≤ ceil values)
      expect(r.idle0 + used0 >= b0 - 0n || r.idle0 + used0 + 3n >= b0).toBe(true);
    }
    void Q96;
  }, 20_000);
});
