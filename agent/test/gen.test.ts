import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import { abiConstName, addressesModule, checkAll, generateAll, writeAll } from '../src/cli/gen-lib';
import { deploymentSchema, loadDeployment, tryLoadDeployment } from '../src/contracts';
import { repoRoot } from '../src/paths';

describe('gen (B0.3)', () => {
  it('names ABI consts camelCase', () => {
    expect(abiConstName('TenureHook.json')).toBe('tenureHookAbi');
    expect(abiConstName('MockERC20.json')).toBe('mockERC20Abi');
  });

  it('generates, writes, and detects staleness in a temp root', () => {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'tenure-gen-'));
    fs.mkdirSync(path.join(root, 'abi'));
    fs.mkdirSync(path.join(root, 'deployments'));
    fs.writeFileSync(
      path.join(root, 'abi', 'Foo.json'),
      JSON.stringify([
        { type: 'function', name: 'x', inputs: [], outputs: [], stateMutability: 'view' },
      ]),
    );
    fs.writeFileSync(
      path.join(root, 'deployments', 'local.json'),
      JSON.stringify({
        chainId: 31337,
        hook: '0x' + '1'.repeat(40),
        poolManager: '0x' + '2'.repeat(40),
        weth: '0x' + '3'.repeat(40),
        usdc: '0x' + '4'.repeat(40),
      }),
    );
    const out = generateAll(root);
    expect(Object.keys(out)).toContain('agent/src/abi/Foo.ts');
    expect(out['web/lib/addresses.ts']).toContain('31337:');
    expect(out['web/lib/addresses.ts']).toContain('11155111: undefined');
    expect(checkAll(root, out).length).toBe(Object.keys(out).length);
    expect(writeAll(root, out).length).toBe(Object.keys(out).length);
    expect(checkAll(root, out)).toEqual([]);
    expect(writeAll(root, out)).toEqual([]);
    expect(
      deploymentSchema.parse(
        JSON.parse(fs.readFileSync(path.join(root, 'deployments', 'local.json'), 'utf8')),
      ).chainId,
    ).toBe(31337);
    expect(loadDeployment('local', path.join(root, 'deployments')).hook).toBe(
      '0x' + '1'.repeat(40),
    );
    expect(tryLoadDeployment('nope', path.join(root, 'deployments'))).toBeUndefined();
    expect(() => loadDeployment('nope', path.join(root, 'deployments'))).toThrow();
    expect(addressesModule({})).toContain('undefined');
  });

  it('works with no abi/deployments directories', () => {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'tenure-gen-empty-'));
    const out = generateAll(root);
    expect(out['agent/src/abi/index.ts']).toContain('GENERATED');
  });

  it('committed ABI modules match abi/*.json (run `pnpm gen` after A re-exports an ABI)', () => {
    const root = repoRoot();
    const out = generateAll(root);
    const abiOnly = Object.fromEntries(Object.entries(out).filter(([k]) => /\/abi\//.test(k)));
    expect(checkAll(root, abiOnly)).toEqual([]);
  });
});
