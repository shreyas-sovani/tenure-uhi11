import { createPublicClient, http, type Chain, type PublicClient } from 'viem';
import { fetchChunked } from '../../agent/src/data/logs';

export interface LogRange {
  fromBlock: bigint;
  toBlock: bigint;
}

export interface LogSourcePlan {
  /** Set when this source is not the wallet's public client. */
  url?: string;
  /** Inclusive block count per eth_getLogs (`to - from + 1`). */
  chunk: bigint;
}

interface LogReadOptions {
  retries?: number;
  minChunk?: bigint;
  sleep?: (ms: number) => Promise<void>;
}

const PUBLICNODE_SEPOLIA = 'ethereum-sepolia-rpc.publicnode.com';
const TENDERLY_SEPOLIA = 'https://sepolia.gateway.tenderly.co';
const PANDA_SEPOLIA = 'https://rpc.sepolia.ethpandaops.io';
const BASE_ORG = 'sepolia.base.org';
const PUBLICNODE_BASE = 'https://base-sepolia-rpc.publicnode.com';
const TENDERLY_BASE = 'https://base-sepolia.gateway.tenderly.co';

/**
 * Public Sepolia rejects a deploy-to-head `eth_getLogs` (max 50,000 blocks) and
 * only serves about the last 10,000. Fee and slash logs are older than that.
 * These archive endpoints accept wider windows and still have that history.
 * `sepolia.base.org` rejects anything wider than 200 blocks; Base publicnode allows 50,000.
 */
export function logSourcePlans(chainId: number, configuredRpc?: string): LogSourcePlan[] {
  const configured = normalizeRpc(configuredRpc);
  if (chainId === 11155111) {
    const plans: LogSourcePlan[] = [
      { url: TENDERLY_SEPOLIA, chunk: 100_000n },
      { url: PANDA_SEPOLIA, chunk: 10_000n },
    ];
    if (
      configured &&
      hostOf(configured) !== PUBLICNODE_SEPOLIA &&
      !plans.some((p) => p.url === configured)
    ) {
      plans.unshift({ url: configured, chunk: 10_000n });
    }
    plans.push({ chunk: 10_000n });
    return plans;
  }
  if (chainId === 84532) {
    const plans: LogSourcePlan[] = [
      { url: PUBLICNODE_BASE, chunk: 50_000n },
      { url: TENDERLY_BASE, chunk: 50_000n },
    ];
    if (configured && hostOf(configured) !== BASE_ORG && !plans.some((p) => p.url === configured)) {
      plans.unshift({ url: configured, chunk: 50_000n });
    }
    plans.push({ chunk: 200n });
    return plans;
  }
  return [{ chunk: 100_000n }];
}

export function isPrunedHistory(err: unknown): boolean {
  const message = (err instanceof Error ? err.message : String(err)).toLowerCase();
  return message.includes('pruned') || message.includes('history unavailable');
}

export async function readLogsFromSources<T>(
  opts: {
    fromBlock: bigint;
    toBlock: bigint;
    sources: Array<{
      chunk: bigint;
      read: (range: LogRange) => Promise<readonly T[]>;
    }>;
  } & LogReadOptions,
): Promise<T[]> {
  if (opts.toBlock < opts.fromBlock) return [];
  let last: unknown;
  for (const source of opts.sources) {
    try {
      return await readOneSource(opts.fromBlock, opts.toBlock, source.chunk, source.read, opts);
    } catch (err) {
      last = err;
    }
  }
  throw last instanceof Error ? last : new Error(String(last ?? 'Could not read logs.'));
}

async function readOneSource<T>(
  fromBlock: bigint,
  toBlock: bigint,
  chunk: bigint,
  read: (range: LogRange) => Promise<readonly T[]>,
  opts: LogReadOptions,
): Promise<T[]> {
  const run = (start: bigint) =>
    fetchChunked(
      async (window) => [...(await read({ fromBlock: window.from, toBlock: window.to }))],
      start,
      toBlock,
      {
        chunk,
        concurrency: 4,
        retries: opts.retries ?? 2,
        minChunk: opts.minChunk ?? 1n,
        sleep: opts.sleep,
      },
    );
  try {
    return await run(fromBlock);
  } catch (err) {
    const recent = toBlock - chunk + 1n;
    if (!isPrunedHistory(err) || recent <= fromBlock) throw err;
    return await run(recent);
  }
}

export async function readLogsChunked<T>(
  opts: {
    chainId: number;
    chain: Chain | undefined;
    client: PublicClient;
    fromBlock: bigint;
    read: (client: PublicClient, range: LogRange) => Promise<readonly T[]>;
  } & LogReadOptions,
): Promise<T[]> {
  const head = await opts.client.getBlockNumber();
  const configured = opts.chain?.rpcUrls.default.http[0];
  const plans = logSourcePlans(opts.chainId, configured);
  return readLogsFromSources({
    fromBlock: opts.fromBlock,
    toBlock: head,
    retries: opts.retries,
    minChunk: opts.minChunk,
    sleep: opts.sleep,
    sources: plans.map((plan) => ({
      chunk: plan.chunk,
      read: (range: LogRange) => opts.read(clientFor(opts.chain, opts.client, plan.url), range),
    })),
  });
}

function clientFor(
  chain: Chain | undefined,
  fallback: PublicClient,
  url: string | undefined,
): PublicClient {
  if (!url) return fallback;
  if (chain) {
    return createPublicClient({
      chain,
      transport: http(url, { timeout: 20_000, retryCount: 1 }),
    });
  }
  return createPublicClient({
    transport: http(url, { timeout: 20_000, retryCount: 1 }),
  });
}

function normalizeRpc(url: string | undefined): string | undefined {
  if (!url) return undefined;
  return url.replace(/\/+$/, '');
}

function hostOf(url: string): string | undefined {
  try {
    return new URL(url).host;
  } catch {
    return undefined;
  }
}
