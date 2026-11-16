import { describe, expect, it } from 'vitest';
import { getSqrtPriceAtTick } from '../src/math/tick';
import {
  flowRouter,
  parseScale,
  planSwap,
  replayDelayMs,
  replaySwaps,
  sliceSwaps,
  v4ExactIn,
} from '../src/flow/replay';
import type { DatasetSwap } from '../src/data/dataset';

function swap(over: Partial<DatasetSwap> = {}): DatasetSwap {
  return {
    block: 10,
    ts: 1_000,
    zeroForOne: true,
    amountSpecified: '1000000',
    sqrtPriceAfter: getSqrtPriceAtTick(-200000).toString(),
    tickAfter: -200000,
    ...over,
  };
}

describe('sliceSwaps', () => {
  const swaps = [swap({ block: 1 }), swap({ block: 2 }), swap({ block: 3 })];

  it('offset 2 limit 1 returns the third swap', () => {
    expect(sliceSwaps(swaps, 2, 1)).toEqual([swaps[2]]);
  });

  it('offset 0 limit 0 returns every swap', () => {
    expect(sliceSwaps(swaps, 0, 0)).toEqual(swaps);
  });

  it('throws on a negative offset', () => {
    expect(() => sliceSwaps(swaps, -1, 0)).toThrow('--offset must be a non-negative integer');
  });
});

describe('flow router', () => {
  it('uses the flag when the deployment file has no PoolSwapTest', () => {
    expect(flowRouter(undefined, '0x9b6b46e2c869aa39918db7f52f5557fe577b6eee')).toBe(
      '0x9b6b46e2c869aa39918db7f52f5557fe577b6eee',
    );
    expect(flowRouter('0xabc', undefined)).toBe('0xabc');
    expect(() => flowRouter(undefined, undefined)).toThrow(/pass --swap-router/);
  });
});

describe('flow replay plan', () => {
  it('scales a positive exact-in and signs it negative for v4', () => {
    expect(parseScale('0.01')).toBe(10_000);
    const planned = planSwap(swap(), 0, { scalePpm: 10_000, slippageBps: 50 });
    expect(planned.ok).toBe(true);
    if (!planned.ok) return;
    expect(planned.swap.amountSpecified).toBe(v4ExactIn(10_000n));
    expect(planned.swap.amountSpecified < 0n).toBe(true);
    expect(planned.swap.sqrtPriceLimitX96 < BigInt(swap().sqrtPriceAfter)).toBe(true);
  });

  it('skips a scale that rounds to zero', () => {
    const planned = planSwap(swap({ amountSpecified: '10' }), 3, { scalePpm: 1, slippageBps: 0 });
    expect(planned).toEqual({ ok: false, index: 3, reason: 'scaled amount is 0' });
  });

  it('compresses time by the speed multiplier', () => {
    expect(replayDelayMs(20, 20)).toBe(1000);
    expect(replayDelayMs(0, 20)).toBe(0);
  });

  it('skips reverting swaps and keeps going', async () => {
    const swaps = [
      swap(),
      swap({ ts: 1001, zeroForOne: false }),
      swap({ ts: 1002, amountSpecified: '1' }),
    ];
    const report = await replaySwaps(
      swaps,
      { scalePpm: parseScale('0.01'), slippageBps: 100, speed: 1000 },
      {
        simulate: async (s) => {
          if (s.index === 1) throw new Error('revert Slippage()');
        },
        send: async () => {},
      },
      { sleep: async () => {} },
    );
    expect(report.sent).toBe(1);
    expect(report.skipped).toBe(2);
    expect(report.failed).toBe(0);
    expect(report.skipped / report.planned).toBeLessThan(0.8);
  });
});
