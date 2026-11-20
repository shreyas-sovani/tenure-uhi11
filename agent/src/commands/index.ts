import type { Command } from 'commander';
import { checkAll, generateAll, writeAll } from '../cli/gen-lib';
import { registerPlan } from '../erc8004';
import { repoRoot } from '../paths';
import { registerControl } from './control';
import { registerDataCommands } from './data';
import { registerManager } from './manager';
import { registerRegister } from './register';
import { registerOps } from './ops';
import { registerPyth } from './pyth';

export function registerCommands(program: Command): void {
  registerManager(program);
  registerRegister(program);
  registerOps(program);
  registerPyth(program);
  registerControl(program);
  registerDataCommands(program);
  program
    .command('register-agent')
    .description(
      'Print the ERC-8004 register(string) arguments for an agent URI (P1, Base Sepolia)',
    )
    .requiredOption('--uri <uri>', 'https:// or ipfs:// metadata')
    .action((o: { uri: string }) => {
      const plan = registerPlan(o.uri);
      console.log(JSON.stringify(plan));
    });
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
