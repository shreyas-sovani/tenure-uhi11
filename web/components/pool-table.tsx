'use client';

import Link from 'next/link';
import { bps, feeTier, pairPrice, quote } from '@/lib/format';
import { stageCounts, type PoolView, type StrategyView } from '@/lib/world';

export function PoolTable({
  pools,
  strategies,
}: {
  pools: PoolView[];
  strategies: (poolId: PoolView['id']) => StrategyView[];
}) {
  return (
    <div className="overflow-x-auto">
      <table className="w-full min-w-[720px] text-left text-sm">
        <caption className="sr-only">Tenure pools</caption>
        <thead className="text-xs uppercase tracking-wide text-muted">
          <tr>
            <th className="py-2 pr-4 font-medium">Pool</th>
            <th className="py-2 pr-4 font-medium">Valuation</th>
            <th className="py-2 pr-4 font-medium">Base fee</th>
            <th className="py-2 pr-4 font-medium">Epoch</th>
            <th className="py-2 pr-4 font-medium">AUM</th>
            <th className="py-2 font-medium">Stages</th>
          </tr>
        </thead>
        <tbody>
          {pools.map((p) => {
            const rows = strategies(p.id);
            const price = pairPrice(p.valuationTick, p.token0, p.token1);
            const aum = rows.reduce((s, x) => s + x.aum, 0);
            const counts = stageCounts(rows);
            return (
              <tr key={p.id} className="border-t border-line">
                <td className="py-3 pr-4">
                  <Link href={`/pool/${p.id}`} className="font-medium text-accent hover:underline">
                    {p.label}
                  </Link>
                  <div className="text-xs text-muted">spacing {p.tickSpacing}</div>
                </td>
                <td className="num py-3 pr-4">
                  {quote(price.price)} {price.label}
                  <div className="text-xs text-muted">σ {quote(p.sigmaTicks)} ticks</div>
                </td>
                <td className="num py-3 pr-4">{feeTier(p.baseFee)}</td>
                <td className="num py-3 pr-4">
                  {p.epoch}
                  <span className="text-muted"> · {p.epochLength}s</span>
                </td>
                <td className="num py-3 pr-4">{quote(aum, 0)}</td>
                <td className="py-3 text-xs text-muted">
                  {counts.Funded} funded · {counts.Seeded} seeded · {counts.Shadow} shadow ·{' '}
                  {counts.Frozen} frozen
                </td>
              </tr>
            );
          })}
        </tbody>
      </table>
      <p className="sr-only">Fees shown as {bps(3000)} means 0.30 percent.</p>
    </div>
  );
}
