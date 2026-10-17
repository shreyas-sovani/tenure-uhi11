import fs from 'node:fs';
import path from 'node:path';
import { createPublicClient, createWalletClient, http, type Hex } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import type { Command } from 'commander';
import { tenureHookAbi } from '../abi';
import { loadDeployment, type DeploymentName } from '../contracts';
import { makeLogger } from '../log';
import { planKeeper, type KeeperSnap, type StrategySnap } from '../keeper/plan';
import { executePlan, addMetrics, type LoopMetrics } from '../keeper/run';
import { parseScale, replaySwaps } from '../flow/replay';
import { datasetSchema } from '../data/dataset';
import { anvil } from 'viem/chains';
import { replayCharts } from '../charts/png';

function parseInterval(raw: string): number {
  const m = /^(\d+)(ms|s|m)?$/.exec(raw.trim());
  if (!m) throw new Error(`bad interval: ${raw}`);
  const n = Number(m[1]);
  const unit = m[2] ?? 's';
  if (unit === 'ms') return n;
  if (unit === 'm') return n * 60_000;
  return n * 1000;
}

function accountFrom(envName: string) {
  const key = process.env[envName];
  if (!key) throw new Error(`missing ${envName} in the environment`);
  return privateKeyToAccount(key as Hex);
}

function clients(rpc: string, keyEnv: string) {
  const account = accountFrom(keyEnv);
  const transport = http(rpc);
  const publicClient = createPublicClient({ chain: anvil, transport });
  const walletClient = createWalletClient({ account, chain: anvil, transport });
  return { publicClient, walletClient, account };
}

async function readSnap(
  publicClient: ReturnType<typeof createPublicClient>,
  hook: Hex,
  poolId: Hex,
): Promise<KeeperSnap> {
  const pool = await publicClient.readContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'getPool',
    args: [poolId],
  });
  const ids = await publicClient.readContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'getPoolStrategies',
    args: [poolId],
  });
  const strategies: StrategySnap[] = [];
  for (const id of ids) {
    const s = await publicClient.readContract({
      address: hook,
      abi: tenureHookAbi,
      functionName: 'getStrategy',
      args: [id],
    });
    strategies.push({
      id,
      cpEpoch: Number(s.cp.epoch),
      hasProgram: s.program !== '0x0000000000000000000000000000000000000000',
    });
  }
  return {
    now: Number((await publicClient.getBlock()).timestamp),
    epoch: Number(pool.epoch),
    epochStart: Number(pool.epochStart),
    epochLength: Number(pool.epochLength),
    lastLeagueEpoch: Number(pool.lastLeagueEpoch),
    strategies,
  };
}

