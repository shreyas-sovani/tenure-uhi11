import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));

/** Repository root (agent/src → ../..). Override with TENURE_ROOT for tests. */
export function repoRoot(): string {
  return process.env.TENURE_ROOT ?? path.resolve(here, '..', '..');
}

export const fixturesDir = (): string => path.join(repoRoot(), 'fixtures');
export const dataDir = (): string => path.join(repoRoot(), 'data');
export const abiDir = (): string => path.join(repoRoot(), 'abi');
export const deploymentsDir = (): string => path.join(repoRoot(), 'deployments');
