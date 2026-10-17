/**
 * Local / testnet orchestration. `pnpm demo:local` prints the steps and, with `--execute`,
 * starts anvil, `make -C contracts local`, flow, keeper, two managers, and the web app.
 * Live observations require Agent A's hook (S1+). Until then the script is the one-liner.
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
    return [
      `pnpm tenure flow --pool "$POOL" --dataset ${dataset} --scale 0.01 --speed 20 --wallets 3 --deployment unichain-sepolia --rpc "$UNICHAIN_SEPOLIA_RPC"`,
      'pnpm tenure keeper --pool "$POOL" --interval 15s --deployment unichain-sepolia --rpc "$UNICHAIN_SEPOLIA_RPC"',
      'pnpm tenure manager --strategy 1 --brain volband --every 30s --deployment unichain-sepolia --rpc "$UNICHAIN_SEPOLIA_RPC"',
      'pnpm tenure manager --strategy 2 --brain volband --every 30s --k 5 --deployment unichain-sepolia --rpc "$UNICHAIN_SEPOLIA_RPC"',
      'pnpm --filter @tenure/web start',
    ];
  }
  return [
    opts.fast ? 'anvil --block-time 1' : 'anvil',
    'make -C contracts local',
    `pnpm tenure flow --pool "$POOL" --dataset ${dataset} --scale 0.01 --speed ${opts.fast ? 200 : 20} --wallets 3 --limit ${opts.fast ? 500 : 2000}`,
    'pnpm tenure keeper --pool "$POOL" --interval 15s',
    'pnpm tenure manager --strategy 1 --brain volband --every 30s',
    'pnpm tenure manager --strategy 2 --brain volband --every 30s --k 5',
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
  console.log('# $POOL is deployments/*.json defaultPoolId. Set it before the agent commands.');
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
