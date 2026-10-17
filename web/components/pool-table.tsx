'use client';

import Link from 'next/link';
import { bps, feeTier, quote, tickToQuote } from '@/lib/format';
import { stageCounts, type PoolView } from '@/lib/world';
import { strategiesFor } from '@/lib/use-world';

export function PoolTable({ pools }: { pools: PoolView[] }) {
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
            const strategies = strategiesFor(p);
            const aum = strategies.reduce((s, x) => s + x.aum, 0);
            const counts = stageCounts(strategies);
            return (
              <tr key={p.id} className="border-t border-line">
                <td className="py-3 pr-4">
                  <Link href={`/pool/${p.id}`} className="font-medium text-accent hover:underline">
                    {p.label}
                  </Link>
                  <div className="text-xs text-muted">spacing {p.tickSpacing}</div>
                </td>
                <td className="num py-3 pr-4">{quote(tickToQuote(p.valuationTick))} USDC</td>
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
