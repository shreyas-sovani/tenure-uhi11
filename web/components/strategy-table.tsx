'use client';

import Link from 'next/link';
import { StageBadge } from '@/components/stage-badge';
import { bps, quote } from '@/lib/format';
import type { StrategyView } from '@/lib/world';

export function StrategyTable({ rows }: { rows: StrategyView[] }) {
  return (
    <div className="overflow-x-auto rounded-md border border-line bg-panel">
      <table className="w-full min-w-[880px] whitespace-nowrap text-left text-[15px]">
        <caption className="sr-only">Strategies in this pool</caption>
        <thead className="text-[13px] font-medium text-muted">
          <tr className="border-b border-line">
            {['Strategy', 'Stage'].map((h) => (
              <th key={h} className="py-3 pl-4 pr-3 font-medium">
                {h}
              </th>
            ))}
            <th
              className="py-3 pr-3 font-medium"
              title="Recorded observations / required for the next stage"
            >
              Observations
            </th>
            {['Evidence', 'Max DD', 'AUM', 'Fee', 'League'].map((h) => (
              <th key={h} className="py-3 pr-3 font-medium last:pr-4">
                {h}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((s) => (
            <tr key={s.id} className="border-t border-line transition-colors hover:bg-[#f2f5f6]">
              <td className="py-3.5 pl-4 pr-3">
                <Link
                  href={`/strategy/${s.id}`}
                  className="nav-link font-medium text-fg hover:text-accent"
                >
                  {s.name}
                </Link>
              </td>
              <td className="py-3.5 pr-3">
                <StageBadge stage={s.stage} />
              </td>
              <td className="num py-3.5 pr-3">
                {s.n}
                <span className="text-muted">/{s.nRequired}</span>
              </td>
              <td className="num py-3.5 pr-3">
                {s.evidence.toFixed(2)}
                <span className="text-muted"> / {s.evidenceRequired.toFixed(2)}</span>
              </td>
              <td className="num py-3.5 pr-3">{bps(s.maxDdBps)}</td>
              <td className="num py-3.5 pr-3">{quote(s.aum, 0)}</td>
              <td className="num py-3.5 pr-3">{bps(s.feeBps)}</td>
              <td className="num py-3.5 pr-4">
                {s.leagueWeightBps ? bps(s.leagueWeightBps) : '—'}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
