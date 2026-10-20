import { describe, expect, it } from 'vitest';
import { demoCommands } from '../src/cli/demo';

describe('demo script', () => {
  it('chains anvil, the contract deploy, flow, keeper, and two managers', () => {
    const cmds = demoCommands({ mode: 'local', fast: false });
    expect(cmds[0]).toBe('anvil');
    expect(cmds.some((c) => c.includes('make -C contracts local'))).toBe(true);
    expect(cmds.some((c) => c.includes('tenure keeper'))).toBe(true);
    expect(cmds.filter((c) => c.includes('tenure register'))).toHaveLength(2);
    expect(cmds.filter((c) => c.includes('tenure manager'))).toHaveLength(2);
    expect(cmds.some((c) => c.includes('--strategy 2'))).toBe(true);
    expect(cmds.some((c) => c.includes('--strategy 3'))).toBe(true);
    expect(demoCommands({ mode: 'local', fast: true })[0]).toContain('--block-time 1');
    expect(demoCommands({ mode: 'local', fast: true }).some((c) => c.includes('--epochs 24'))).toBe(
      true,
    );
    expect(demoCommands({ mode: 'testnet', fast: false }).join('\n')).toContain('ethereum-sepolia');
  });
});
