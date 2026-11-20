import { describe, expect, it } from 'vitest';
import { hermesLatestUrl, parseHermesUpdate } from '../src/pyth/update';

describe('Hermes update', () => {
  it('builds the ETH/USD latest-price URL', () => {
    expect(hermesLatestUrl('0xabc')).toBe(
      'https://hermes.pyth.network/v2/updates/price/latest?ids[]=abc',
    );
  });

  it('reads the binary update and publish time', () => {
    const parsed = parseHermesUpdate({
      binary: { encoding: 'hex', data: ['abcd', '0x1234'] },
      parsed: [{ price: { price: '1', expo: -8, publish_time: 1795180000 } }],
    });
    expect(parsed.updateData).toEqual(['0xabcd', '0x1234']);
    expect(parsed.publishTime).toBe(1795180000);
  });

  it('rejects a body with no update bytes', () => {
    expect(() => parseHermesUpdate({ binary: { data: [] } })).toThrow(/binary data/);
  });
});
