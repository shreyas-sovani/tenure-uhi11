#!/usr/bin/env tsx
import { Command } from 'commander';
import { PROJECT_NAME } from './brand';
import { registerCommands } from './commands/index';

export function buildProgram(): Command {
  const program = new Command();
  program
    .name('tenure')
    .description(`${PROJECT_NAME} agent: manager, keeper, flow simulator, data tools`)
    .version('0.1.0');
  registerCommands(program);
  return program;
}

const isMain =
  process.argv[1] !== undefined && import.meta.url === new URL(`file://${process.argv[1]}`).href;
if (isMain) {
  buildProgram()
    .parseAsync(process.argv)
    .catch((err: unknown) => {
      console.error(err instanceof Error ? err.message : err);
      process.exit(1);
    });
}
