'use client';

import { useReadContract } from 'wagmi';
import { tenureHookAbi } from '@/lib/abi';
import { useTenure } from '@/lib/useTenure';
import {
  mockLeague,
  mockPools,
  mockStrategies,
  type PoolView,
  type StrategyView,
} from '@/lib/world';

export function useWorld() {
  const tenure = useTenure();
  const ids = useReadContract({
    address: tenure.hook,
    abi: tenureHookAbi,
    functionName: 'getPoolIds',
    query: { enabled: tenure.ready, retry: false },
  });
  const chainIds = ids.data ?? [];
  let banner: string | undefined;
  if (tenure.mock)
    banner = 'Mock mode is on (NEXT_PUBLIC_MOCK=1). Numbers are the demo book, not a chain.';
  else if (!tenure.ready) banner = 'No deployment for this chain. Showing the demo book.';
  else if (ids.isError) {
    banner =
      'The hook reverted on getPoolIds. Behaviour lands with S1 — showing the demo book so the UI is not blocked.';
  } else if (ids.isSuccess && chainIds.length === 0) {
    banner = 'This chain has no Tenure pools yet. Showing the demo book.';
  }
  return {
    banner,
    liveIds: tenure.ready && ids.isSuccess ? chainIds : [],
    pools: mockPools(),
    strategies: (poolId: PoolView['id']) => mockStrategies(poolId),
    league: mockLeague,
    loading: tenure.ready && ids.isLoading,
  };
}

export function strategiesFor(pool: PoolView): StrategyView[] {
  return mockStrategies(pool.id);
}
