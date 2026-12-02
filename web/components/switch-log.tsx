'use client';

import { useQuery } from '@tanstack/react-query';
import { useChainId, usePublicClient } from 'wagmi';
import { tenureHookAbi } from '@/lib/abi';
import { anvilChain } from '@/lib/chains';
import { shortAddr } from '@/lib/format';
import { readLogsChunked } from '@/lib/read-logs';
import { useTenure } from '@/lib/useTenure';

interface SwitchRow {
  tx: string;
  logIndex: number;
  blockNumber: bigint;
  from: bigint;
  to: bigint;
  who: string;
  shares: bigint;
}

type TenureAbiItem = (typeof tenureHookAbi)[number];
type TenureEventName = Extract<TenureAbiItem, { type: 'event' }>['name'];
type TenureEvent<Name extends string> = Extract<TenureAbiItem, { type: 'event'; name: Name }>;

function tenureEvent<Name extends TenureEventName>(name: Name): TenureEvent<Name> | undefined {
  const event = tenureHookAbi.find((item) => item.type === 'event' && item.name === name);
  if (!event || event.type !== 'event' || event.name !== name) return undefined;
  return event as TenureEvent<Name>;
}

const switchedEvent = tenureEvent('Switched');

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
  return 'Could not read Switched.';
}

function sortByBlock<T extends { blockNumber: bigint; logIndex: number }>(rows: T[]): T[] {
  return rows.sort((a, b) => {
    if (a.blockNumber < b.blockNumber) return -1;
    if (a.blockNumber > b.blockNumber) return 1;
    return a.logIndex - b.logIndex;
  });
}

function useSwitchLog(opts: {
  hook: `0x${string}` | undefined;
  strategyId: string;
  fromBlock?: number;
  enabled: boolean;
}): {
  loading: boolean;
  rows: SwitchRow[];
  error: string;
} {
  const chainId = useChainId();
  const client = usePublicClient({ chainId });
  const id = numericStrategyId(opts.strategyId);
  const fromBlock = resolveFromBlock(opts.fromBlock, chainId);
  const hook = opts.hook;
  const eventReady = switchedEvent !== undefined;
  const canRead =
    opts.enabled &&
    client !== undefined &&
    hook !== undefined &&
    id !== undefined &&
    fromBlock !== undefined &&
    eventReady;

  const query = useQuery({
    queryKey: ['strategy-switches', hook ?? null, opts.strategyId, opts.fromBlock ?? null, chainId],
    enabled: canRead,
    retry: false,
    queryFn: async (): Promise<SwitchRow[]> => {
      if (!client || !hook || id === undefined || fromBlock === undefined || !switchedEvent) {
        throw new Error('Switch log query is missing a client, hook, or event.');
      }
      const [fromLogs, toLogs] = await Promise.all([
        readLogsChunked({
          chainId,
          chain: client.chain,
          client,
          fromBlock,
          read: (logClient, range) =>
            logClient.getLogs({
              address: hook,
              event: switchedEvent,
              args: { from: id },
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
              event: switchedEvent,
              args: { to: id },
              fromBlock: range.fromBlock,
              toBlock: range.toBlock,
            }),
        }),
      ]);
      const rows: SwitchRow[] = [];
      const seen = new Set<string>();
      for (const log of [...fromLogs, ...toLogs]) {
        if (log.blockNumber == null || log.transactionHash == null || log.logIndex == null) {
          continue;
        }
        const key = `${log.transactionHash}:${log.logIndex}`;
        if (seen.has(key)) continue;
        const fromId = log.args.from;
        const toId = log.args.to;
        const who = log.args.who;
        const shares = log.args.shares;
        if (
          fromId === undefined ||
          toId === undefined ||
          who === undefined ||
          shares === undefined
        ) {
          throw new Error('Switched log is missing from, to, who, or shares.');
        }
        seen.add(key);
        rows.push({
          tx: log.transactionHash,
          logIndex: log.logIndex,
          blockNumber: log.blockNumber,
          from: fromId,
          to: toId,
          who,
          shares,
        });
      }
      return sortByBlock(rows);
    },
  });

  if (query.isError) {
    return { loading: false, rows: [], error: errorText(query.error) };
  }
  const waitingForClient =
    opts.enabled &&
    eventReady &&
    hook !== undefined &&
    id !== undefined &&
    fromBlock !== undefined &&
    client === undefined;
  return {
    loading: query.isLoading || waitingForClient,
    rows: query.data ?? [],
    error: '',
  };
}

export function SwitchLog({ strategyId, enabled }: { strategyId: string; enabled: boolean }) {
  const tenure = useTenure();
  const switches = useSwitchLog({
    hook: tenure.hook,
    strategyId,
    fromBlock: tenure.deployment?.blockDeployed,
    enabled,
  });
  return <SwitchLogView loading={switches.loading} error={switches.error} rows={switches.rows} />;
}

function SwitchLogView({
  loading,
  error,
  rows,
}: {
  loading: boolean;
  error: string;
  rows: SwitchRow[];
}) {
  return (
    <section className="rounded-md border border-line bg-panel p-4 text-sm">
      <h2 className="font-semibold">Switches</h2>
      {loading ? (
        <p className="mt-2 text-muted" role="status">
          Reading Switched.
        </p>
      ) : error ? (
        <p className="mt-2 break-words text-loss" role="alert">
          {error}
        </p>
      ) : rows.length === 0 ? (
        <p className="mt-2 text-muted">No switches in this window.</p>
      ) : (
        <ul className="mt-3 divide-y divide-line">
          {rows.map((row) => (
            <li key={`${row.tx}-${row.logIndex}`} className="num py-2.5 first:pt-0">
              Block {row.blockNumber.toString()}: {row.shares.toString()} shares from{' '}
              {row.from.toString()} to {row.to.toString()} for {shortAddr(row.who)}
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
