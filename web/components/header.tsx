'use client';

import { ConnectButton } from '@rainbow-me/rainbowkit';
import { decideChainSwitch } from '@agent/ux/reasons';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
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
      className="rounded-sm border border-accent/60 bg-transparent px-2 py-1 text-xs font-medium text-accent transition-colors hover:bg-accent/10"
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
  const pathname = usePathname();
  return (
    <header className="nav-fixed fixed inset-x-0 top-0 z-10 border-b border-line bg-white">
      <div className="border-b border-line bg-panel-2 py-1.5 text-center text-xs text-fg">
        <span className="wrap block">Testnet only · mock tokens · not audited</span>
      </div>
      <div className="wrap flex h-14 items-center justify-between gap-4">
        <a className="skip-link" href="#top">
          Skip to content
        </a>
        <div className="flex min-w-0 items-center gap-6 sm:gap-8">
          <Link
            href="/"
            className="flex shrink-0 items-center gap-2 text-[20px] font-medium leading-none tracking-[-0.028em] text-fg"
          >
            <svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true">
              <circle cx="12" cy="12" r="8" fill="none" stroke="#0d7480" strokeWidth="3.5" />
            </svg>
            {PROJECT_NAME}
          </Link>
          <nav
            className="nav-desktop flex min-w-0 gap-4 overflow-x-auto whitespace-nowrap text-[15px] font-medium"
            aria-label="Primary"
          >
            {links.map((l) => (
              <Link
                key={l.href}
                href={l.href}
                className="nav-link inline-flex min-h-11 items-center text-fg hover:text-fg"
                aria-current={pathname === l.href ? 'page' : undefined}
              >
                {l.label}
              </Link>
            ))}
          </nav>
        </div>
        <div className="flex shrink-0 items-center gap-2">
          <ChainSwitch />
          <ConnectButton.Custom>
            {({ account, chain, openAccountModal, openChainModal, openConnectModal, mounted }) => {
              const connected = mounted && account && chain;
              return (
                <div aria-hidden={!mounted} className="flex">
                  {connected && (
                    <button
                      type="button"
                      onClick={openChainModal}
                      className="inline-flex min-h-11 items-center gap-1 rounded-sm px-2 text-xs font-medium text-fg"
                    >
                      {chain.iconUrl && (
                        // eslint-disable-next-line @next/next/no-img-element
                        <img alt="" src={chain.iconUrl} className="h-4 w-4" />
                      )}
                      {chain.name}
                    </button>
                  )}
                  <button
                    type="button"
                    onClick={connected ? openAccountModal : openConnectModal}
                    className="inline-flex min-h-11 items-center rounded-sm border border-line bg-transparent px-3 text-sm font-medium text-fg transition-colors hover:bg-panel-2"
                  >
                    {connected ? account.displayName : 'Connect wallet'}
                  </button>
                </div>
              );
            }}
          </ConnectButton.Custom>
        </div>
      </div>
      {/* the phone nav row: its own 44px-tall line of links under the main row */}
      <nav
        className="nav-mobile items-center justify-around gap-2 overflow-x-auto whitespace-nowrap border-t border-line py-1 text-[15px] font-medium"
        aria-label="Primary mobile"
      >
        {links.map((l) => (
          <Link
            key={l.href}
            href={l.href}
            className="nav-link inline-flex min-h-11 shrink-0 items-center text-fg"
            aria-current={pathname === l.href ? 'page' : undefined}
          >
            {l.label}
          </Link>
        ))}
      </nav>
    </header>
  );
}
