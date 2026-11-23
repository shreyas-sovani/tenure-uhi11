'use client';

import { Cell, Pie, PieChart, ResponsiveContainer, Tooltip } from 'recharts';
import { CHART_COLORS } from '@/components/charts';
import { bps, quote } from '@/lib/format';
import type { LeagueView } from '@/lib/world';

const COLORS = [
  CHART_COLORS.accent,
  CHART_COLORS.seeded,
  CHART_COLORS.funded,
  CHART_COLORS.frozen,
  CHART_COLORS.shadow,
];

export function LeagueCard({ league }: { league: LeagueView }) {
  const sum = league.weights.reduce((s, w) => s + w.bps, 0);
  const data = league.weights.map((w) => ({ name: w.name, value: w.bps }));
  if (data.length === 0) {
    return (
      <section className="rounded-md border border-line bg-panel p-4" aria-label="League">
        <h2 className="text-sm font-semibold">League</h2>
        <p className="mt-2 text-sm text-muted">
          No League weights in this view. Last rebalance epoch{' '}
          <span className="num">{league.lastRebalanceEpoch}</span>.
        </p>
      </section>
    );
  }
  return (
    <section className="rounded-md border border-line bg-panel p-4" aria-label="League">
      <div className="flex items-baseline justify-between gap-4">
        <h2 className="text-sm font-semibold">League</h2>
        <p className="num text-sm text-muted">
          NAV {quote(league.nav, 0)} USDC · rebalanced epoch {league.lastRebalanceEpoch}
        </p>
      </div>
      <div className="mt-2 h-48">
        <ResponsiveContainer width="100%" height="100%">
          <PieChart>
            <Pie
              data={data}
              dataKey="value"
              nameKey="name"
              innerRadius={48}
              outerRadius={72}
              stroke={CHART_COLORS.panel}
            >
              {data.map((d, i) => (
                <Cell key={d.name} fill={COLORS[i % COLORS.length]} />
              ))}
            </Pie>
            <Tooltip formatter={(v) => bps(Number(v))} />
          </PieChart>
        </ResponsiveContainer>
      </div>
      <ul className="space-y-1 text-sm">
        {league.weights.map((w) => (
          <li key={w.id} className="flex justify-between">
            <span>{w.name}</span>
            <span className="num">{bps(w.bps)}</span>
          </li>
        ))}
      </ul>
      <p className="mt-2 text-xs text-muted">Weights sum to {bps(sum)}.</p>
    </section>
  );
}
