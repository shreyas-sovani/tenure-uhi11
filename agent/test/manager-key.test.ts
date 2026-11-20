import { describe, expect, it } from 'vitest';
import { normalizePrivateKey, resolveOperatorKey, withAddressLock } from '../src/commands/manager';
import { parseDurationMs } from '../src/duration';
import { ANVIL_TEST_KEY_1 } from '../src/eip712';

describe('durations', () => {
  it('treats a bare number as seconds and accepts a unit suffix', () => {
    expect(parseDurationMs('30')).toBe(30_000);
    expect(parseDurationMs('30s')).toBe(30_000);
    expect(parseDurationMs('15s')).toBe(15_000);
    expect(parseDurationMs('2m')).toBe(120_000);
    expect(parseDurationMs('250ms')).toBe(250);
  });
});

describe('manager keys', () => {
  it('prefixes a 64-character hex key', () => {
    const raw = '11'.repeat(32);
    expect(normalizePrivateKey(raw)).toBe(`0x${raw}`);
  });

  it('does not fall back to the flow key for a named env', () => {
    expect(() =>
      resolveOperatorKey(
        { FLOW_PRIVATE_KEY: '22'.repeat(32) },
        'https://example',
        'OPERATOR2_PRIVATE_KEY',
      ),
    ).toThrow('set OPERATOR2_PRIVATE_KEY');
  });

  it('falls back to the flow key only for the default env', () => {
    const flow = '33'.repeat(32);
    expect(resolveOperatorKey({ FLOW_PRIVATE_KEY: flow }, 'https://example')).toBe(`0x${flow}`);
  });

  it('uses the anvil key on localhost when no env is set', () => {
    expect(resolveOperatorKey({}, 'http://127.0.0.1:8545')).toBe(ANVIL_TEST_KEY_1);
  });

  it('serializes sends for one address', async () => {
    let active = 0;
    let max = 0;
    const run = () =>
      withAddressLock('0x00000000000000000000000000000000000000ab', async () => {
        active += 1;
        max = Math.max(max, active);
        await new Promise((resolve) => setTimeout(resolve, 40));
        active -= 1;
      });
    await Promise.all([run(), run(), run()]);
    expect(max).toBe(1);
  });
});
