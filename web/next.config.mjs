import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));

// Vercel root directory is `web`. Production only updates from a push to main.

/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  eslint: { ignoreDuringBuilds: true },
  // Monorepo: let the web app read ../fixtures, ../deployments at build time.
  outputFileTracingRoot: path.join(here, '..'),
  webpack: (config) => {
    config.resolve.alias = { ...config.resolve.alias, '@agent': path.join(here, '../agent/src') };
    config.resolve.fallback = { ...config.resolve.fallback, fs: false };
    config.externals.push('pino-pretty', 'lokijs', 'encoding');
    return config;
  },
};

export default nextConfig;
