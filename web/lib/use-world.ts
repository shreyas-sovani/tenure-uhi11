'use client';

import { useReadContract, useReadContracts } from 'wagmi';
import type { Address, Hex } from 'viem';
import { tenureHookAbi } from '@/lib/abi';
import { wadToNumber } from '@agent/chain/view';
import {
  poolFromChain,
  quoteDecimalsOf,
  strategyFromChain,
  type ChainPoolConfig,
  type ChainStrategy,
  type ChainToken,
} from '@/lib/chain-view';
import { useTenure } from '@/lib/useTenure';
import {
  mockLeague,
  mockPools,
  mockStrategies,
  type LeagueView,
  type PoolView,
  type StrategyView,
} from '@/lib/world';

const ZERO = '0x0000000000000000000000000000000000000000' as Address;

type ReadRow = { status: string; result?: unknown };

function ok<T>(row: ReadRow | undefined): T | undefined {
  if (!row || row.status !== 'success') return undefined;
  return row.result as T;
}

function tokenOf(address: Address, weth: Address, usdc: Address): ChainToken {
  const a = address.toLowerCase();
  if (a === weth.toLowerCase()) return { symbol: 'WETH', decimals: 18, address };
  if (a === usdc.toLowerCase()) return { symbol: 'USDC', decimals: 6, address };
  return { symbol: `${address.slice(0, 6)}…${address.slice(-4)}`, decimals: 18, address };
}

export interface World {
  banner?: string;
  live: boolean;
  loading: boolean;
  pools: PoolView[];
  strategies: (poolId: Hex) => StrategyView[];
  league: (poolId: Hex) => LeagueView;
  strategyById: (id: string) => StrategyView | undefined;
  /** Last league epoch from getPool, when the pool was read from the chain. */
  leagueEpoch: (poolId: Hex) => number | undefined;
}

export function useWorld(): World {
  const tenure = useTenure();
  const hook = tenure.hook ?? ZERO;
  const ids = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'getPoolIds',
    query: { enabled: tenure.ready && tenure.hook !== undefined, retry: false },
  });
  const chainIds = tenure.ready && ids.isSuccess ? (ids.data ?? []) : [];

  const poolReads = useReadContracts({
    contracts: chainIds.flatMap((id) => [
      { address: hook, abi: tenureHookAbi, functionName: 'getPool', args: [id] },
      { address: hook, abi: tenureHookAbi, functionName: 'getValuation', args: [id] },
      { address: hook, abi: tenureHookAbi, functionName: 'getVolatility', args: [id] },
      { address: hook, abi: tenureHookAbi, functionName: 'getPoolStrategies', args: [id] },
    ]),
    query: { enabled: tenure.ready && chainIds.length > 0, retry: false },
  });

  const parsed = parsePools(chainIds, poolReads.data as ReadRow[] | undefined, tenure.deployment);
  const stratReads = useReadContracts({
    contracts: parsed.strategyIds.flatMap((id) => [
      { address: hook, abi: tenureHookAbi, functionName: 'getStrategy', args: [id] },
      { address: hook, abi: tenureHookAbi, functionName: 'getStrategyNAV', args: [id] },
    ]),
    query: { enabled: tenure.ready && parsed.strategyIds.length > 0, retry: false },
  });
  const strategies = parseStrategies(
    parsed.strategyIds,
    parsed.pools,
    parsed.defaults,
    stratReads.data as ReadRow[] | undefined,
  );

  const loading =
    tenure.ready &&
    (ids.isLoading ||
      (chainIds.length > 0 && poolReads.isLoading) ||
      (parsed.strategyIds.length > 0 && stratReads.isLoading));

  let banner: string | undefined;
  if (tenure.mock) {
    banner = 'Mock mode is on (NEXT_PUBLIC_MOCK=1). Numbers are the demo book, not a chain.';
  } else if (!tenure.ready) {
    banner = 'No deployment for this chain. Showing the demo book.';
  } else if (ids.isError) {
    banner = 'getPoolIds reverted. Showing the demo book.';
  } else if (loading) {
    banner = 'Reading getPool from this chain.';
  } else if (ids.isSuccess && chainIds.length === 0) {
    banner = 'This chain has no Tenure pools yet. Showing the demo book.';
  } else if (parsed.pools.length === 0 && chainIds.length > 0) {
    banner = 'getPool did not return a pool. Showing the demo book.';
  }

  const live = !loading && parsed.pools.length > 0;
  const pools = live ? parsed.pools : loading ? [] : mockPools();
  const byPool = new Map<string, StrategyView[]>();
  for (const s of strategies) {
    const key = s.poolId.toLowerCase();
    const list = byPool.get(key) ?? [];
    list.push(s);
    byPool.set(key, list);
  }

  return {
    banner,
    live,
    loading,
    pools,
    strategies: (poolId) =>
      live ? (byPool.get(poolId.toLowerCase()) ?? []) : mockStrategies(poolId),
    league: (poolId) => {
      if (!live) return mockLeague(poolId);
      return {
        nav: 0,
        totalShares: 0,
        lastRebalanceEpoch: parsed.leagueEpoch.get(poolId.toLowerCase()) ?? 0,
        weights: [],
      };
    },
    strategyById: (id) => (live ? strategies.find((s) => s.id === id) : undefined),
    leagueEpoch: (poolId) => parsed.leagueEpoch.get(poolId.toLowerCase()),
  };
}

