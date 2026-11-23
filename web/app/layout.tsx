import type { Metadata, Viewport } from 'next';
import type { ReactNode } from 'react';
import { Header } from '@/components/header';
import { Providers } from './providers';
import './globals.css';

export const metadata: Metadata = {
  metadataBase: new URL('https://tenure-chi-five.vercel.app'),
  title: 'Tenure: a prop firm for liquidity providers',
  description:
    'Liquidity managers prove skill on live flow and earn capital by beating a passive twin; depositors hold the League of Funded strategies.',
  openGraph: {
    title: 'Tenure: a prop firm for liquidity providers',
    description: 'A prop firm for liquidity providers, enforced by a Uniswap v4 hook.',
    type: 'website',
    images: ['/share.jpg'],
  },
  twitter: {
    card: 'summary_large_image',
    title: 'Tenure: a prop firm for liquidity providers',
    description: 'A prop firm for liquidity providers, enforced by a Uniswap v4 hook.',
    images: ['/share.jpg'],
  },
  other: {
    'page-type': 'software',
    'site-kind': 'software',
  },
};

export const viewport: Viewport = {
  width: 'device-width',
  initialScale: 1,
  viewportFit: 'cover',
  themeColor: '#f7f9fa',
};

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en" data-radius="sharp" data-buttons="solid">
      <head>
        <link rel="preconnect" href="https://fonts.googleapis.com" />
        <link rel="preconnect" href="https://fonts.gstatic.com" crossOrigin="anonymous" />
        <link
          rel="stylesheet"
          href="https://fonts.googleapis.com/css2?family=Instrument+Sans:wdth,wght@75..100,400..700&family=DM+Mono:wght@400;500&display=swap"
        />
        {/* taste-skill kit, starter load order (after globals.css, which the
            bundler inlines ahead of these in the document). Never edit these. */}
        <link rel="stylesheet" href="/assets/system.css" />
        <link rel="stylesheet" href="/assets/ui/cards.css" />
        <link rel="stylesheet" href="/assets/motion/motion.css" />
        <link rel="stylesheet" href="/assets/backgrounds/backgrounds.css" />
        <link rel="stylesheet" href="/assets/layout/layout.css" />
        <link rel="stylesheet" href="/assets/icons/icon.css" />
      </head>
      <body className="min-h-screen">
        <Providers>
          {/* the fixed top stack: notice strip + nav live inside the Header
              (the kit's fixed-nav convention; the landing hero starts at y 0) */}
          <Header />
          {children}
        </Providers>
        <script type="module" src="/assets/system.js" />
        <script type="module" src="/assets/motion/motion.js" />
      </body>
    </html>
  );
}
