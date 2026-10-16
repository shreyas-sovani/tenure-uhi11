import { describe, expect, it } from 'vitest';
import { chainConfig } from '../src/data/chains';
import { serializeDataset, validateDataset, type Dataset } from '../src/data/dataset';
import { fetchBackwards, fetchChunked, fetchWindow, splitWindows } from '../src/data/logs';
import { fetchTimestamps, sortLogs, toDatasetSwap } from '../src/data/swaps';

const noSleep = async () => {};

describe('log windowing', () => {
  it('splits ranges inclusively', () => {
    expect(splitWindows(0n, 24n, 10n)).toEqual([
      { from: 0n, to: 9n },
      { from: 10n, to: 19n },
      { from: 20n, to: 24n },
    ]);
    expect(splitWindows(5n, 5n, 10n)).toEqual([{ from: 5n, to: 5n }]);
    expect(() => splitWindows(0n, 1n, 0n)).toThrow();
  });

  it('collects every item once, in order, with concurrency', async () => {
    const seen: bigint[] = [];
    const items = await fetchChunked(
      async (w) => {
        const out: bigint[] = [];
        for (let b = w.from; b <= w.to; b++) if (b % 7n === 0n) out.push(b);
        return out;
      },
      0n,
      100n,
      { chunk: 13n, concurrency: 4, sleep: noSleep, onWindow: (w) => seen.push(w.from) },
    );
    expect(items).toEqual([...Array(15).keys()].map((i) => BigInt(i * 7)));
    expect(seen.length).toBe(8);
  });

  it('retries transient errors with backoff', async () => {
    let calls = 0;
    const out = await fetchWindow(
      async () => {
        if (++calls < 3) throw new Error('network blip');
        return [1];
      },
      { from: 0n, to: 9n },
      { retries: 5, minChunk: 1n, sleep: noSleep },
    );
    expect(out).toEqual([1]);
    expect(calls).toBe(3);
  });

  it('splits the window on range/size errors and still returns everything', async () => {
    const maxSpan = 25n;
    const out = await fetchChunked(
      async (w) => {
        if (w.to - w.from + 1n > maxSpan) throw new Error('query exceeds max block range');
        const r: bigint[] = [];
        for (let b = w.from; b <= w.to; b++) r.push(b);
        return r;
      },
      0n,
      99n,
      { chunk: 100n, concurrency: 1, sleep: noSleep, minChunk: 1n },
    );
    expect(out.length).toBe(100);
    expect(out[0]).toBe(0n);
    expect(out[99]).toBe(99n);
  });

  it('treats "response too large" as a split-the-window error', async () => {
    const out = await fetchChunked(
      async (w) => {
        if (w.to - w.from + 1n > 10n) throw new Error('backend response too large');
        return [w.from];
      },
      0n,
      39n,
      { chunk: 40n, concurrency: 1, sleep: noSleep, minChunk: 1n },
    );
    expect(out.length).toBeGreaterThan(1);
  });

  it('gives up after retries', async () => {
    await expect(
      fetchChunked(async () => Promise.reject(new Error('boom')), 0n, 5n, {
        chunk: 10n,
        retries: 2,
        sleep: noSleep,
      }),
    ).rejects.toThrow('boom');
    await expect(
      fetchWindow(
        async () => Promise.reject('string error'),
        { from: 0n, to: 1n },
        { retries: 0, minChunk: 1n, sleep: noSleep },
      ),
    ).rejects.toThrow('string error');
  });

  it('scans backwards until the target is met, returning the lowest block covered', async () => {
    // one item per block
    const fetcher = async (w: { from: bigint; to: bigint }) => {
      const r: bigint[] = [];
      for (let b = w.from; b <= w.to; b++) r.push(b);
      return r;
    };
    const r = await fetchBackwards(fetcher, 1000n, 0n, 250, {
      chunk: 100n,
      concurrency: 2,
      sleep: noSleep,
    });
    expect(r.items.length).toBeGreaterThanOrEqual(250);
    expect(r.items[r.items.length - 1]).toBe(1000n);
    expect(r.fromBlock).toBe(r.items[0]);
    const floorHit = await fetchBackwards(fetcher, 120n, 100n, 10_000, {
      chunk: 10n,
      concurrency: 2,
      sleep: noSleep,
    });
    expect(floorHit.fromBlock).toBe(100n);
    expect(floorHit.items.length).toBe(21);
  });
});

