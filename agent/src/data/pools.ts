import { pad, zeroAddress, type Address, type PublicClient } from 'viem';
import type { DataChainConfig } from './chains';
import { INITIALIZE_EVENT, SWAP_EVENT } from './events';
import { fetchChunked } from './logs';

export interface FoundPool {
  poolId: string;
  currency0: Address;
  currency1: Address;
  fee: number;
  tickSpacing: number;
  hooks: Address;
  initBlock: number;
  initTick: number;
}

/** ETH(native)/USDC pools created through Initialize in [from, to]. */
export async function findEthUsdcPools(
  client: PublicClient,
  cfg: DataChainConfig,
  from: bigint,
  to: bigint,
  opts: { concurrency?: number; onProgress?: (done: bigint) => void } = {},
): Promise<FoundPool[]> {
  const logs = await fetchChunked(
    async (w) =>
      client.getLogs({
        address: cfg.poolManager,
        event: INITIALIZE_EVENT,
        args: { currency0: zeroAddress, currency1: cfg.usdc },
        fromBlock: w.from,
        toBlock: w.to,
      }),
    from,
    to,
    {
      chunk: cfg.maxLogRange,
      concurrency: opts.concurrency ?? 8,
      onWindow: (w) => opts.onProgress?.(w.to),
    },
  );
  return logs.map((l) => ({
    poolId: l.args.id as string,
    currency0: l.args.currency0 as Address,
    currency1: l.args.currency1 as Address,
    fee: Number(l.args.fee),
    tickSpacing: Number(l.args.tickSpacing),
    hooks: l.args.hooks as Address,
    initBlock: Number(l.blockNumber),
    initTick: Number(l.args.tick),
  }));
}

/** Swap counts per pool id over a (≤ chunk) window — used to rank candidate pools by activity. */
export async function countSwaps(
  client: PublicClient,
  cfg: DataChainConfig,
  poolId: `0x${string}`,
  from: bigint,
  to: bigint,
): Promise<number> {
  const logs = await fetchChunked(
    async (w) =>
      client.getLogs({
        address: cfg.poolManager,
        event: SWAP_EVENT,
        args: { id: poolId },
        fromBlock: w.from,
        toBlock: w.to,
      }),
    from,
    to,
    { chunk: cfg.maxLogRange, concurrency: 4 },
  );
  return logs.length;
}

export const padAddress = (a: Address): `0x${string}` => pad(a, { size: 32 });
