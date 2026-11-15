'use client';

import { useReadContract } from 'wagmi';
import type { Hex } from 'viem';
import { unitsToNumber } from '@agent/chain/view';
import { tenureHookAbi } from '@/lib/abi';
import { useTenure } from '@/lib/useTenure';

const ZERO = '0x0000000000000000000000000000000000000000';
const ZERO_POOL = `0x${'00'.repeat(32)}` as Hex;

export interface LiveLeague {
  loading: boolean;
  /** True once `LEAGUE` is a non-zero address and `getLeague` returned. */
  open: boolean;
  /** True once `LEAGUE` is a non-zero address, even if the view read failed. */
  linked: boolean;
  error: string;
  nav: number;
  totalShares: bigint;
  lastRebalanceEpoch: number;
  weights: Array<{ id: string; bps: number }>;
}

const closed: LiveLeague = {
  loading: false,
  open: false,
  linked: false,
  error: '',
  nav: 0,
  totalShares: 0n,
  lastRebalanceEpoch: 0,
  weights: [],
};

export function useLiveLeague(
  poolId: Hex | undefined,
  enabled: boolean,
  quoteDecimals: number,
): LiveLeague {
  const tenure = useTenure();
  const hook = tenure.hook;
  const ready = enabled && hook !== undefined && poolId !== undefined;
  const moduleAddr = useReadContract({
    address: hook ?? ZERO,
    abi: tenureHookAbi,
    functionName: 'LEAGUE',
    query: { enabled: ready, retry: false },
  });
  const linked =
    moduleAddr.isSuccess && moduleAddr.data !== undefined && moduleAddr.data.toLowerCase() !== ZERO;
  const league = useReadContract({
    address: hook ?? ZERO,
    abi: tenureHookAbi,
    functionName: 'getLeague',
    args: [poolId ?? ZERO_POOL],
    query: { enabled: ready && linked, retry: false },
  });

  if (!ready) return closed;
  if (moduleAddr.isLoading || moduleAddr.isPending) return { ...closed, loading: true };
  if (!linked) return closed;
  if (league.isLoading || league.isPending) return { ...closed, loading: true, linked: true };
  if (league.isError) {
    return {
      ...closed,
      linked: true,
      error: league.error instanceof Error ? league.error.message : 'getLeague reverted',
    };
  }
  if (!league.data) return { ...closed, linked: true };
  const weights = league.data.ids.map((id, i) => ({
    id: id.toString(),
    bps: Number(league.data.weightsBps[i] ?? 0),
  }));
  return {
    loading: false,
    open: true,
    linked: true,
    error: '',
    nav: unitsToNumber(league.data.nav, quoteDecimals),
    totalShares: league.data.totalShares,
    lastRebalanceEpoch: Number(league.data.lastRebalanceEpoch),
    weights,
  };
}
