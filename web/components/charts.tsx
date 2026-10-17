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
          <CartesianGrid stroke="#232a33" strokeDasharray="3 3" />
          <XAxis dataKey="epoch" stroke="#8b95a3" fontSize={11} />
          <YAxis
            stroke="#8b95a3"
            fontSize={11}
            tickFormatter={(v) => quote(Number(v), 0)}
            width={56}
          />
          <Tooltip
            contentStyle={{ background: '#12161b', border: '1px solid #232a33', fontSize: 12 }}
          />
          <Line
            type="monotone"
            dataKey="nav"
            name="NAV"
            stroke="#f5b94a"
            dot={false}
            strokeWidth={2}
          />
          <Line type="monotone" dataKey="benchmark" name="Benchmark" stroke="#60a5fa" dot={false} />
          <Line type="monotone" dataKey="hodl" name="HODL" stroke="#8b95a3" dot={false} />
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
          <CartesianGrid stroke="#232a33" strokeDasharray="3 3" />
          <XAxis dataKey="epoch" stroke="#8b95a3" fontSize={11} />
          <YAxis stroke="#8b95a3" fontSize={11} width={64} />
          <Tooltip
            contentStyle={{ background: '#12161b', border: '1px solid #232a33', fontSize: 12 }}
          />
          <Line type="stepAfter" dataKey="upper" name="Upper" stroke="#4ade80" dot={false} />
          <Line
            type="monotone"
            dataKey="price"
            name="Valuation tick"
            stroke="#f5b94a"
            dot={false}
            strokeWidth={2}
          />
          <Line type="stepAfter" dataKey="lower" name="Lower" stroke="#f87171" dot={false} />
        </LineChart>
      </ResponsiveContainer>
    </div>
  );
}
