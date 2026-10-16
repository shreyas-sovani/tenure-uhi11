import fs from 'node:fs';
import path from 'node:path';
import type { Command } from 'commander';
import { dataDir, repoRoot } from '../paths';
import { makeLogger } from '../log';
import { chainConfig } from '../data/chains';
import { makeClient } from '../data/client';
import { serializeDataset, validateDataset, type Dataset } from '../data/dataset';
import { SWAP_EVENT } from '../data/events';
import { fetchBackwards, fetchChunked } from '../data/logs';
import { countSwaps, findEthUsdcPools } from '../data/pools';
import { fetchTimestamps, sortLogs, toDatasetSwap } from '../data/swaps';

const big = (v: string): bigint => BigInt(v);

interface PoolsRegistry {
  [key: string]: {
    chain: string;
    poolId: string;
    fee: number;
    tickSpacing: number;
    initBlock: number;
  };
}

function poolsFile(): string {
  return path.join(dataDir(), 'pools.json');
}

function readPools(): PoolsRegistry {
  try {
    return JSON.parse(fs.readFileSync(poolsFile(), 'utf8')) as PoolsRegistry;
  } catch {
    return {};
  }
}

export function registerDataCommands(program: Command): void {
  program
    .command('find-pool')
    .description(
      'Find native-ETH/USDC v4 pools via Initialize events and rank them by recent swap count',
    )
    .requiredOption('--chain <chain>', 'unichain | base')
    .option('--from <block>', 'first block to scan (default: chain v4 launch)')
    .option('--to <block>', 'last block to scan (default: --from + 3,000,000)')
    .option(
      '--activity-blocks <n>',
      'window (blocks, ending at head) used to rank by activity',
      '20000',
    )
    .option('--chunk <blocks>', 'getLogs window size (default: chain preset)')
    .option('--save', 'write the result into data/pools.json')
    .action(
      async (o: {
        chain: string;
        from?: string;
        to?: string;
        activityBlocks: string;
        chunk?: string;
        save?: boolean;
      }) => {
        const log = makeLogger('find-pool');
        const cfg = chainConfig(o.chain);
        if (o.chunk) cfg.maxLogRange = big(o.chunk);
        const client = makeClient(cfg.rpc);
        const head = await client.getBlockNumber();
        const from = o.from ? big(o.from) : cfg.scanFrom;
        const to = o.to ? big(o.to) : from + 3_000_000n < head ? from + 3_000_000n : head;
        log.info(
          { chain: cfg.name, from: String(from), to: String(to) },
          'scanning Initialize events',
        );
        let last = 0n;
        const pools = await findEthUsdcPools(client, cfg, from, to, {
          onProgress: (b) => {
            if (b - last >= 500_000n) {
              last = b;
              log.info({ scanned: String(b) }, 'progress');
            }
          },
        });
        const win = big(o.activityBlocks);
        const ranked = [];
        for (const p of pools) {
          const swaps = await countSwaps(client, cfg, p.poolId as `0x${string}`, head - win, head);
          ranked.push({ ...p, recentSwaps: swaps, window: Number(win) });
        }
        ranked.sort((a, b) => b.recentSwaps - a.recentSwaps);
        console.log(JSON.stringify(ranked, null, 2));
        if (o.save) {
          const reg = readPools();
          for (const p of ranked) {
            reg[`${cfg.name}:${p.poolId}`] = {
              chain: cfg.name,
              poolId: p.poolId,
              fee: p.fee,
              tickSpacing: p.tickSpacing,
              initBlock: p.initBlock,
            };
          }
          fs.mkdirSync(dataDir(), { recursive: true });
          fs.writeFileSync(poolsFile(), JSON.stringify(reg, null, 2) + '\n');
          log.info({ file: path.relative(repoRoot(), poolsFile()) }, 'saved');
        }
      },
    );

  program
    .command('fetch-swaps')
    .description('Download v4 Swap logs for one pool into data/<name>.json')
    .requiredOption('--chain <chain>', 'unichain | base')
    .requiredOption('--pool <poolId>', 'v4 pool id (bytes32)')
    .requiredOption('--out <file>', 'output file, e.g. data/unichain_ethusdc_<from>_<to>.json')
    .option('--from <block>', 'first block (omit with --count to scan backwards from --to)')
    .option('--to <block>', 'last block (default: head − 10)')
    .option('--count <n>', 'when --from is omitted: collect at least this many swaps', '20000')
    .option('--tick-spacing <n>', 'pool tick spacing (default: from data/pools.json)')
    .option('--fee <n>', 'pool fee (default: from data/pools.json)')
    .option('--concurrency <n>', 'parallel getLogs requests', '6')
    .option('--chunk <blocks>', 'getLogs window size (default: chain preset)')
    .action(
      async (o: {
        chain: string;
        pool: string;
        out: string;
        from?: string;
        to?: string;
        count: string;
        tickSpacing?: string;
        fee?: string;
        concurrency: string;
        chunk?: string;
      }) => {
        const log = makeLogger('fetch-swaps');
        const cfg = chainConfig(o.chain);
        if (o.chunk) cfg.maxLogRange = big(o.chunk);
        const client = makeClient(cfg.rpc);
        const poolId = o.pool as `0x${string}`;
        const reg = readPools()[`${cfg.name}:${poolId}`];
        const tickSpacing = o.tickSpacing ? Number(o.tickSpacing) : reg?.tickSpacing;
        const fee = o.fee ? Number(o.fee) : reg?.fee;
        if (tickSpacing === undefined || fee === undefined) {
          throw new Error(
            'unknown tickSpacing/fee: pass --tick-spacing/--fee or run `find-pool --save` first',
          );
        }
        const head = await client.getBlockNumber();
        const to = o.to ? big(o.to) : head - 10n;
        const concurrency = Number(o.concurrency);
        let progress = 0;
        const fetcher = (w: { from: bigint; to: bigint }) =>
          client.getLogs({
            address: cfg.poolManager,
            event: SWAP_EVENT,
            args: { id: poolId },
            fromBlock: w.from,
            toBlock: w.to,
          });
        const copts = {
          chunk: cfg.maxLogRange,
          concurrency,
          onWindow: (_w: unknown, n: number) => {
            progress += n;
            if (progress % 5000 < n) log.info({ swaps: progress }, 'fetched');
          },
        };

        let logs;
        let fromBlock: bigint;
        if (o.from) {
          fromBlock = big(o.from);
          logs = await fetchChunked(fetcher, fromBlock, to, copts);
        } else {
          const target = Number(o.count);
          const floor = reg ? BigInt(reg.initBlock) : cfg.scanFrom;
          const r = await fetchBackwards(fetcher, to, floor, target, copts);
          fromBlock = r.fromBlock;
          logs = r.items.length > target ? r.items.slice(r.items.length - target) : r.items;
          if (r.items.length > target) fromBlock = r.items[r.items.length - target]!.blockNumber;
        }
        const sorted = sortLogs(logs);
        log.info({ swaps: sorted.length }, 'resolving block timestamps');
        const blocks = sorted.map((l) => l.blockNumber);
        const tsMap = await fetchTimestamps(
          blocks,
          async (b) => (await client.getBlock({ blockNumber: b })).timestamp,
          24,
        );
        const swaps = sorted.flatMap((l) => {
          const s = toDatasetSwap(
            {
              blockNumber: l.blockNumber,
              logIndex: l.logIndex,
              args: {
                amount0: l.args.amount0 as bigint,
                amount1: l.args.amount1 as bigint,
                sqrtPriceX96: l.args.sqrtPriceX96 as bigint,
                tick: Number(l.args.tick),
              },
            },
            tsMap.get(l.blockNumber) ?? 0,
          );
          return s ? [s] : [];
        });
        const ds: Dataset = {
          meta: {
            chain: cfg.name,
            poolId,
            fromBlock: Number(fromBlock),
            toBlock: Number(to),
            tickSpacing,
            fee,
          },
          swaps,
        };
        const check = validateDataset(ds);
        if (!check.ok) throw new Error(`dataset invalid: ${check.errors.join('; ')}`);
        const out = path.resolve(
          process.cwd(),
          o.out.startsWith('data/') ? path.join(repoRoot(), o.out) : o.out,
        );
        fs.mkdirSync(path.dirname(out), { recursive: true });
        fs.writeFileSync(out, serializeDataset(ds));
        log.info(
          {
            out: path.relative(repoRoot(), out),
            swaps: swaps.length,
            from: ds.meta.fromBlock,
            to: ds.meta.toBlock,
          },
          'dataset written',
        );
      },
    );

  program
    .command('validate-data')
    .description('Validate swap datasets (monotone blocks/ts, non-zero amounts, minimum size)')
    .argument('[files...]', 'dataset files (default: data/*_*.json)')
    .option('--min-swaps <n>', 'minimum number of swaps per file')
    .action((files: string[], o: { minSwaps?: string }) => {
      const list =
        files.length > 0
          ? files.map((f) => path.resolve(process.cwd(), f))
          : fs
              .readdirSync(dataDir())
              .filter((f) => /_.*\.json$/.test(f) && f !== 'pools.json')
              .map((f) => path.join(dataDir(), f));
      let failed = false;
      for (const f of list) {
        const raw: unknown = JSON.parse(fs.readFileSync(f, 'utf8'));
        const min = o.minSwaps ? Number(o.minSwaps) : undefined;
        const r = validateDataset(raw, min !== undefined ? { minSwaps: min } : {});
        console.log(
          `${r.ok ? 'OK  ' : 'FAIL'} ${path.relative(repoRoot(), f)} swaps=${r.swaps} blocks=${r.blocks} range=${r.fromBlock}-${r.toBlock}`,
        );
        for (const e of r.errors) console.log(`     ${e}`);
        if (!r.ok) failed = true;
      }
      if (list.length === 0) {
        console.error('no datasets found');
        failed = true;
      }
      process.exitCode = failed ? 1 : 0;
    });
}
