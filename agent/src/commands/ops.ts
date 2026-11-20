import fs from 'node:fs';
import path from 'node:path';
import {
  createPublicClient,
  createWalletClient,
  encodePacked,
  http,
  keccak256,
  maxUint256,
  type Address,
  type Hex,
} from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import type { Command } from 'commander';
import { mockERC20Abi, tenureHookAbi } from '../abi';
import { loadDeployment, type DeploymentName } from '../contracts';
import { makeLogger } from '../log';
import { planKeeper, stageCanSettle, type KeeperSnap, type StrategySnap } from '../keeper/plan';
import { executePlan, addMetrics, transactionGas, type LoopMetrics } from '../keeper/run';
import { flowRouter, parseScale, replaySwaps, sliceSwaps, sqrtPriceLimit } from '../flow/replay';
import { ANVIL_TEST_KEY_0 } from '../eip712';
import { datasetSchema } from '../data/dataset';
import { repoRoot } from '../paths';
import { anvil } from 'viem/chains';
import { replayCharts } from '../charts/png';
import { parseDurationMs } from '../duration';

/** PoolManager slot0 via `extsload` (v4 StateLibrary: pools mapping is slot 6). */
const POOLS_SLOT = `0x${'0'.repeat(63)}6` as Hex;
const extsloadAbi = [
  {
    type: 'function',
    name: 'extsload',
    stateMutability: 'view',
    inputs: [{ name: 'slot', type: 'bytes32' }],
    outputs: [{ name: '', type: 'bytes32' }],
  },
] as const;

export function poolStateSlot(poolId: Hex): Hex {
  return keccak256(encodePacked(['bytes32', 'bytes32'], [poolId, POOLS_SLOT]));
}

export function decodeSlot0(word: Hex): { sqrt: bigint; tick: number } {
  const data = BigInt(word);
  const sqrt = data & ((1n << 160n) - 1n);
  let tick = Number((data >> 160n) & 0xffffffn);
  if (tick >= 0x800000) tick -= 0x1000000;
  return { sqrt, tick };
}

async function anvilRpc(rpc: string, method: string, params: unknown[]): Promise<void> {
  const res = await fetch(rpc, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }),
  });
  if (!res.ok) throw new Error(`${method} HTTP ${res.status}`);
  const body = (await res.json()) as { error?: { message?: string } };
  if (body.error) throw new Error(body.error.message ?? method);
}

function accountFrom(envName: string, rpc: string) {
  const key = process.env[envName];
  if (key) return privateKeyToAccount(key as Hex);
  const local = rpc.includes('127.0.0.1') || rpc.includes('localhost');
  if (local) return privateKeyToAccount(ANVIL_TEST_KEY_0);
  throw new Error(`missing ${envName} in the environment`);
}

function clients(rpc: string, keyEnv: string) {
  const account = accountFrom(keyEnv, rpc);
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
    const stage = Number(s.stage);
    strategies.push({
      id,
      cpEpoch: Number(s.cp.epoch),
      hasProgram: s.program !== '0x0000000000000000000000000000000000000000',
      settleable: stageCanSettle(stage),
    });
  }
  return {
    now: Number((await publicClient.getBlock()).timestamp),
    epoch: Number(pool.epoch),
    epochStart: Number(pool.epochStart),
    epochLength: Number(pool.epochLength),
    lastLeagueEpoch: Number(pool.lastLeagueEpoch),
    leagueLinked: (await readLeague(publicClient, hook)).toLowerCase() !== ZERO_ADDRESS,
    fundedIds: pool.fundedIds,
    strategies,
  };
}

const ZERO_ADDRESS = '0x0000000000000000000000000000000000000000';

async function readLeague(
  publicClient: ReturnType<typeof createPublicClient>,
  hook: Hex,
): Promise<string> {
  return publicClient.readContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'LEAGUE',
  });
}

