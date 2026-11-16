import { connectorsForWallets } from '@rainbow-me/rainbowkit';
import { injectedWallet, rainbowWallet, walletConnectWallet } from '@rainbow-me/rainbowkit/wallets';
import { createConfig, http } from 'wagmi';
import { PROJECT_NAME } from './brand';
import { anvilChain, baseSepolia, defaultChainId, ethereumSepolia } from './chains';

const projectId = process.env.NEXT_PUBLIC_WALLETCONNECT_PROJECT_ID;

// Without a WalletConnect project id the app still works with any injected wallet (H5.2 default).
const wallets = projectId ? [injectedWallet, rainbowWallet, walletConnectWallet] : [injectedWallet];

const connectors = connectorsForWallets([{ groupName: 'Wallets', wallets }], {
  appName: PROJECT_NAME,
  projectId: projectId ?? 'injected-only',
});

const allChains = [ethereumSepolia, anvilChain, baseSepolia] as const;
const preferredId = defaultChainId();
const preferred = allChains.find((c) => c.id === preferredId) ?? ethereumSepolia;
const chains = [preferred, ...allChains.filter((c) => c.id !== preferred.id)] as unknown as [
  typeof ethereumSepolia,
  ...typeof allChains,
];

export const wagmiConfig = createConfig({
  chains,
  connectors,
  transports: {
    [ethereumSepolia.id]: http(),
    [anvilChain.id]: http(),
    [baseSepolia.id]: http(),
  },
  ssr: true,
});
