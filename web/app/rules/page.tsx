'use client';

import { useState } from 'react';
import { bps, feeTier } from '@/lib/format';
import { useWorld } from '@/lib/use-world';
import { mockPools } from '@/lib/world';

export default function RulesPage() {
  const world = useWorld();
  const options = [
    ...(world.live ? world.pools.map((pool) => ({ pool, source: 'chain' as const })) : []),
    ...mockPools().map((pool) => ({ pool, source: 'demo' as const })),
  ];
  const [id, setId] = useState<string | null>(null);
  const selected = options.find((o) => o.pool.id === id) ?? options[0]!;
  const pool = selected.pool;
  const L = pool.ladder;
  const P = pool.policy;
  return (
    <main id="top" className="mx-auto max-w-6xl space-y-6 px-4 pb-16 pt-[120px] max-sm:pt-[156px]">
      <header className="space-y-2">
        <h1 className="text-[30px] font-medium leading-tight tracking-[-0.028em]">Rules</h1>
        <p className="max-w-2xl text-[15px] leading-relaxed text-muted">
          Every number below is the selected pool&apos;s config.
          {selected.source === 'chain'
            ? ' This pool was read from getPool.'
            : ' This pool is the demo book.'}
        </p>
        <label className="block pt-1 text-sm">
          Pool
          <select
            className="ml-3 h-11 border-b-2 border-line bg-transparent px-1 text-sm font-medium text-fg transition-colors hover:border-accent focus:border-accent"
            value={pool.id}
            onChange={(e) => setId(e.target.value)}
          >
            {options.map((o) => (
              <option key={`${o.source}-${o.pool.id}`} value={o.pool.id}>
                {o.pool.label}
                {o.source === 'demo' ? ' (demo book)' : ''}
              </option>
            ))}
          </select>
        </label>
      </header>
      <section className="rounded-md border border-line bg-panel p-5 text-[15px]">
        <h2 className="font-semibold">Ladder</h2>
        <div className="mt-1 divide-y divide-line">
          <p className="py-3 leading-relaxed">
            Shadow → Seeded needs n ≥ <span className="num">{L.n1}</span>, evidence t ≥{' '}
            <span className="num">{L.t1}</span> +{' '}
            <span className="num">{L.kDeflateBps / 10000}</span> · log2(shadows), drawdown ≤{' '}
            <span className="num">{bps(L.d1)}</span>, consistency ≥{' '}
            <span className="num">{bps(L.c1)}</span>, and a bond of{' '}
            <span className="num">{L.bMin}</span> quote.
          </p>
          <p className="py-3 leading-relaxed">
            Seeded → Funded needs n ≥ <span className="num">{L.n2}</span>, t ≥{' '}
            <span className="num">{L.t2}</span>, drawdown ≤ <span className="num">{bps(L.d2)}</span>
            .
          </p>
          <p className="py-3 leading-relaxed">
            Freeze when drawdown ≥ <span className="num">{bps(L.dKill)}</span>
            {L.tKill === 0 ? '' : ` or windowed evidence < ${L.tKill} over ${L.wKill} observations`}
            . Slash <span className="num">{bps(L.slashBps)}</span> of the bond at drawdown{' '}
            <span className="num">{bps(L.dSlash)}</span>. Retire a shadow that is still ineligible
            at n = <span className="num">{L.nMax}</span>. Registration bond{' '}
            <span className="num">{L.bondReg}</span> quote, 10% burned on retire. Unbond cooldown{' '}
            <span className="num">{L.bondCooldown}</span>s.
          </p>
        </div>
        <h2 className="pt-4 font-semibold">Policy and fees</h2>
        <p className="mt-1 leading-relaxed">
          Width between <span className="num">{P.minWidth}</span> and{' '}
          <span className="num">{P.maxWidth}</span> ticks, mid within{' '}
          <span className="num">{P.maxOffset}</span> of the valuation tick, cooldown{' '}
          <span className="num">{P.minTargetInterval}</span>s. Base fee{' '}
          <span className="num">{feeTier(pool.baseFee)}</span>, performance fee cap{' '}
          <span className="num">{bps(pool.perfFeeCapBps)}</span>, curator cut{' '}
          <span className="num">{bps(pool.curatorCutBps)}</span>. Epoch{' '}
          <span className="num">{pool.epochLength}</span>s, valuation is the mean of{' '}
          <span className="num">{pool.kTwap}</span> block-open ticks. League cap{' '}
          <span className="num">{bps(pool.leagueCapBps)}</span>, turnover{' '}
          <span className="num">{bps(pool.leagueTurnoverBps)}</span> per rebalance.
        </p>
        <h2 className="pt-4 font-semibold">Formulas</h2>
        <pre className="mt-3 overflow-x-auto bg-fg p-4 font-mono text-[13px] leading-6 text-ink">{`α = r_strategy − r_benchmark
t = mean(α) · √n / std(α)
R' = R · (1 + r_strategy) / (1 + r_benchmark)
feeShares = totalShares · (R − hwm) / R · ${pool.perfFeeCapBps} / 10000    when R > hwm
deflatedT1 = ${L.t1} + ${L.kDeflateBps}/10000 · floor(log2(shadows))`}</pre>
      </section>
    </main>
  );
}