describe('swap conversion', () => {
  const base = { blockNumber: 100n, logIndex: 0 };
  it('zeroForOne when token0 delta is negative; amountSpecified = |input|', () => {
    const s = toDatasetSwap(
      {
        ...base,
        args: {
          amount0: -5n * 10n ** 18n,
          amount1: 15_000_000_000n,
          sqrtPriceX96: 123n,
          tick: -193_000,
        },
      },
      1_700_000_000,
    );
    expect(s).toEqual({
      block: 100,
      ts: 1_700_000_000,
      zeroForOne: true,
      amountSpecified: '5000000000000000000',
      sqrtPriceAfter: '123',
      tickAfter: -193_000,
    });
  });
  it('oneForZero when token1 delta is negative', () => {
    const s = toDatasetSwap(
      {
        ...base,
        args: { amount0: 10n ** 18n, amount1: -3_000_000_000n, sqrtPriceX96: 9n, tick: 5 },
      },
      1,
    );
    expect(s?.zeroForOne).toBe(false);
    expect(s?.amountSpecified).toBe('3000000000');
  });
  it('skips degenerate swaps', () => {
    expect(
      toDatasetSwap({ ...base, args: { amount0: 0n, amount1: 0n, sqrtPriceX96: 1n, tick: 0 } }, 1),
    ).toBeUndefined();
    expect(
      toDatasetSwap(
        { ...base, args: { amount0: -1n, amount1: -1n, sqrtPriceX96: 1n, tick: 0 } },
        1,
      ),
    ).toBeUndefined();
    expect(
      toDatasetSwap({ ...base, args: { amount0: -1n, amount1: 1n, sqrtPriceX96: 0n, tick: 0 } }, 1),
    ).toBeUndefined();
    expect(
      toDatasetSwap({ ...base, args: { amount0: 5n, amount1: 5n, sqrtPriceX96: 1n, tick: 0 } }, 1),
    ).toBeUndefined();
  });
  it('sorts logs by block then log index', () => {
    const l = [
      { blockNumber: 2n, logIndex: 1 },
      { blockNumber: 1n, logIndex: 5 },
      { blockNumber: 2n, logIndex: 0 },
    ];
    expect(sortLogs(l)).toEqual([
      { blockNumber: 1n, logIndex: 5 },
      { blockNumber: 2n, logIndex: 0 },
      { blockNumber: 2n, logIndex: 1 },
    ]);
  });
  it('fetches each unique block timestamp once', async () => {
    let calls = 0;
    const m = await fetchTimestamps(
      [1n, 2n, 2n, 3n, 1n],
      async (b) => {
        calls++;
        return b * 10n;
      },
      2,
    );
    expect(calls).toBe(3);
    expect(m.get(2n)).toBe(20);
    expect((await fetchTimestamps([], async () => 0n)).size).toBe(0);
    let flaky = 0;
    const m2 = await fetchTimestamps([7n], async () => {
      if (++flaky < 2) throw new Error('blip');
      return 70n;
    });
    expect(m2.get(7n)).toBe(70);
    await expect(
      fetchTimestamps([9n], async () => Promise.reject(new Error('down'))),
    ).rejects.toThrow('down');
  });
});

describe('dataset', () => {
  const poolId = '0x' + 'ab'.repeat(32);
  const mk = (n: number): Dataset => ({
    meta: {
      chain: 'unichain',
      poolId,
      fromBlock: 100,
      toBlock: 100 + n,
      tickSpacing: 10,
      fee: 500,
    },
    swaps: Array.from({ length: n }, (_, i) => ({
      block: 100 + i,
      ts: 1_700_000_000 + i,
      zeroForOne: i % 2 === 0,
      amountSpecified: String(1000 + i),
      sqrtPriceAfter: '79228162514264337593543950336',
      tickAfter: -190_000,
    })),
  });

  it('round-trips through serialize → JSON.parse → validate', () => {
    const ds = mk(50);
    const text = serializeDataset(ds);
    expect(JSON.parse(text)).toEqual(ds);
    const r = validateDataset(JSON.parse(text), { minSwaps: 50 });
    expect(r).toMatchObject({ ok: true, swaps: 50, blocks: 50 });
  });

  it('flags non-monotone blocks, zero amounts, out-of-range blocks and small datasets', () => {
    const ds = mk(5);
    ds.swaps[2]!.block = 99;
    ds.swaps[3]!.amountSpecified = '0';
    ds.swaps[4]!.ts = 1;
    ds.swaps[1]!.sqrtPriceAfter = '0';
    const r = validateDataset(ds, { minSwaps: 10 });
    expect(r.ok).toBe(false);
    const text = r.errors.join('\n');
    expect(text).toMatch(/block 99 < previous/);
    expect(text).toMatch(/zero amountSpecified/);
    expect(text).toMatch(/ts 1 < previous/);
    expect(text).toMatch(/zero sqrtPriceAfter/);
    expect(text).toMatch(/outside meta range/);
    expect(text).toMatch(/need ≥ 10/);
  });

  it('rejects malformed documents', () => {
    expect(validateDataset({}).ok).toBe(false);
    expect(validateDataset({ meta: {}, swaps: [] }).errors.length).toBeGreaterThan(0);
    const empty = validateDataset({ ...mk(0) });
    expect(empty).toMatchObject({ ok: true, swaps: 0, fromBlock: 0, toBlock: 0 });
  });
});

describe('chains', () => {
  it('resolves configs and env overrides', () => {
    expect(chainConfig('unichain').poolManager).toBe('0x1f98400000000000000000000000000000000004');
    process.env.BASE_MAINNET_RPC = 'http://example.invalid';
    expect(chainConfig('base').rpc).toBe('http://example.invalid');
    delete process.env.BASE_MAINNET_RPC;
    expect(() => chainConfig('nope')).toThrow();
  });
});