export function registerOps(program: Command): void {
  program
    .command('keeper')
    .description('roll → settle laggards → rebalanceLeague → poke. Reverts are logged, not thrown.')
    .requiredOption('--pool <id>', 'pool id (bytes32)')
    .option('--interval <dur>', 'loop interval', '15s')
    .option('--once', 'run a single pass')
    .option('--deployment <name>', 'deployments/<name>.json', 'local')
    .option('--rpc <url>', 'rpc url', 'http://127.0.0.1:8545')
    .option('--metrics-every <n>', 'log a summary every N loops', '4')
    .option('--bounty', 'try claimBounty when the ABI grows it (P1)')
    .action(
      async (o: {
        pool: string;
        interval: string;
        once?: boolean;
        deployment: string;
        rpc: string;
        metricsEvery: string;
        bounty?: boolean;
      }) => {
        const log = makeLogger('keeper');
        const dep = loadDeployment(o.deployment as DeploymentName);
        const { publicClient, walletClient, account } = clients(o.rpc, 'KEEPER_PRIVATE_KEY');
        const poolId = o.pool as Hex;
        const every = Number(o.metricsEvery);
        let metrics: LoopMetrics = { loops: 0, sent: 0, skipped: 0, failed: 0 };
        const once = async () => {
          let snap: KeeperSnap;
          try {
            snap = await readSnap(publicClient, dep.hook as Hex, poolId);
          } catch (err) {
            log.warn(
              { err: err instanceof Error ? err.message : String(err) },
              'read failed; backing off',
            );
            return;
          }
          const actions = planKeeper(snap, { bounty: o.bounty });
          log.info({ actions: actions.map((a) => a.kind), epoch: snap.epoch }, 'plan');
          const sender = {
            simulate: async (call: { functionName: string; args: readonly unknown[] }) => {
              await publicClient.simulateContract({
                address: dep.hook as Hex,
                abi: tenureHookAbi,
                functionName: call.functionName as 'roll',
                args: call.args as never,
                account,
              });
            },
            send: async (call: { functionName: string; args: readonly unknown[] }) => {
              const hash = await walletClient.writeContract({
                address: dep.hook as Hex,
                abi: tenureHookAbi,
                functionName: call.functionName as 'roll',
                args: call.args as never,
                account,
                chain: anvil,
              });
              return hash;
            },
          };
          const report = await executePlan(actions, sender, {
            poolId,
            supportsBounty: false,
            log: (fields, msg) => log.info(fields, msg),
          });
          metrics = addMetrics(metrics, report);
          if (metrics.loops % every === 0) log.info(metrics, 'summary');
        };
        await once();
        if (o.once) return;
        const timer = setInterval(() => {
          once().catch((err: unknown) => log.error({ err }, 'loop'));
        }, parseInterval(o.interval));
        await new Promise<void>((resolve) => {
          process.on('SIGINT', () => {
            clearInterval(timer);
            resolve();
          });
        });
      },
    );

  program
    .command('flow')
    .description('Replay a swap dataset through PoolSwapTest')
    .requiredOption('--pool <id>', 'pool id')
    .requiredOption('--dataset <file>', 'data/*.json')
    .option('--scale <fraction>', 'fraction of each swap to replay', '0.01')
    .option('--speed <x>', 'time compression', '20')
    .option('--max-slippage <bps>', 'sqrt-price limit slack in bps', '100')
    .option('--wallets <n>', 'number of flow wallets (keys derived from FLOW_PRIVATE_KEY)', '3')
    .option('--limit <n>', 'stop after N swaps (0 = all)', '0')
    .option('--deployment <name>', 'local')
    .option('--rpc <url>', 'http://127.0.0.1:8545')
    .option('--dry-run', 'plan only, do not send')
    .action(
      async (o: {
        pool: string;
        dataset: string;
        scale: string;
        speed: string;
        maxSlippage: string;
        wallets: string;
        limit: string;
        deployment: string;
        rpc: string;
        dryRun?: boolean;
      }) => {
        const log = makeLogger('flow');
        const raw = JSON.parse(fs.readFileSync(o.dataset, 'utf8'));
        const ds = datasetSchema.parse(raw);
        const limit = Number(o.limit);
        const swaps = limit > 0 ? ds.swaps.slice(0, limit) : ds.swaps;
        const scalePpm = parseScale(o.scale);
        const speed = Number(o.speed);
        log.info(
          { swaps: swaps.length, scale: o.scale, wallets: o.wallets, pool: o.pool },
          'replay',
        );
        if (o.dryRun) {
          log.info('dry-run: not sending');
          return;
        }
        const dep = loadDeployment(o.deployment as DeploymentName);
        if (!dep.poolSwapTest) throw new Error('deployment has no poolSwapTest');
        const { publicClient, walletClient, account } = clients(o.rpc, 'FLOW_PRIVATE_KEY');
        const pool = await publicClient.readContract({
          address: dep.hook as Hex,
          abi: tenureHookAbi,
          functionName: 'getPool',
          args: [o.pool as Hex],
        });
        const swapAbi = [
          {
            type: 'function',
            name: 'swap',
            stateMutability: 'nonpayable',
            inputs: [
              {
                name: 'key',
                type: 'tuple',
                components: [
                  { name: 'currency0', type: 'address' },
                  { name: 'currency1', type: 'address' },
                  { name: 'fee', type: 'uint24' },
                  { name: 'tickSpacing', type: 'int24' },
                  { name: 'hooks', type: 'address' },
                ],
              },
              {
                name: 'params',
                type: 'tuple',
                components: [
                  { name: 'zeroForOne', type: 'bool' },
                  { name: 'amountSpecified', type: 'int256' },
                  { name: 'sqrtPriceLimitX96', type: 'uint160' },
                ],
              },
              {
                name: 'testSettings',
                type: 'tuple',
                components: [
                  { name: 'takeClaims', type: 'bool' },
                  { name: 'settleUsingBurn', type: 'bool' },
                ],
              },
              { name: 'hookData', type: 'bytes' },
            ],
            outputs: [{ name: 'delta', type: 'int256' }],
          },
        ] as const;
        const report = await replaySwaps(
          swaps,
          { scalePpm, slippageBps: Number(o.maxSlippage), speed },
          {
            simulate: async (s) => {
              await publicClient.simulateContract({
                address: dep.poolSwapTest as Hex,
                abi: swapAbi,
                functionName: 'swap',
                args: [
                  pool.key,
                  {
                    zeroForOne: s.zeroForOne,
                    amountSpecified: s.amountSpecified,
                    sqrtPriceLimitX96: s.sqrtPriceLimitX96,
                  },
                  { takeClaims: false, settleUsingBurn: false },
                  '0x',
                ],
                account,
              });
            },
            send: async (s) => {
              await walletClient.writeContract({
                address: dep.poolSwapTest as Hex,
                abi: swapAbi,
                functionName: 'swap',
                args: [
                  pool.key,
                  {
                    zeroForOne: s.zeroForOne,
                    amountSpecified: s.amountSpecified,
                    sqrtPriceLimitX96: s.sqrtPriceLimitX96,
                  },
                  { takeClaims: false, settleUsingBurn: false },
                  '0x',
                ],
                account,
                chain: anvil,
              });
            },
          },
          { log: (m) => log.warn(m) },
        );
        const rate = report.planned === 0 ? 0 : report.skipped / report.planned;
        log.info({ ...report, skipRate: rate }, 'done');
        if (report.failed > 0) process.exitCode = 1;
      },
    );

  program
    .command('charts')
    .description('Render replay PNGs (NAV, promotions, sybil, gas table lives in the README)')
    .requiredOption('--in <file>', 'replay_results.json')
    .requiredOption('--out <dir>', 'output directory')
    .action((o: { in: string; out: string }) => {
      const file = JSON.parse(fs.readFileSync(o.in, 'utf8')) as Parameters<typeof replayCharts>[0];
      const charts = replayCharts(file);
      fs.mkdirSync(o.out, { recursive: true });
      for (const [name, buf] of Object.entries(charts)) {
        fs.writeFileSync(path.join(o.out, name), buf);
        console.log(`wrote ${path.join(o.out, name)}`);
      }
    });
}
