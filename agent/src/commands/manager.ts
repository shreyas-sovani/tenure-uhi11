import type { Command } from 'commander';
import { closeSync, openSync, statSync, unlinkSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createPublicClient, createWalletClient, http, type Hex } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import { anvil } from 'viem/chains';
import { tenureHookAbi } from '../abi';
import { DEFAULT_VOLBAND, volbandTarget, type VolBandParams } from '../brains/volband';
import { humanPriceToTick, pythIsStale, PYTH_ETH_USD_ID } from '../brains/pyth';
import { loadDeployment, type DeploymentName } from '../contracts';
import { ANVIL_TEST_KEY_1, signIntent, type TargetIntent } from '../eip712';
import { makeLogger } from '../log';
import { parseDurationMs } from '../duration';
import { prepareTarget } from '../policy';

export function normalizePrivateKey(key: string | undefined): Hex | undefined {
  if (!key) return undefined;
  const trimmed = key.trim();
  if (/^[0-9a-fA-F]{64}$/.test(trimmed)) return `0x${trimmed}`;
  return trimmed as Hex;
}

/** The default env falls back to the flow key, then the anvil test key on localhost. A named env does not. */
export function resolveOperatorKey(
  env: Record<string, string | undefined>,
  rpc: string,
  keyEnv = 'OPERATOR_PRIVATE_KEY',
): Hex {
  const named = normalizePrivateKey(env[keyEnv]);
  if (named) return named;
  if (keyEnv === 'OPERATOR_PRIVATE_KEY') {
    const flow = normalizePrivateKey(env.FLOW_PRIVATE_KEY);
    if (flow) return flow;
    if (rpc.includes('127.0.0.1') || rpc.includes('localhost')) return ANVIL_TEST_KEY_1;
  }
  throw new Error(`set ${keyEnv}`);
}

/** One send at a time for an address, so two manager processes can share an operator. */
export async function withAddressLock<T>(address: string, fn: () => Promise<T>): Promise<T> {
  const path = join(tmpdir(), `tenure-manager-${address.toLowerCase()}.lock`);
  const start = Date.now();
  for (;;) {
    try {
      const fd = openSync(path, 'wx');
      try {
        return await fn();
      } finally {
        closeSync(fd);
        try {
          unlinkSync(path);
        } catch {
          /* the other side already cleared a stale lock */
        }
      }
    } catch (err) {
      const code = (err as NodeJS.ErrnoException).code;
      if (code !== 'EEXIST') throw err;
      try {
        if (Date.now() - statSync(path).mtimeMs > 60_000) unlinkSync(path);
      } catch {
        /* the holder removed it between the stat and the unlink */
      }
      if (Date.now() - start > 90_000) throw new Error('manager key lock timed out');
      await new Promise((resolve) => setTimeout(resolve, 50));
    }
  }
}

