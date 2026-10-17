'use client';

import Link from 'next/link';
import { PoolTable } from '@/components/pool-table';
import { shortAddr } from '@/lib/format';
import { useWorld } from '@/lib/use-world';

export default function PoolsPage() {
  const world = useWorld();
  return (
    <div className="space-y-6">
      <header className="space-y-2">
        <h1 className="text-2xl font-semibold">Pools</h1>
        <p className="max-w-2xl text-sm text-muted">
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
      {world.liveIds.length > 0 ? (
        <section className="space-y-2">
          <h2 className="text-sm font-semibold">On this chain</h2>
          <ul className="space-y-1 text-sm">
            {world.liveIds.map((id) => (
              <li key={id}>
                <Link className="num text-accent hover:underline" href={`/pool/${id}`}>
                  {shortAddr(id)}
                </Link>
              </li>
            ))}
          </ul>
        </section>
      ) : null}
      <PoolTable pools={world.pools} />
    </div>
  );
}
