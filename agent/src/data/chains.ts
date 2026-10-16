import type { Address } from 'viem';

export type DataChain = 'unichain' | 'base';

export interface DataChainConfig {
  name: DataChain;
  chainId: number;
  rpcEnv: string;
  rpc: string;
  poolManager: Address;
  usdc: Address;
  /** First block worth scanning for pool creation (v4 launch). */
  scanFrom: bigint;
  /** Max blocks per eth_getLogs the public RPC accepts. */
  maxLogRange: bigint;
}

export const DATA_CHAINS: Record<DataChain, DataChainConfig> = {
  unichain: {
    name: 'unichain',
    chainId: 130,
    rpcEnv: 'UNICHAIN_MAINNET_RPC',
    rpc: 'https://mainnet.unichain.org',
    poolManager: '0x1f98400000000000000000000000000000000004',
    usdc: '0x078D782b760474a361dDA0AF3839290b0EF57AD6',
    scanFrom: 0n,
    maxLogRange: 10_000n,
  },
  base: {
    name: 'base',
    chainId: 8453,
    rpcEnv: 'BASE_MAINNET_RPC',
    rpc: 'https://base.gateway.tenderly.co',
    poolManager: '0x498581fF718922c3f8e6A244956aF099B2652b2b',
    usdc: '0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913',
    scanFrom: 25_000_000n,
    maxLogRange: 1_000n,
  },
};

export function chainConfig(name: string): DataChainConfig {
  const c = (DATA_CHAINS as Record<string, DataChainConfig | undefined>)[name];
  if (!c) throw new Error(`unknown chain "${name}" (use unichain | base)`);
  return { ...c, rpc: process.env[c.rpcEnv] ?? c.rpc };
}
