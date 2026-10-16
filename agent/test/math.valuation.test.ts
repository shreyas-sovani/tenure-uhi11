import { describe, expect, it } from 'vitest';
import {
  getSqrtPriceAtTick,
  LAMBDA,
  pushRing,
  sigmaTicksWad,
  valuation,
  valuationTick,
  volSeries,
  volUpdate,
  WAD,
} from '../src/math';

describe('valuation (PRD §7.1)', () => {
  it('mean tick, rounded half up, handles negatives', () => {
    expect(valuationTick([100])).toBe(100);
    expect(valuationTick([0, 1])).toBe(1); // 0.5 → up
    expect(valuationTick([-1, 0])).toBe(0); // −0.5 → up
    expect(valuationTick([-3, -2, -2])).toBe(-2); // −2.33 → −2
    expect(valuationTick([-3, -3, -2])).toBe(-3); // −2.67 → −3
    expect(valuationTick([10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 1000])).toBe(
      72,
    );
  });

  it('single-block spike moves the valuation by < spike/K', () => {
    const K = 16;
    const ring = Array(K).fill(1000) as number[];
    const spiked = pushRing(ring, 1000 + 800, K);
    const move = valuationTick(spiked) - valuationTick(ring);
    expect(move).toBeLessThanOrEqual(Math.ceil(800 / K));
    expect(move).toBeGreaterThan(0);
  });

  it('pushRing keeps at most K, valuation returns sqrt price', () => {
    expect(pushRing([1, 2, 3], 4, 3)).toEqual([2, 3, 4]);
    expect(pushRing([1], 2, 3)).toEqual([1, 2]);
    expect(valuation([60, 60]).sqrtPriceVal).toBe(getSqrtPriceAtTick(60));
    expect(() => valuationTick([])).toThrow();
  });
});

describe('vol (PRD §7.12)', () => {
  it('EWMA converges to d² for constant moves', () => {
    let e = 0n;
    for (let i = 0; i < 2000; i++) e = volUpdate(e, 5);
    const sigma = Number(sigmaTicksWad(e)) / 1e18;
    expect(Math.abs(sigma - 5)).toBeLessThan(1e-6);
  });

  it('zero moves decay; λ = 0.97', () => {
    expect(LAMBDA).toBe(97n * 10n ** 16n);
    const e0 = volUpdate(0n, 10);
    expect(e0).toBe(3n * 10n ** 16n * 100n);
    expect(volUpdate(e0, 0)).toBe((LAMBDA * e0) / WAD);
  });

  it('series replays block-open ticks', () => {
    const s = volSeries([100, 103, 103, 99]);
    expect(s.map((x) => x.d)).toEqual([3, 0, -4]);
    expect(s[2]!.ewmaVarWad > 0n).toBe(true);
    expect(volSeries([5])).toEqual([]);
  });
});
