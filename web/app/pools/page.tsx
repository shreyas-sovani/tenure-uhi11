'use client';

import { PoolTable } from '@/components/pool-table';
import { useWorld } from '@/lib/use-world';

export default function PoolsPage() {
  const world = useWorld();
  return (
    <main id="top" className="mx-auto max-w-6xl space-y-6 px-4 pb-16 pt-[120px] max-sm:pt-[156px]">
      <header className="space-y-2">
        <h1 className="text-[30px] font-medium leading-tight tracking-[-0.028em]">Pools</h1>
        <p className="max-w-2xl text-[15px] leading-relaxed text-muted">
          Each pool is a v4 pair whose liquidity is owned by the hook. Depositors follow a strategy
          or the League.
        </p>
      </header>
      {world.banner ? (
        <p
          className="rounded-sm border border-accent/40 bg-accent/10 px-3 py-2 text-sm text-accent"
          role="status"
        >
          {world.banner}
        </p>
      ) : null}
      {world.live ? (
        <p className="text-sm text-muted">Rows are this chain&apos;s getPool and getStrategy.</p>
      ) : null}
      <PoolTable pools={world.pools} strategies={world.strategies} />
    </main>
  );
}
