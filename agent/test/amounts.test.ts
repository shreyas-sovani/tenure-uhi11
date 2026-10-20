import { describe, expect, it } from 'vitest';
import { applySlippage, parseTokenAmount } from '../src/ux/amounts';

describe('token amounts', () => {
  it('parses whole and fractional units', () => {
    expect(parseTokenAmount('1', 6)).toBe(1_000_000n);
    expect(parseTokenAmount('1.5', 6)).toBe(1_500_000n);
    expect(parseTokenAmount('0.01', 18)).toBe(10_000_000_000_000_000n);
    expect(parseTokenAmount('', 6)).toBeNull();
    expect(parseTokenAmount('1.0000001', 6)).toBeNull();
  });

  it('floors a preview by slippage bps', () => {
    expect(applySlippage(10_000n, 50)).toBe(9_950n);
    expect(applySlippage(10_000n, 0)).toBe(10_000n);
    expect(applySlippage(10_000n, 10_000)).toBe(0n);
  });
});
