/**
 * Local / testnet orchestration. `pnpm demo:local` prints the steps.
 * A fresh anvil gets DEFAULT as strategy 1 (no manager) and the two `register` lines as 2 and 3.
 * `--fast` warps 24 epoch lengths so each of those strategies can settle.
 * Sepolia already has those strategies, so testnet mode prints no `register` lines.
 */
import { spawn } from 'node:child_process';
import path from 'node:path';
import { repoRoot } from '../paths';

export interface DemoOptions {
  mode: 'local' | 'testnet';
  fast: boolean;
}

export function demoCommands(opts: DemoOptions): string[] {
  const dataset = 'data/unichain_ethusdc_61233331_61440000.json';
  if (opts.mode === 'testnet') {
    const pool = '0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1';
    // `--wallets` is logged and not used; every swap is signed by FLOW_PRIVATE_KEY.
    // PoolSwapTest comes from deployments/ethereum-sepolia.json.
    // Managers take --key-env. Do not point either env var at FLOW_PRIVATE_KEY or KEEPER_PRIVATE_KEY.
    // On this deployment both strategies are operated by the deployer, so both vars are that key.
    // Sends for one address take a file lock.
    const chain = '--deployment ethereum-sepolia --rpc "$ETH_SEPOLIA_RPC"';
    return [
      `pnpm tenure flow --pool ${pool} --dataset ${dataset} --scale 0.01 --speed 20 --wallets 1 ${chain}`,
      `pnpm tenure keeper --pool ${pool} --interval 15s ${chain}`,
      `pnpm tenure manager --strategy 2 --brain volband --every 30s --key-env OPERATOR_PRIVATE_KEY ${chain}`,
      `pnpm tenure manager --strategy 3 --brain volband --every 30s --k 5 --key-env OPERATOR2_PRIVATE_KEY ${chain}`,
      'pnpm --filter @tenure/web start',
    ];
  }
  return [
    opts.fast ? 'anvil --block-time 1' : 'anvil',
    'make -C contracts local',
    'pnpm gen',
    'pnpm tenure register --pool "$POOL" --fee 500',
    'pnpm tenure register --pool "$POOL" --fee 500 --program volband --k 5',
    `pnpm tenure flow --pool "$POOL" --dataset ${dataset} --scale 0.01 --speed ${opts.fast ? 200 : 20} --wallets 3 --limit ${opts.fast ? 500 : 2000}`,
    opts.fast
      ? 'pnpm tenure keeper --pool "$POOL" --epochs 24'
      : 'pnpm tenure keeper --pool "$POOL" --interval 15s',
    'pnpm tenure manager --strategy 2 --brain volband --every 30s',
    'pnpm tenure manager --strategy 3 --brain volband --every 30s --k 5',
    'pnpm --filter @tenure/web dev',
  ];
}

function run(cmd: string, cwd: string): Promise<void> {
  return new Promise((resolve, reject) => {
    const child = spawn(cmd, { cwd, shell: true, stdio: 'inherit', env: process.env });
    child.on('exit', (code) =>
      code === 0 ? resolve() : reject(new Error(`${cmd} exited ${code}`)),
    );
  });
}

async function main() {
  const mode = process.argv[2] === 'testnet' ? 'testnet' : 'local';
  const fast = process.argv.includes('--fast');
  const execute = process.argv.includes('--execute');
  const cmds = demoCommands({ mode, fast });
  console.log(`# tenure demo:${mode}${fast ? ' --fast' : ''}`);
  if (mode === 'local') {
    console.log('# $POOL is deployments/*.json defaultPoolId. Set it before the agent commands.');
  }
  for (const c of cmds) console.log(c);
  if (!execute) {
    console.log(
      '\n# pass --execute to run these in this terminal (long-running steps need their own terminals)',
    );
    return;
  }
  const root = repoRoot();
  if (mode === 'local') {
    await run(fast ? 'anvil --block-time 1' : 'anvil', root).catch(() => undefined);
  }
  console.log(
    'execute mode starts anvil in the foreground; run the remaining lines in other terminals.',
  );
  console.log(path.join(root, 'deployments/local.json'));
}

const isMain =
  process.argv[1] !== undefined && import.meta.url === new URL(`file://${process.argv[1]}`).href;
if (isMain) {
  main().catch((err: unknown) => {
    console.error(err instanceof Error ? err.message : err);
    process.exit(1);
  });
}
