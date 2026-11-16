import { describe, expect, it } from 'vitest';
import { demoCommands } from '../src/cli/demo';

const SEPOLIA_POOL = '0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1';
const SEPOLIA_SWAP_ROUTER = '0x9b6b46e2c869aa39918db7f52f5557fe577b6eee';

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
    const testnet = demoCommands({ mode: 'testnet', fast: false }).join('\n');
    expect(testnet).toContain('ethereum-sepolia');
    expect(testnet).not.toContain('register');
    expect(testnet).toContain(SEPOLIA_POOL);
  });

  it('prints the Sepolia pool and managers without register or a hardcoded router', () => {
    const cmds = demoCommands({ mode: 'testnet', fast: false });
    expect(cmds.some((c) => c.includes(SEPOLIA_POOL))).toBe(true);

    const flow = cmds.find((c) => c.includes('tenure flow'));
    expect(flow).toBeDefined();
    expect(flow).not.toContain('--swap-router');
    expect(flow).toContain('--deployment ethereum-sepolia');

    expect(cmds.some((c) => c.includes('register'))).toBe(false);
    expect(cmds.some((c) => c.includes('tenure keeper'))).toBe(true);

    const managers = cmds.filter((c) => c.includes('tenure manager'));
    expect(managers).toHaveLength(2);
    expect(managers.some((c) => c.includes('--strategy 2'))).toBe(true);
    expect(managers.some((c) => c.includes('--strategy 3'))).toBe(true);
    expect(managers[0]).toContain('--key-env OPERATOR_PRIVATE_KEY');
    expect(managers[1]).toContain('--key-env OPERATOR2_PRIVATE_KEY');
  });

  it('deploys locally and omits the Sepolia swap router', () => {
    const cmds = demoCommands({ mode: 'local', fast: false });
    expect(cmds.some((c) => c.includes('make -C contracts local'))).toBe(true);
    expect(cmds.join('\n')).not.toContain(SEPOLIA_SWAP_ROUTER);
  });
});
