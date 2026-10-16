import type { Command } from 'commander';
import { checkAll, generateAll, writeAll } from '../cli/gen-lib';
import { repoRoot } from '../paths';
import { registerDataCommands } from './data';

function stub(program: Command, name: string, description: string): void {
  program
    .command(name)
    .description(`${description} (not implemented yet)`)
    .action(() => {
      console.error(`tenure ${name}: not implemented yet`);
      process.exitCode = 2;
    });
}

export function registerCommands(program: Command): void {
  stub(program, 'manager', 'Run a strategy manager brain that signs EIP-712 targets');
  stub(program, 'keeper', 'Keeper loop: roll / settle / rebalanceLeague / poke');
  stub(program, 'flow', 'Replay a swap dataset through the pool as simulated order flow');
  registerDataCommands(program);
  program
    .command('gen')
    .description('Generate TS ABIs and addresses from abi/ and deployments/')
    .option('--check', 'fail if generated files are stale')
    .action((o: { check?: boolean }) => {
      const root = repoRoot();
      const out = generateAll(root);
      if (o.check) {
        const stale = checkAll(root, out);
        if (stale.length > 0)
          throw new Error(`stale generated files (run \`pnpm gen\`): ${stale.join(', ')}`);
        console.log('generated files are up to date');
        return;
      }
      const written = writeAll(root, out);
      console.log(written.length ? `generated: ${written.join(', ')}` : 'already up to date');
    });
}
