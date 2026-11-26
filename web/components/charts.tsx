'use client';

import {
  CartesianGrid,
  Line,
  LineChart,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts';
import { quote } from '@/lib/format';
import type { ObsView } from '@/lib/world';

/** One colour map for every chart in the app (light palette, cool-white-slate). */
export const CHART_COLORS = {
  grid: '#d7dee2',
  axis: '#5d6b72',
  accent: '#0d7480',
  seeded: '#0369a1',
  funded: '#047857',
  frozen: '#b91c1c',
  shadow: '#5d6b72',
  panel: '#ffffff',
} as const;

export function NavChart({ history }: { history: ObsView[] }) {
  const data = history.map((h) => ({
    epoch: h.epoch,
    nav: Number(h.nav.toFixed(2)),
    benchmark: Number(h.benchmark.toFixed(2)),
    hodl: Number(h.hodl.toFixed(2)),
  }));
  return (
    <div className="h-64" role="img" aria-label="NAV versus benchmark versus HODL">
      <ResponsiveContainer width="100%" height="100%">
        <LineChart data={data} margin={{ top: 8, right: 8, left: 0, bottom: 0 }}>
          <CartesianGrid stroke={CHART_COLORS.grid} strokeDasharray="3 3" />
          <XAxis dataKey="epoch" stroke={CHART_COLORS.axis} fontSize={11} />
          <YAxis
            stroke={CHART_COLORS.axis}
            fontSize={11}
            tickFormatter={(v) => quote(Number(v), 0)}
            width={56}
          />
          <Tooltip
            contentStyle={{
              background: CHART_COLORS.panel,
              border: `1px solid ${CHART_COLORS.grid}`,
              fontSize: 12,
            }}
          />
          <Line
            type="monotone"
            dataKey="nav"
            name="NAV"
            stroke={CHART_COLORS.accent}
            dot={false}
            strokeWidth={2}
          />
          <Line
            type="monotone"
            dataKey="benchmark"
            name="Benchmark"
            stroke={CHART_COLORS.seeded}
            dot={false}
          />
          <Line
            type="monotone"
            dataKey="hodl"
            name="HODL"
            stroke={CHART_COLORS.shadow}
            dot={false}
          />
        </LineChart>
      </ResponsiveContainer>
    </div>
  );
}

export function RangeChart({ history }: { history: ObsView[] }) {
  const data = history.map((h) => ({
    epoch: h.epoch,
    price: h.valTick,
    lower: h.lower,
    upper: h.upper,
  }));
  return (
    <div className="h-48" role="img" aria-label="Range against valuation tick">
      <ResponsiveContainer width="100%" height="100%">
        <LineChart data={data} margin={{ top: 8, right: 8, left: 0, bottom: 0 }}>
          <CartesianGrid stroke={CHART_COLORS.grid} strokeDasharray="3 3" />
          <XAxis dataKey="epoch" stroke={CHART_COLORS.axis} fontSize={11} />
          <YAxis stroke={CHART_COLORS.axis} fontSize={11} width={64} />
          <Tooltip
            contentStyle={{
              background: CHART_COLORS.panel,
              border: `1px solid ${CHART_COLORS.grid}`,
              fontSize: 12,
            }}
          />
          <Line
            type="stepAfter"
            dataKey="upper"
            name="Upper"
            stroke={CHART_COLORS.funded}
            dot={false}
          />
          <Line
            type="monotone"
            dataKey="price"
            name="Valuation tick"
            stroke={CHART_COLORS.accent}
            dot={false}
            strokeWidth={2}
          />
          <Line
            type="stepAfter"
            dataKey="lower"
            name="Lower"
            stroke={CHART_COLORS.frozen}
            dot={false}
          />
        </LineChart>
      </ResponsiveContainer>
    </div>
  );
}
