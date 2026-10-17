'use client';

import { ConnectButton } from '@rainbow-me/rainbowkit';
import Link from 'next/link';
import { PROJECT_NAME } from '@/lib/brand';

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
        <ConnectButton chainStatus="icon" showBalance={false} />
      </div>
    </header>
  );
}
