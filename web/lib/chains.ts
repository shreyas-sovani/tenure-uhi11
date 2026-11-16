import { defineChain } from 'viem';

export const anvilChain = defineChain({
  id: 31337,
  name: 'Anvil (local)',
  nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: { default: { http: [process.env.NEXT_PUBLIC_ANVIL_RPC ?? 'http://127.0.0.1:8545'] } },
  testnet: true,
});

export const ethereumSepolia = defineChain({
  id: 11155111,
  name: 'Ethereum Sepolia',
  nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: {
    default: {
      http: [
        process.env.NEXT_PUBLIC_ETH_SEPOLIA_RPC ?? 'https://ethereum-sepolia-rpc.publicnode.com',
      ],
    },
  },
  blockExplorers: { default: { name: 'Etherscan', url: 'https://sepolia.etherscan.io' } },
  testnet: true,
});

export const baseSepolia = defineChain({
  id: 84532,
  name: 'Base Sepolia',
  nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: {
    default: { http: [process.env.NEXT_PUBLIC_BASE_SEPOLIA_RPC ?? 'https://sepolia.base.org'] },
  },
  blockExplorers: { default: { name: 'Basescan', url: 'https://sepolia.basescan.org' } },
  testnet: true,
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
