import { describe, expect, it } from 'vitest';
import { backtestDeclaration } from '../src/register';
import { hermesLatestUrl, hermesRequestHeaders, parseHermesUpdate } from '../src/pyth/update';

describe('backtest declaration', () => {
  it('stores a zero hash when the manager declares nothing', () => {
    expect(backtestDeclaration({})).toEqual({
      backtestHash: `0x${'0'.repeat(64)}`,
      claimedAlphaBps: 0,
      claimedDDBps: 0,
    });
  });

  it('keeps a bytes32 hash and integer claims', () => {
    const hash = `0x${'ab'.repeat(32)}`;
    expect(backtestDeclaration({ hash, alpha: '150', dd: '400' })).toEqual({
      backtestHash: hash,
      claimedAlphaBps: 150,
      claimedDDBps: 400,
    });
  });

  it('rejects a short hash', () => {
    expect(() => backtestDeclaration({ hash: '0xabc' })).toThrow(/bytes32/);
  });
});

describe('Hermes update', () => {
  it('sends the API key as a bearer token and not in the URL', () => {
    const headers = hermesRequestHeaders({ pyth_api_key: 'secret-key' });
    expect(headers.authorization).toBe('Bearer secret-key');
    expect(headers['user-agent']).toBe('tenure-keeper');
    expect(hermesLatestUrl()).not.toContain('secret-key');
    expect(hermesRequestHeaders({}).authorization).toBeUndefined();
  });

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
