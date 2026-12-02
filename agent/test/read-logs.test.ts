import { describe, expect, it } from 'vitest';
import { isPrunedHistory, logSourcePlans, readLogsFromSources } from '../../web/lib/read-logs';

const noSleep = async () => {};

describe('strategy log sources', () => {
  it('does not ask Ethereum Sepolia publicnode for the full history first', () => {
    const plans = logSourcePlans(11155111, 'https://ethereum-sepolia-rpc.publicnode.com/');
    expect(plans.map((plan) => plan.url ?? 'wallet')).toEqual([
      'https://sepolia.gateway.tenderly.co',
      'https://rpc.sepolia.ethpandaops.io',
      'wallet',
    ]);
    expect(plans[0]?.chunk).toBe(100_000n);
    expect(plans[1]?.chunk).toBe(10_000n);
    expect(plans[2]?.chunk).toBe(10_000n);
  });

  it('prefers a configured archive RPC, then the known Sepolia archives', () => {
    const plans = logSourcePlans(11155111, 'https://eth-sepolia.example/v2/key');
    expect(plans[0]).toEqual({ url: 'https://eth-sepolia.example/v2/key', chunk: 10_000n });
    expect(plans[1]?.url).toBe('https://sepolia.gateway.tenderly.co');
  });

  it('keeps Base Sepolia under the 200-block public RPC and the 50,000-block archive window', () => {
    const plans = logSourcePlans(84532, 'https://sepolia.base.org');
    expect(plans).toEqual([
      { url: 'https://base-sepolia-rpc.publicnode.com', chunk: 50_000n },
      { url: 'https://base-sepolia.gateway.tenderly.co', chunk: 50_000n },
      { chunk: 200n },
    ]);
  });

  it('uses the wallet client in one window on anvil', () => {
    expect(logSourcePlans(31337, 'http://127.0.0.1:8545')).toEqual([{ chunk: 100_000n }]);
  });

  it('recognises a pruned-history error', () => {
    expect(isPrunedHistory(new Error('pruned history unavailable'))).toBe(true);
    expect(isPrunedHistory(new Error('exceed maximum block range: 50000'))).toBe(false);
  });

  it('splits a window the RPC rejects for range and still returns every block', async () => {
    const rows = await readLogsFromSources({
      fromBlock: 0n,
      toBlock: 20n,
      retries: 0,
      minChunk: 1n,
      sleep: noSleep,
      sources: [
        {
          chunk: 50n,
          read: async (range) => {
            if (range.toBlock - range.fromBlock > 5n) {
              throw new Error('exceed maximum block range: 50000');
            }
            const out: bigint[] = [];
            for (let block = range.fromBlock; block <= range.toBlock; block++) out.push(block);
            return out;
          },
        },
      ],
    });
    expect(rows).toEqual([...Array(21).keys()].map((block) => BigInt(block)));
  });

  it('keeps the recent window when older history is pruned', async () => {
    const rows = await readLogsFromSources({
      fromBlock: 0n,
      toBlock: 25n,
      retries: 0,
      sleep: noSleep,
      sources: [
        {
          chunk: 10n,
          read: async (range) => {
            if (range.fromBlock < 15n) throw new Error('pruned history unavailable');
            return [range.fromBlock, range.toBlock];
          },
        },
      ],
    });
    expect(rows).toEqual([16n, 25n]);
  });

  it('tries the next source when the first endpoint fails', async () => {
    const rows = await readLogsFromSources({
      fromBlock: 0n,
      toBlock: 5n,
      retries: 0,
      sleep: noSleep,
      sources: [
        {
          chunk: 10n,
          read: async () => {
            throw new Error('network down');
          },
        },
        {
          chunk: 10n,
          read: async () => [7n],
        },
      ],
    });
    expect(rows).toEqual([7n]);
  });

  it('returns no rows when the head is still before deployment', async () => {
    const rows = await readLogsFromSources({
      fromBlock: 10n,
      toBlock: 9n,
      sources: [{ chunk: 10n, read: async () => [1n] }],
    });
    expect(rows).toEqual([]);
  });

  it('throws the last endpoint error when every source fails', async () => {
    await expect(
      readLogsFromSources({
        fromBlock: 0n,
        toBlock: 1n,
        retries: 0,
        sleep: noSleep,
        sources: [
          {
            chunk: 10n,
            read: async () => {
              throw new Error('first');
            },
          },
          {
            chunk: 10n,
            read: async () => {
              throw new Error('second');
            },
          },
        ],
      }),
    ).rejects.toThrow('second');
  });
});
