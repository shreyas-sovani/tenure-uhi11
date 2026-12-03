import { defineChain, serializeTransaction } from 'viem';
import { baseSepolia as baseSepoliaChain, sepolia } from 'viem/chains';

export const anvilChain = defineChain({
  id: 31337,
  name: 'Anvil (local)',
  nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: { default: { http: [process.env.NEXT_PUBLIC_ANVIL_RPC ?? 'http://127.0.0.1:8545'] } },
  testnet: true,
});

const sepoliaRpc =
  process.env.NEXT_PUBLIC_ETH_SEPOLIA_RPC ?? 'https://ethereum-sepolia-rpc.publicnode.com';

/**
 * Built from viem's Sepolia so wallets see the canonical chain, including a
 * serializer that can carry an EIP-7702 authorization. The curator account is
 * delegated; a hand-rolled chain makes MetaMask reject the send.
 */
export const ethereumSepolia = defineChain({
  ...sepolia,
  rpcUrls: { default: { http: [sepoliaRpc] } },
  serializers: { transaction: serializeTransaction },
});

const baseSepoliaRpc = process.env.NEXT_PUBLIC_BASE_SEPOLIA_RPC ?? 'https://sepolia.base.org';

export const baseSepolia = defineChain({
  ...baseSepoliaChain,
  rpcUrls: { default: { http: [baseSepoliaRpc] } },
});

export const supportedChains = [ethereumSepolia, anvilChain, baseSepolia] as const;

export function defaultChainId(): number {
  const raw = process.env.NEXT_PUBLIC_CHAIN_ID;
  const id = raw ? Number(raw) : ethereumSepolia.id;
  return supportedChains.some((c) => c.id === id) ? id : ethereumSepolia.id;
}

export function explorerTx(chainId: number, hash: string): string | undefined {
  const chain = supportedChains.find((c) => c.id === chainId);
  const base = chain?.blockExplorers?.default.url;
  return base ? `${base}/tx/${hash}` : undefined;
}
