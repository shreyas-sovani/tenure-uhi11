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
    <div className="overflow-x-auto rounded-md border border-line bg-panel">
      <table className="w-full min-w-[720px] text-left text-[15px]">
        <caption className="sr-only">Tenure pools</caption>
        <thead className="text-[13px] font-medium text-muted">
          <tr className="border-b border-line">
            <th className="py-3 pl-4 pr-4 font-medium">Pool</th>
            <th className="py-3 pr-4 font-medium">Valuation</th>
            <th className="py-3 pr-4 font-medium">Base fee</th>
            <th className="py-3 pr-4 font-medium">Epoch</th>
            <th className="py-3 pr-4 font-medium">AUM</th>
            <th className="py-3 pr-4 font-medium">Stages</th>
          </tr>
        </thead>
        <tbody>
          {pools.map((p) => {
            const rows = strategies(p.id);
            const price = pairPrice(p.valuationTick, p.token0, p.token1);
            const aum = rows.reduce((s, x) => s + x.aum, 0);
            const counts = stageCounts(rows);
            return (
              <tr key={p.id} className="border-t border-line transition-colors hover:bg-[#f2f5f6]">
                <td className="py-3.5 pl-4 pr-4">
                  <Link href={`/pool/${p.id}`} className="nav-link font-medium text-accent">
                    {p.label}
                  </Link>
                  <div className="mt-0.5 text-[13px] text-muted">spacing {p.tickSpacing}</div>
                </td>
                <td className="num py-3.5 pr-4">
                  {quote(price.price)} {price.label}
                  <div className="mt-0.5 text-[13px] text-muted">σ {quote(p.sigmaTicks)} ticks</div>
                </td>
                <td className="num py-3.5 pr-4">{feeTier(p.baseFee)}</td>
                <td className="num py-3.5 pr-4">
                  {p.epoch}
                  <span className="text-muted"> · {p.epochLength}s</span>
                </td>
                <td className="num py-3.5 pr-4">{quote(aum, 0)}</td>
                <td className="py-3.5 pr-4 text-[13px] text-muted">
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
