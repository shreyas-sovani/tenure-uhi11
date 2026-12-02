'use client';

import { useQuery } from '@tanstack/react-query';
import { useChainId, usePublicClient } from 'wagmi';
import { tenureHookAbi } from '@/lib/abi';
import { anvilChain } from '@/lib/chains';
import { readLogsChunked } from '@/lib/read-logs';

export interface FeeEventRow {
  tx: string;
  blockNumber: bigint;
  r: bigint;
  hwm: bigint;
  feeShares: bigint;
}

export interface SlashEventRow {
  tx: string;
  blockNumber: bigint;
  burned: bigint;
}

type TenureAbiItem = (typeof tenureHookAbi)[number];
type TenureEventName = Extract<TenureAbiItem, { type: 'event' }>['name'];
type TenureEvent<Name extends string> = Extract<TenureAbiItem, { type: 'event'; name: Name }>;

function tenureEvent<Name extends TenureEventName>(name: Name): TenureEvent<Name> | undefined {
  const event = tenureHookAbi.find((item) => item.type === 'event' && item.name === name);
  if (!event || event.type !== 'event' || event.name !== name) return undefined;
  return event as TenureEvent<Name>;
}

const feeCrystallizedEvent = tenureEvent('FeeCrystallized');
const slashedEvent = tenureEvent('Slashed');

function numericStrategyId(strategyId: string): bigint | undefined {
  if (!/^\d+$/.test(strategyId)) return undefined;
  const id = BigInt(strategyId);
  return id > 0n ? id : undefined;
}

/**
 * Public RPCs reject `fromBlock: 'earliest'` and a genesis scan.
 * A positive deployment block is used as-is. Anvil may start at 0; every other chain skips the query.
 */
function resolveFromBlock(fromBlock: number | undefined, chainId: number): bigint | undefined {
  if (typeof fromBlock === 'number' && Number.isInteger(fromBlock) && fromBlock > 0) {
    return BigInt(fromBlock);
  }
  if (chainId === anvilChain.id) return 0n;
  return undefined;
}

function errorText(err: unknown): string {
  if (err instanceof Error && err.message) return err.message;
  return 'Could not read FeeCrystallized and Slashed.';
}

function sortByBlock<T extends { blockNumber: bigint }>(rows: T[]): T[] {
  return rows.sort((a, b) =>
    a.blockNumber < b.blockNumber ? -1 : a.blockNumber > b.blockNumber ? 1 : 0,
  );
}

export function useStrategyLedger(opts: {
  hook: `0x${string}` | undefined;
  strategyId: string;
  fromBlock?: number;
  enabled: boolean;
}): {
  loading: boolean;
  fees: FeeEventRow[];
  slashes: SlashEventRow[];
  error: string;
} {
  const chainId = useChainId();
  const client = usePublicClient({ chainId });
  const id = numericStrategyId(opts.strategyId);
  const fromBlock = resolveFromBlock(opts.fromBlock, chainId);
  const hook = opts.hook;
  const eventsReady = feeCrystallizedEvent !== undefined && slashedEvent !== undefined;
  const canRead =
    opts.enabled &&
    client !== undefined &&
    hook !== undefined &&
    id !== undefined &&
    fromBlock !== undefined &&
    eventsReady;

  const query = useQuery({
    queryKey: ['strategy-ledger', hook ?? null, opts.strategyId, opts.fromBlock ?? null, chainId],
    enabled: canRead,
    retry: false,
    queryFn: async (): Promise<{ fees: FeeEventRow[]; slashes: SlashEventRow[] }> => {
      if (
        !client ||
        !hook ||
        id === undefined ||
        fromBlock === undefined ||
        !feeCrystallizedEvent ||
        !slashedEvent
      ) {
        throw new Error('Fee log query is missing a client, hook, or event.');
      }
      const [feeLogs, slashLogs] = await Promise.all([
        readLogsChunked({
          chainId,
          chain: client.chain,
          client,
          fromBlock,
          read: (logClient, range) =>
            logClient.getLogs({
              address: hook,
              event: feeCrystallizedEvent,
              args: { id },
              fromBlock: range.fromBlock,
              toBlock: range.toBlock,
            }),
        }),
        readLogsChunked({
          chainId,
          chain: client.chain,
          client,
          fromBlock,
          read: (logClient, range) =>
            logClient.getLogs({
              address: hook,
              event: slashedEvent,
              args: { id },
              fromBlock: range.fromBlock,
              toBlock: range.toBlock,
            }),
        }),
      ]);
      const fees: FeeEventRow[] = [];
      for (const log of feeLogs) {
        if (log.blockNumber == null || log.transactionHash == null) continue;
        const r = log.args.R;
        const hwm = log.args.hwm;
        const feeShares = log.args.feeShares;
        if (r === undefined || hwm === undefined || feeShares === undefined) {
          throw new Error('FeeCrystallized log is missing R, hwm, or feeShares.');
        }
        fees.push({
          tx: log.transactionHash,
          blockNumber: log.blockNumber,
          r,
          hwm,
          feeShares,
        });
      }
      const slashes: SlashEventRow[] = [];
      for (const log of slashLogs) {
        if (log.blockNumber == null || log.transactionHash == null) continue;
        const burned = log.args.burned;
        if (burned === undefined) throw new Error('Slashed log is missing burned.');
        slashes.push({
          tx: log.transactionHash,
          blockNumber: log.blockNumber,
          burned,
        });
      }
      return { fees: sortByBlock(fees), slashes: sortByBlock(slashes) };
    },
  });

  if (query.isError) {
    return { loading: false, fees: [], slashes: [], error: errorText(query.error) };
  }
  const waitingForClient =
    opts.enabled &&
    eventsReady &&
    hook !== undefined &&
    id !== undefined &&
    fromBlock !== undefined &&
    client === undefined;
  return {
    loading: query.isLoading || waitingForClient,
    fees: query.data?.fees ?? [],
    slashes: query.data?.slashes ?? [],
    error: '',
  };
}