function parsePools(
  ids: readonly Hex[],
  rows: ReadRow[] | undefined,
  deployment: { weth: Address; usdc: Address } | undefined,
): {
  pools: PoolView[];
  strategyIds: bigint[];
  defaults: Map<string, bigint>;
  leagueEpoch: Map<string, number>;
} {
  const pools: PoolView[] = [];
  const strategyIds: bigint[] = [];
  const defaults = new Map<string, bigint>();
  const leagueEpoch = new Map<string, number>();
  if (!rows || !deployment) return { pools, strategyIds, defaults, leagueEpoch };
  for (let i = 0; i < ids.length; i++) {
    const id = ids[i]!;
    const config = ok<ChainPoolConfig>(rows[i * 4]);
    const valuation = ok<readonly [bigint | number, bigint]>(rows[i * 4 + 1]);
    const sigma = ok<bigint | number>(rows[i * 4 + 2]);
    const sids = ok<readonly bigint[]>(rows[i * 4 + 3]);
    if (!config || !valuation) continue;
    const token0 = tokenOf(config.key.currency0, deployment.weth, deployment.usdc);
    const token1 = tokenOf(config.key.currency1, deployment.weth, deployment.usdc);
    const pool = poolFromChain(
      id,
      config,
      Number(valuation[0]),
      sigma === undefined ? 0 : wadToNumber(typeof sigma === 'bigint' ? sigma : BigInt(sigma)),
      token0,
      token1,
    );
    pools.push(pool);
    defaults.set(id.toLowerCase(), BigInt(config.defaultStrategyId));
    leagueEpoch.set(id.toLowerCase(), Number(config.lastLeagueEpoch));
    if (sids) for (const sid of sids) strategyIds.push(sid);
  }
  return { pools, strategyIds, defaults, leagueEpoch };
}

function parseStrategies(
  ids: bigint[],
  pools: PoolView[],
  defaults: Map<string, bigint>,
  rows: ReadRow[] | undefined,
): StrategyView[] {
  if (!rows) return [];
  const byId = new Map(pools.map((p) => [p.id.toLowerCase(), p]));
  const out: StrategyView[] = [];
  for (let i = 0; i < ids.length; i++) {
    const id = ids[i]!;
    const raw = ok<ChainStrategy>(rows[i * 2]);
    const nav = ok<readonly [bigint, bigint, bigint, bigint]>(rows[i * 2 + 1]);
    if (!raw) continue;
    const pool = byId.get(raw.pool.toLowerCase());
    if (!pool) continue;
    out.push(
      strategyFromChain(
        id,
        raw,
        nav?.[0] ?? 0n,
        quoteDecimalsOf(pool),
        pool.ladder,
        defaults.get(raw.pool.toLowerCase()) ?? -1n,
      ),
    );
  }
  return out;
}
