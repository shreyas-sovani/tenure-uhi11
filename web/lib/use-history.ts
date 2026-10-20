'use client';

import { useReadContract } from 'wagmi';
import { wadToNumber } from '@agent/chain/view';
import { tenureHookAbi } from '@/lib/abi';
import { observationFromChain, type ChainObservation } from '@/lib/chain-view';
import { useTenure } from '@/lib/useTenure';
import type { ObsView } from '@/lib/world';

const WINDOW = 512n;
const ZERO = '0x0000000000000000000000000000000000000000' as const;

export interface LiveHistory {
  loading: boolean;
  history: ObsView[];
  ladder?: {
    n: number;
    nRequired: number;
    evidence: number;
    evidenceRequired: number;
    maxDdBps: number;
    ddLimitBps: number;
    killDdBps: number;
    consBps: number;
    consRequiredBps: number;
    eligible: boolean;
  };
}

export function useLiveHistory(
  strategyId: string,
  enabled: boolean,
  quoteDecimals: number,
): LiveHistory {
  const tenure = useTenure();
  const hook = tenure.hook ?? ZERO;
  const id = /^\d+$/.test(strategyId) ? BigInt(strategyId) : 0n;
  const ready = enabled && tenure.hook !== undefined && id > 0n;
  const length = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'historyLength',
    args: [id],
    query: { enabled: ready },
  });
  const n = length.data ?? 0n;
  const from = n > WINDOW ? n - WINDOW : 0n;
  const count = n > from ? n - from : 0n;
  const rows = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'getHistory',
    args: [id, from, count],
    query: { enabled: ready && length.isSuccess && count > 0n },
  });
  const ladder = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'getLadderProgress',
    args: [id],
    query: { enabled: ready },
  });
  const history =
    rows.data?.map((row) => observationFromChain(row as ChainObservation, quoteDecimals)) ?? [];
  const progress = ladder.data;
  return {
    loading: ready && (length.isLoading || (count > 0n && rows.isLoading) || ladder.isLoading),
    history,
    ladder: progress
      ? {
          n: Number(progress.n),
          nRequired: Number(progress.nRequired),
          evidence: wadToNumber(progress.t),
          evidenceRequired: wadToNumber(progress.tRequired),
          maxDdBps: Number(progress.maxDDBps),
          ddLimitBps: Number(progress.ddLimitBps),
          killDdBps: Number(progress.killDDBps),
          consBps: Number(progress.consBps),
          consRequiredBps: Number(progress.consRequiredBps),
          eligible: progress.eligible,
        }
      : undefined,
  };
}
