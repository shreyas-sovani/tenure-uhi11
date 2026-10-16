import { describe, expect, it } from 'vitest';
import {
  benchmarkFeeDelta,
  benchmarkNav,
  benchmarkRange,
  getSqrtPriceAtTick,
  hodlNav,
  initBenchmark,
  maxUsableTick,
  minUsableTick,
  Q128,
  WAD,
} from '../src/math';

const V0 = 10_000n * WAD;

describe('benchmark (PRD §7.5)', () => {
  it('full range: initial NAV ≈ NAV_b0 and equals HODL at inception', () => {
    for (const tick of [-120_000, -60, 0, 85_000, 150_000]) {
      const sp = getSqrtPriceAtTick(tick);
      const b = initBenchmark({
        navB0: V0,
        sqrtPriceVal: sp,
        valTick: tick,
        spacing: 60,
        type: 'FullRange',
      });
      expect(b.lower).toBe(minUsableTick(60));
      expect(b.upper).toBe(maxUsableTick(60));
      const nav = benchmarkNav({ ...b, bFees0: 0n, bFees1: 0n, sqrtPriceVal: sp });
      const hodl = hodlNav(b.xB, b.yB, sp);
      expect(nav <= hodl).toBe(true); // liquidity is rounded down
      expect(((hodl - nav) * 10n ** 9n) / hodl).toBe(0n);
      expect(((V0 - hodl) * 10n ** 9n) / V0).toBe(0n);
    }
  });

  it('quote = token0 mirrors quote = token1', () => {
    const sp = getSqrtPriceAtTick(20_000);
    const b = initBenchmark({
      navB0: V0,
      sqrtPriceVal: sp,
      valTick: 20_000,
      spacing: 10,
      type: 'FullRange',
      q: 0,
    });
    const nav = benchmarkNav({ ...b, bFees0: 0n, bFees1: 0n, sqrtPriceVal: sp, q: 0 });
    expect(((V0 - nav) * 10n ** 9n) / V0).toBe(0n);
    expect(hodlNav(b.xB, b.yB, sp, 0) <= V0 + 2n).toBe(true);
  });

  it('NAV is non-decreasing in fee growth at fixed price', () => {
    const sp = getSqrtPriceAtTick(1000);
    const b = initBenchmark({
      navB0: V0,
      sqrtPriceVal: sp,
      valTick: 1000,
      spacing: 10,
      type: 'FullRange',
    });
    let prev = 0n;
    for (let i = 0; i < 30; i++) {
      const g = BigInt(i) * (Q128 / 1000n);
      const f0 = benchmarkFeeDelta(b.liquidity, g, 0n);
      const f1 = benchmarkFeeDelta(b.liquidity, g * 2n, 0n);
      const nav = benchmarkNav({ ...b, bFees0: f0, bFees1: f1, sqrtPriceVal: sp });
      expect(nav >= prev).toBe(true);
      prev = nav;
    }
  });

  it('fee delta handles uint256 wraparound and zero', () => {
    expect(benchmarkFeeDelta(5n, 10n, 10n)).toBe(0n);
    const mod = 1n << 256n;
    expect(benchmarkFeeDelta(Q128, 3n, mod - 2n)).toBe(5n);
    expect(benchmarkFeeDelta(Q128, 100n, 0n)).toBe(100n);
  });

  it('band benchmark is aligned and brackets valTick', () => {
    const r = benchmarkRange('Band', 10, 1234, 500);
    expect(r).toEqual({ lower: 730, upper: 1740 });
    expect(benchmarkRange('Band', 60, -7, 100)).toEqual({ lower: -120, upper: 120 });
    const sp = getSqrtPriceAtTick(1234);
    const b = initBenchmark({
      navB0: V0,
      sqrtPriceVal: sp,
      valTick: 1234,
      spacing: 10,
      type: 'Band',
      bandWidth: 500,
    });
    expect(b.lower).toBe(730);
    expect(b.liquidity > 0n).toBe(true);
    // Band concentrates liquidity: more liquidity than full range for the same NAV.
    const full = initBenchmark({
      navB0: V0,
      sqrtPriceVal: sp,
      valTick: 1234,
      spacing: 10,
      type: 'FullRange',
    });
    expect(b.liquidity > full.liquidity).toBe(true);
    expect(() => benchmarkRange('Band', 10, 1234, 0)).not.toThrow();
    expect(() => benchmarkRange('Band', 1, 0, 0)).toThrow();
    expect(benchmarkRange('Band', 10, 887_000, 5000).upper).toBe(maxUsableTick(10));
  });

  it('IL shows up: benchmark below HODL after a price move (no fees)', () => {
    const sp0 = getSqrtPriceAtTick(0);
    const b = initBenchmark({
      navB0: V0,
      sqrtPriceVal: sp0,
      valTick: 0,
      spacing: 60,
      type: 'FullRange',
    });
    const sp1 = getSqrtPriceAtTick(6932); // price ×2
    const nav = benchmarkNav({ ...b, bFees0: 0n, bFees1: 0n, sqrtPriceVal: sp1 });
    const hodl = hodlNav(b.xB, b.yB, sp1);
    expect(nav < hodl).toBe(true);
    // 50/50 constant-product: V = 2·sqrt(k·P) → ratio to HODL ≈ 2·sqrt(2)/3 ≈ 0.9428
    const ratio = Number((nav * 10_000n) / hodl) / 10_000;
    expect(ratio).toBeGreaterThan(0.94);
    expect(ratio).toBeLessThan(0.945);
  });
});
