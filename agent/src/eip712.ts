/** EIP-712 intent for `submitTarget` (PRD §7.14). Shared by the manager (B3.1) and the fixture generator. */
import { hashTypedData, type Address, type Hex } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';

export const INTENT_DOMAIN_NAME = 'Tenure';
export const INTENT_DOMAIN_VERSION = '1';

/** Anvil account #0 (deployer). Public test key, never a real key. */
export const ANVIL_TEST_KEY_0 =
  '0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80' as const;

/** Anvil account #1. Public test key, never a real key. */
export const ANVIL_TEST_KEY_1 =
  '0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d' as const;

export const targetTypes = {
  Target: [
    { name: 'strategyId', type: 'uint256' },
    { name: 'tickLower', type: 'int24' },
    { name: 'tickUpper', type: 'int24' },
    { name: 'coreWeightBps', type: 'uint16' },
    { name: 'nonce', type: 'uint64' },
    { name: 'deadline', type: 'uint64' },
  ],
} as const;

export interface TargetIntent {
  strategyId: bigint;
  tickLower: number;
  tickUpper: number;
  coreWeightBps: number;
  nonce: bigint;
  deadline: bigint;
}

export function intentDomain(chainId: number, verifyingContract: Address) {
  return {
    name: INTENT_DOMAIN_NAME,
    version: INTENT_DOMAIN_VERSION,
    chainId,
    verifyingContract,
  } as const;
}

export function intentDigest(chainId: number, hook: Address, message: TargetIntent): Hex {
  return hashTypedData({
    domain: intentDomain(chainId, hook),
    types: targetTypes,
    primaryType: 'Target',
    message,
  });
}

export async function signIntent(
  privateKey: Hex,
  chainId: number,
  hook: Address,
  message: TargetIntent,
): Promise<Hex> {
  return privateKeyToAccount(privateKey).signTypedData({
    domain: intentDomain(chainId, hook),
    types: targetTypes,
    primaryType: 'Target',
    message,
  });
}
