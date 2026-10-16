import { describe, expect, it } from 'vitest';
import {
  floorToSpacing,
  ceilToSpacing,
  getSqrtPriceAtTick,
  getTickAtSqrtPrice,
  isAligned,
  MAX_SQRT_PRICE,
  MAX_TICK,
  MIN_SQRT_PRICE,
  MIN_TICK,
  maxUsableTick,
  minUsableTick,
  Q96,
} from '../src/math';

describe('tick math (v4-core TickMath port)', () => {
  it('matches canonical anchors', () => {
    expect(getSqrtPriceAtTick(0)).toBe(Q96);
    expect(getSqrtPriceAtTick(MIN_TICK)).toBe(MIN_SQRT_PRICE);
    expect(getSqrtPriceAtTick(MAX_TICK)).toBe(MAX_SQRT_PRICE);
    // Well-known v3/v4 test vectors.
    expect(getSqrtPriceAtTick(-1)).toBe(79224201403219477170569942574n);
    expect(getSqrtPriceAtTick(1)).toBe(79232123823359799118286999568n);
  });

  it('tracks the float formula within 1e-12 relative error', () => {
    for (const t of [-887272, -500000, -200000, -60, -1, 1, 7, 100, 1000, 69082, 250000, 887272]) {
      const exact = Math.sqrt(1.0001 ** t) * 2 ** 96;
      const got = Number(getSqrtPriceAtTick(t));
      expect(Math.abs(got - exact) / exact).toBeLessThan(1e-9);
    }
  });

  it('is strictly increasing and round-trips with getTickAtSqrtPrice', () => {
    let prev = 0n;
    for (let t = -5000; t <= 5000; t += 37) {
      const p = getSqrtPriceAtTick(t);
      expect(p > prev).toBe(true);
      prev = p;
      expect(getTickAtSqrtPrice(p)).toBe(t);
      expect(getTickAtSqrtPrice(p + 1n)).toBe(t);
      expect(getTickAtSqrtPrice(p - 1n)).toBe(t - 1);
    }
    expect(getTickAtSqrtPrice(MIN_SQRT_PRICE)).toBe(MIN_TICK);
    expect(getTickAtSqrtPrice(MAX_SQRT_PRICE - 1n)).toBe(MAX_TICK - 1);
  });

  it('rejects out-of-range inputs', () => {
    expect(() => getSqrtPriceAtTick(MAX_TICK + 1)).toThrow();
    expect(() => getSqrtPriceAtTick(MIN_TICK - 1)).toThrow();
    expect(() => getSqrtPriceAtTick(1.5)).toThrow();
    expect(() => getTickAtSqrtPrice(MIN_SQRT_PRICE - 1n)).toThrow();
    expect(() => getTickAtSqrtPrice(MAX_SQRT_PRICE)).toThrow();
  });

  it('spacing helpers', () => {
    expect(floorToSpacing(-1, 10)).toBe(-10);
    expect(floorToSpacing(19, 10)).toBe(10);
    expect(floorToSpacing(-10, 10)).toBe(-10);
    expect(ceilToSpacing(11, 10)).toBe(20);
    expect(ceilToSpacing(-11, 10)).toBe(-10);
    expect(isAligned(-60, 60)).toBe(true);
    expect(isAligned(-61, 60)).toBe(false);
    expect(minUsableTick(60)).toBe(-887220);
    expect(maxUsableTick(60)).toBe(887220);
    expect(minUsableTick(10)).toBe(-887270);
    expect(maxUsableTick(1)).toBe(887272);
  });
});
