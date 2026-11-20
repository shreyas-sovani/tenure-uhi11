'use client';

import { ConnectButton } from '@rainbow-me/rainbowkit';
import { decideChainSwitch } from '@agent/ux/reasons';
import Link from 'next/link';
import { useAccount, useChainId, useSwitchChain } from 'wagmi';
import { PROJECT_NAME } from '@/lib/brand';
import { defaultChainId } from '@/lib/chains';

function ChainSwitch() {
  const { isConnected, chainId: connectedChainId } = useAccount();
  const activeChainId = useChainId();
  // useChainId() stays on the configured chain when the wallet is on an unsupported network.
  const chainId = isConnected && connectedChainId !== undefined ? connectedChainId : activeChainId;
  const expected = defaultChainId();
  const { switchChain } = useSwitchChain();
  const decision = decideChainSwitch(isConnected, chainId, expected);
  if (!decision.show) return null;
  return (
    <button
      type="button"
      className="rounded-sm border border-accent px-2 py-1 text-xs text-accent"
      onClick={() => switchChain({ chainId: expected })}
    >
      {decision.label}
    </button>
  );
}

const links = [
  { href: '/pools', label: 'Pools' },
  { href: '/manage', label: 'Manage' },
  { href: '/rules', label: 'Rules' },
  { href: '/admin', label: 'Admin' },
];

export function Header() {
  return (
    <header className="border-b border-line bg-panel/60 backdrop-blur">
      <div className="mx-auto flex max-w-6xl items-center justify-between gap-4 px-4 py-3">
        <div className="flex min-w-0 items-center gap-4 sm:gap-8">
          <Link href="/" className="shrink-0 text-lg font-semibold tracking-tight text-accent">
            {PROJECT_NAME}
          </Link>
          <nav
            className="flex min-w-0 gap-4 overflow-x-auto whitespace-nowrap text-sm text-muted"
            aria-label="Primary"
          >
            {links.map((l) => (
              <Link key={l.href} href={l.href} className="hover:text-fg">
                {l.label}
              </Link>
            ))}
          </nav>
        </div>
        <div className="flex shrink-0 items-center gap-2">
          <ChainSwitch />
          <ConnectButton chainStatus="icon" showBalance={false} />
        </div>
      </div>
    </header>
  );
}
