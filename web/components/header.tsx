'use client';

import { ConnectButton } from '@rainbow-me/rainbowkit';
import { decideChainSwitch } from '@agent/ux/reasons';
import Link from 'next/link';
import { useAccount, useChainId, useSwitchChain } from 'wagmi';
import { PROJECT_NAME } from '@/lib/brand';
import { defaultChainId } from '@/lib/chains';

function ChainSwitch() {
  const { isConnected } = useAccount();
  const chainId = useChainId();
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
        <div className="flex items-center gap-8">
          <Link href="/" className="text-lg font-semibold tracking-tight text-accent">
            {PROJECT_NAME}
          </Link>
          <nav className="flex flex-wrap gap-4 text-sm text-muted" aria-label="Primary">
            {links.map((l) => (
              <Link key={l.href} href={l.href} className="hover:text-fg">
                {l.label}
              </Link>
            ))}
          </nav>
        </div>
        <div className="flex items-center gap-2">
          <ChainSwitch />
          <ConnectButton chainStatus="icon" showBalance={false} />
        </div>
      </div>
    </header>
  );
}
