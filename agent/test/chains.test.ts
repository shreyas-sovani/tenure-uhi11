import { describe, expect, it } from 'vitest';
import { baseSepolia, ethereumSepolia } from '../../web/lib/chains';
import { isEip7702ChainError } from '../../web/lib/tx-error';

describe('sepolia chain', () => {
  it('keeps the canonical chain id and a transaction serializer', () => {
    expect(ethereumSepolia.id).toBe(11155111);
    expect(ethereumSepolia.name).toBe('Sepolia');
    expect(typeof ethereumSepolia.serializers?.transaction).toBe('function');
    expect(ethereumSepolia.rpcUrls.default.http[0]).toMatch(/^https:\/\//);
    expect(baseSepolia.id).toBe(84532);
    expect(typeof baseSepolia.serializers?.transaction).toBe('function');
  });

  it('recognises the MetaMask EIP-7702 chain error', () => {
    expect(
      isEip7702ChainError(
        new Error('The contract function "fastTrack" reverted: Chain does not support EIP-7702'),
      ),
    ).toBe(true);
    expect(isEip7702ChainError(new Error('WrongStage'))).toBe(false);
  });
});
