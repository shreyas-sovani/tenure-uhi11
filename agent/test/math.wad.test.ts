import { describe, expect, it } from 'vitest';
import {
  abs,
  divUp,
  floorDiv,
  intLog2,
  isqrt,
  max,
  min,
  mulDiv,
  mulDivUp,
  MAX_UINT256,
  sqrtWad,
  stringify,
  WAD,
} from '../src/math';

describe('wad primitives', () => {
  it('mulDiv floors, mulDivUp ceils, both throw on bad input', () => {
    expect(mulDiv(7n, 3n, 2n)).toBe(10n);
    expect(mulDivUp(7n, 3n, 2n)).toBe(11n);
    expect(mulDivUp(8n, 3n, 2n)).toBe(12n);
    expect(() => mulDiv(1n, 1n, 0n)).toThrow();
    expect(() => mulDivUp(1n, 1n, 0n)).toThrow();
    expect(() => mulDiv(MAX_UINT256, 2n, 1n)).toThrow();
    expect(() => mulDivUp(MAX_UINT256, 2n, 1n)).toThrow();
  });

  it('divUp', () => {
    expect(divUp(10n, 5n)).toBe(2n);
    expect(divUp(11n, 5n)).toBe(3n);
    expect(() => divUp(1n, 0n)).toThrow();
  });

  it('isqrt is exact floor sqrt', () => {
    for (const n of [
      0n,
      1n,
      2n,
      3n,
      4n,
      15n,
      16n,
      17n,
      10n ** 36n,
      10n ** 36n - 1n,
      2n ** 200n + 12345n,
    ]) {
      const r = isqrt(n);
      expect(r * r <= n).toBe(true);
      expect((r + 1n) * (r + 1n) > n).toBe(true);
    }
    expect(() => isqrt(-1n)).toThrow();
    expect(sqrtWad(4n * WAD)).toBe(2n * WAD);
  });

  it('intLog2 = bit length − 1', () => {
    expect([0n, 1n, 2n, 3n, 4n, 7n, 8n, 255n, 256n].map(intLog2)).toEqual([
      0, 0, 1, 1, 2, 2, 3, 7, 8,
    ]);
  });

  it('min/max/abs/floorDiv', () => {
    expect(min(1n, 2n)).toBe(1n);
    expect(min(3n, 2n)).toBe(2n);
    expect(max(1n, 2n)).toBe(2n);
    expect(max(3n, 2n)).toBe(3n);
    expect(abs(-5n)).toBe(5n);
    expect(abs(5n)).toBe(5n);
    expect(floorDiv(-7n, 2n)).toBe(-4n);
    expect(floorDiv(7n, 2n)).toBe(3n);
    expect(floorDiv(-8n, 2n)).toBe(-4n);
    expect(floorDiv(7n, -2n)).toBe(-4n);
  });

  it('stringify converts bigint recursively', () => {
    expect(stringify({ a: 1n, b: [2n, { c: 3n }], d: 'x', e: null, f: 4 })).toEqual({
      a: '1',
      b: ['2', { c: '3' }],
      d: 'x',
      e: null,
      f: 4,
    });
  });
});
