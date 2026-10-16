import type { Command } from 'commander';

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
  stub(program, 'fetch-swaps', 'Download v4 Swap logs into a JSON dataset');
  stub(program, 'gen', 'Generate TS ABIs and addresses from abi/ and deployments/');
}