export function registerManager(program: Command): void {
  program
    .command('manager')
    .description('Sign EIP-712 targets from a volband, pyth, or csv brain and submitTarget')
    .requiredOption('--strategy <id>', 'strategy id')
    .option('--brain <name>', 'volband | pyth | csv', 'volband')
    .option('--every <sec>', 'seconds between targets', '30')
    .option('--once', 'submit a single target and exit')
    .option('--deployment <name>', 'deployments/<name>.json', 'local')
    .option('--rpc <url>', 'rpc url', 'http://127.0.0.1:8545')
    .option('--key-env <name>', 'env var for this manager process', 'OPERATOR_PRIVATE_KEY')
    .option('--k <n>', 'volband k', String(DEFAULT_VOLBAND.k))
    .option('--csv <file>', 'csv brain: lines of tickLower,tickUpper,coreWeightBps')
    .action(
      async (o: {
        strategy: string;
        brain: string;
        every: string;
        once?: boolean;
        deployment: string;
        rpc: string;
        keyEnv: string;
        k: string;
        csv?: string;
      }) => {
        const log = makeLogger('manager');
        const dep = loadDeployment(o.deployment as DeploymentName);
        const signingKey = resolveOperatorKey(process.env, o.rpc, o.keyEnv);
        const account = privateKeyToAccount(signingKey);
        const transport = http(o.rpc);
        const publicClient = createPublicClient({ chain: anvil, transport });
        const wallet = createWalletClient({ account, chain: anvil, transport });
        const id = BigInt(o.strategy);
        const chainId = await publicClient.getChainId();

        const step = async () => {
          const strategy = await publicClient.readContract({
            address: dep.hook as Hex,
            abi: tenureHookAbi,
            functionName: 'getStrategy',
            args: [id],
          });
          const pool = await publicClient.readContract({
            address: dep.hook as Hex,
            abi: tenureHookAbi,
            functionName: 'getPool',
            args: [strategy.pool],
          });
          const [valTick] = await publicClient.readContract({
            address: dep.hook as Hex,
            abi: tenureHookAbi,
            functionName: 'getValuation',
            args: [strategy.pool],
          });
          const sigma = await publicClient.readContract({
            address: dep.hook as Hex,
            abi: tenureHookAbi,
            functionName: 'getVolatility',
            args: [strategy.pool],
          });
          const slot = await publicClient.getBlock();
          const now = Number(slot.timestamp);
          const params: VolBandParams = {
            ...DEFAULT_VOLBAND,
            k: Number(o.k),
            spacing: Number(pool.key.tickSpacing),
          };
          let lower = Number(strategy.target.lower);
          let upper = Number(strategy.target.upper);
          let core = Number(strategy.target.coreWeightBps);
          if (o.brain === 'volband') {
            const t = volbandTarget(params, {
              tick: Number(valTick),
              valTick: Number(valTick),
              sigmaTicksWad: BigInt(sigma),
              curLower: lower,
              curUpper: upper,
              first: strategy.nonce === 0n,
            });
            if (!t.shouldUpdate) {
              log.info('volband: inside τ band');
              return;
            }
            lower = t.tickLower;
            upper = t.tickUpper;
            core = t.coreWeightBps;
          } else if (o.brain === 'pyth') {
            const price = await fetchPyth();
            if (!price) {
              log.warn('pyth: no fresh price');
              return;
            }
            const tick = humanPriceToTick({
              price: price.price,
              priceDecimals: price.expo < 0 ? -price.expo : 0,
              decimals0: 18,
              decimals1: 6,
            });
            const half = params.minW;
            lower = Math.floor((tick - half) / params.spacing) * params.spacing;
            upper = Math.ceil((tick + half) / params.spacing) * params.spacing;
            log.info({ tick, publishTime: price.publishTime }, 'pyth center');
          } else if (o.brain === 'csv') {
            if (!o.csv) throw new Error('--csv is required for the csv brain');
            const fs = await import('node:fs');
            const line = fs
              .readFileSync(o.csv, 'utf8')
              .split('\n')
              .find((l) => l.trim() && !l.startsWith('#'));
            if (!line) throw new Error('csv is empty');
            const [a, b, c] = line.split(',');
            lower = Number(a);
            upper = Number(b);
            core = Number(c);
          } else {
            throw new Error(`unknown brain ${o.brain}`);
          }
          const prepared = prepareTarget({
            tickLower: lower,
            tickUpper: upper,
            coreWeightBps: core,
            spacing: params.spacing,
            valTick: Number(valTick),
            minWidth: Number(pool.policy.minWidth),
            maxWidth: Number(pool.policy.maxWidth),
            maxOffset: Number(pool.policy.maxOffset),
            minTargetInterval: Number(pool.policy.minTargetInterval),
            now,
            lastTargetAt: Number(strategy.lastTargetAt),
          });
          if (prepared.errors.length) {
            log.warn({ errors: prepared.errors }, 'policy rejected the target');
            return;
          }
          lower = prepared.tickLower;
          upper = prepared.tickUpper;
          core = prepared.coreWeightBps;
          const message: TargetIntent = {
            strategyId: id,
            tickLower: lower,
            tickUpper: upper,
            coreWeightBps: core,
            nonce: strategy.nonce + 1n,
            deadline: BigInt(now + 3600),
          };
          const signature = await signIntent(signingKey, chainId, dep.hook as Hex, message);
          const hash = await withAddressLock(account.address, async () => {
            const sent = await wallet.writeContract({
              address: dep.hook as Hex,
              abi: tenureHookAbi,
              functionName: 'submitTarget',
              args: [
                id,
                { lower, upper, coreWeightBps: core },
                message.nonce,
                message.deadline,
                signature,
              ],
              account,
              chain: anvil,
            });
            await publicClient.waitForTransactionReceipt({ hash: sent });
            return sent;
          });
          log.info({ hash, lower, upper, core }, 'submitted');
        };

        try {
          await step();
        } catch (err) {
          log.error({ err: err instanceof Error ? err.message : String(err) }, 'step');
        }
        if (o.once) return;
        const ms = parseDurationMs(o.every);
        setInterval(() => {
          step().catch((err: unknown) =>
            log.error({ err: err instanceof Error ? err.message : String(err) }, 'step'),
          );
        }, ms);
        await new Promise(() => {});
      },
    );
}

interface PythTick {
  price: bigint;
  expo: number;
  publishTime: number;
}

async function fetchPyth(): Promise<PythTick | undefined> {
  const url = `https://hermes.pyth.network/v2/updates/price/latest?ids[]=${PYTH_ETH_USD_ID}`;
  const res = await fetch(url);
  if (!res.ok) return undefined;
  const body = (await res.json()) as {
    parsed?: Array<{ price: { price: string; expo: number; publish_time: number } }>;
  };
  const p = body.parsed?.[0]?.price;
  if (!p) return undefined;
  if (pythIsStale(p.publish_time, Math.floor(Date.now() / 1000))) return undefined;
  const price = BigInt(p.price);
  const scaled = p.expo < 0 ? price : price * 10n ** BigInt(p.expo);
  return { price: scaled < 0n ? -scaled : scaled, expo: p.expo, publishTime: p.publish_time };
}