export function registerOps(program: Command): void {
  program
    .command('keeper')
    .description(
      'roll → settle laggards → rebalanceLeague when LEAGUE is set → poke. Reverts are logged, not thrown.',
    )
    .requiredOption('--pool <id>', 'pool id (bytes32)')
    .option('--interval <dur>', 'loop interval', '15s')
    .option('--once', 'run a single pass')
    .option('--epochs <n>', 'on localhost, warp one epochLength and run this many passes', '1')
    .option('--deployment <name>', 'deployments/<name>.json', 'local')
    .option('--rpc <url>', 'rpc url', 'http://127.0.0.1:8545')
    .option('--metrics-every <n>', 'log a summary every N loops', '4')
    .option(
      '--bounty',
      'plan a claimBounty action; the runner skips it because this hook pays nothing and a future deploy pays inside settle and roll',
    )
    .action(
      async (o: {
        pool: string;
        interval: string;
        once?: boolean;
        epochs: string;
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
          if (snap.leagueLinked && !actions.some((a) => a.kind === 'rebalanceLeague')) {
            const due = snap.now >= snap.epochStart + snap.epochLength;
            const targetEpoch = due ? snap.epoch + 1 : snap.epoch;
            if (snap.lastLeagueEpoch < targetEpoch) {
              log.info(
                { fundedIds: (snap.fundedIds ?? []).map((id) => id.toString()) },
                'rebalance skipped: a funded strategy cannot be settled this pass',
              );
            }
          }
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
              const gas = transactionGas(call.functionName);
              const hash = await walletClient.writeContract({
                address: dep.hook as Hex,
                abi: tenureHookAbi,
                functionName: call.functionName as 'roll',
                args: call.args as never,
                account,
                chain: anvil,
                ...(gas === undefined ? {} : { gas }),
              });
              let receipt:
                Awaited<ReturnType<typeof publicClient.waitForTransactionReceipt>> | undefined;
              let waitErr: unknown;
              for (let i = 0; i < 5; i++) {
                try {
                  receipt = await publicClient.waitForTransactionReceipt({ hash, timeout: 60_000 });
                  waitErr = undefined;
                  break;
                } catch (err) {
                  waitErr = err;
                  await new Promise((resolve) => setTimeout(resolve, 1_000 * (i + 1)));
                }
              }
              if (!receipt) throw waitErr;
              if (receipt.status === 'reverted') {
                throw new Error(
                  `execution reverted: receipt status 0 for ${call.functionName} ${call.args.map(String).join(',')} ${hash}`,
                );
              }
              return hash;
            },
          };
          const report = await executePlan(actions, sender, {
            poolId,
            supportsBounty: false,
            log: (fields, msg) => log.info(fields, msg),
          });
          if (snap.leagueLinked) {
            try {
              const view = await publicClient.readContract({
                address: dep.hook as Hex,
                abi: tenureHookAbi,
                functionName: 'getLeague',
                args: [poolId],
              });
              log.info(
                {
                  nav: view.nav.toString(),
                  ids: view.ids.map((id) => id.toString()),
                  weightsBps: view.weightsBps.map((weight) => weight.toString()),
                  epoch: Number(view.lastRebalanceEpoch),
                },
                'league',
              );
            } catch (err) {
              log.info(
                { err: err instanceof Error ? err.message : String(err) },
                'league read failed',
              );
            }
          }
          metrics = addMetrics(metrics, report);
          if (metrics.loops % every === 0) log.info(metrics, 'summary');
        };
        const epochs = Number(o.epochs);
        if (!Number.isInteger(epochs) || epochs < 1)
          throw new Error('--epochs must be a positive integer');
        if (epochs > 1) {
          const local = o.rpc.includes('127.0.0.1') || o.rpc.includes('localhost');
          if (!local) throw new Error('--epochs warps anvil time and only runs on localhost');
          for (let i = 0; i < epochs; i++) {
            const pool = await publicClient.readContract({
              address: dep.hook as Hex,
              abi: tenureHookAbi,
              functionName: 'getPool',
              args: [poolId],
            });
            await anvilRpc(o.rpc, 'evm_increaseTime', [Number(pool.epochLength)]);
            await anvilRpc(o.rpc, 'evm_mine', []);
            await once();
          }
          return;
        }
        await once();
        if (o.once) return;
        let busy = false;
        const timer = setInterval(() => {
          if (busy) return;
          busy = true;
          once()
            .catch((err: unknown) => log.error({ err }, 'loop'))
            .finally(() => {
              busy = false;
            });
        }, parseDurationMs(o.interval));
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
    .option('--offset <n>', 'skip the first N swaps', '0')
    .option('--swap-router <address>', 'PoolSwapTest address when the deployment file omits it')
    .option('--deployment <name>', 'deployments/<name>.json', 'local')
    .option('--rpc <url>', 'rpc url', 'http://127.0.0.1:8545')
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
        offset: string;
        deployment: string;
        rpc: string;
        swapRouter?: string;
        dryRun?: boolean;
      }) => {
        const log = makeLogger('flow');
        const datasetPath = path.isAbsolute(o.dataset)
          ? o.dataset
          : fs.existsSync(o.dataset)
            ? o.dataset
            : path.join(repoRoot(), o.dataset);
        const raw = JSON.parse(fs.readFileSync(datasetPath, 'utf8'));
        const ds = datasetSchema.parse(raw);
        const limit = Number(o.limit);
        const swaps = sliceSwaps(ds.swaps, Number(o.offset), limit);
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
        const router = flowRouter(dep.poolSwapTest, o.swapRouter) as Address;
        const { publicClient, walletClient, account } = clients(o.rpc, 'FLOW_PRIVATE_KEY');
        const pool = await publicClient.readContract({
          address: dep.hook as Hex,
          abi: tenureHookAbi,
          functionName: 'getPool',
          args: [o.pool as Hex],
        });
        const poolId = o.pool as Hex;
        const readTick = async () => {
          const word = await publicClient.readContract({
            address: dep.poolManager as Address,
            abi: extsloadAbi,
            functionName: 'extsload',
            args: [poolStateSlot(poolId)],
          });
          return decodeSlot0(word);
        };
        // PoolSwapTest pulls tokens with transferFrom, so the spender is the router, not the manager.
        const spender = router;
        const approve = async (token: Address) => {
          const allowance = await publicClient.readContract({
            address: token,
            abi: mockERC20Abi,
            functionName: 'allowance',
            args: [account.address, spender],
          });
          if (allowance > 0n) return;
          const hash = await walletClient.writeContract({
            address: token,
            abi: mockERC20Abi,
            functionName: 'approve',
            args: [spender, maxUint256],
            account,
            chain: anvil,
          });
          await publicClient.waitForTransactionReceipt({ hash });
        };
        await approve(pool.key.currency0);
        await approve(pool.key.currency1);
        const before = await readTick();
        const slippageBps = Number(o.maxSlippage);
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
        const priced = async (s: { zeroForOne: boolean; amountSpecified: bigint }) => {
          const { sqrt } = await readTick();
          return {
            zeroForOne: s.zeroForOne,
            amountSpecified: s.amountSpecified,
            sqrtPriceLimitX96: sqrtPriceLimit(s.zeroForOne, sqrt, slippageBps),
          };
        };
        const report = await replaySwaps(
          swaps,
          { scalePpm, slippageBps, speed },
          {
            simulate: async (s) => {
              const params = await priced(s);
              await publicClient.simulateContract({
                address: router,
                abi: swapAbi,
                functionName: 'swap',
                args: [pool.key, params, { takeClaims: false, settleUsingBurn: false }, '0x'],
                account,
              });
            },
            send: async (s) => {
              const params = await priced(s);
              const hash = await walletClient.writeContract({
                address: router,
                abi: swapAbi,
                functionName: 'swap',
                args: [pool.key, params, { takeClaims: false, settleUsingBurn: false }, '0x'],
                account,
                chain: anvil,
              });
              await publicClient.waitForTransactionReceipt({ hash });
            },
          },
          { log: (m) => log.warn(m) },
        );
        const after = await readTick();
        const rate = report.planned === 0 ? 0 : (report.skipped + report.failed) / report.planned;
        log.info(
          { ...report, skipRate: rate, tickBefore: before.tick, tickAfter: after.tick },
          'done',
        );
        if (report.failed > 0 || rate >= 0.02) process.exitCode = 1;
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
