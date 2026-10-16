import type { Metadata } from 'next';
import type { ReactNode } from 'react';
import { Header } from '@/components/header';
import { PROJECT_NAME, PROJECT_TAGLINE } from '@/lib/brand';
import { Providers } from './providers';
import './globals.css';

export const metadata: Metadata = {
  title: `${PROJECT_NAME} · LP managers earn AUM`,
  description: PROJECT_TAGLINE,
};

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en">
      <body className="min-h-screen">
        <Providers>
          <div className="border-b border-accent/30 bg-accent/10 px-4 py-1 text-center text-xs text-accent">
            Testnet only · mock tokens · not audited
          </div>
          <Header />
          <main className="mx-auto max-w-6xl px-4 py-8">{children}</main>
        </Providers>
      </body>
    </html>
  );
}
