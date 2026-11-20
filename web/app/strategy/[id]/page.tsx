'use client';

import { useParams } from 'next/navigation';
import { BondBadge } from '@/components/bond-badge';
import { CapitalPanel } from '@/components/capital-panel';
import { NavChart, RangeChart } from '@/components/charts';
import { FeeTimeline } from '@/components/fee-timeline';
import { Meter } from '@/components/meter';
import { StageBadge } from '@/components/stage-badge';
import { SwitchLog } from '@/components/switch-log';
import { divergence } from '@agent/ux/reasons';
import { bps, pairPrice, quote, shortAddr, tickToQuote } from '@/lib/format';
import { quoteDecimalsOf } from '@/lib/chain-view';
import { useLiveHistory } from '@/lib/use-history';
import { useWorld } from '@/lib/use-world';
import { findStrategy, mockStrategies } from '@/lib/world';

export default function StrategyPage() {
  const params = useParams<{ id: string }>();
  const world = useWorld();
  const lookedUp = world.loading
    ? undefined
    : (world.strategyById(params.id) ?? (world.live ? undefined : findStrategy(params.id)));
  const poolForHistory = lookedUp
    ? world.pools.find((p) => p.id.toLowerCase() === lookedUp.poolId.toLowerCase())
    : undefined;
  const chain = useLiveHistory(
    lookedUp?.id ?? '0',
    Boolean(world.live && lookedUp),
    poolForHistory ? quoteDecimalsOf(poolForHistory) : 6,
  );
  const strategy = lookedUp
    ? {
        ...lookedUp,
        ...(chain.ladder ?? {}),
        history: world.live ? chain.history : lookedUp.history,
      }
    : undefined;
  if (world.loading && !strategy) {
    return (
      <p className="text-sm text-muted" role="status">
        Reading getStrategy.
      </p>
    );
  }
  if (!strategy) {
    return (
      <p className="text-sm text-muted" role="status">
        No strategy with that id on this chain or in the demo book.
      </p>
    );
  }
  const siblings = world.live ? world.strategies(strategy.poolId) : mockStrategies(strategy.poolId);
  const pool = poolForHistory;
  const price = pool
    ? pairPrice(strategy.history.at(-1)?.valTick ?? pool.valuationTick, pool.token0, pool.token1)
    : { label: 'USDC/ETH', price: tickToQuote(strategy.history.at(-1)?.valTick ?? 0) };
  const why =
    strategy.stage === 'Shadow' && !strategy.eligible
      ? `Not promoted yet: need ${strategy.nRequired} observations (have ${strategy.n}), evidence ${strategy.evidenceRequired.toFixed(2)} (have ${strategy.evidence.toFixed(2)}), drawdown under ${bps(strategy.ddLimitBps)}, consistency ${bps(strategy.consRequiredBps)}. A curator fast-track also opens the bond.`
      : strategy.stage === 'Frozen'
        ? `Frozen because drawdown reached ${bps(strategy.maxDdBps)} against a kill limit of ${bps(strategy.killDdBps)}. Operator is revoked. Withdrawals stay open.`
        : strategy.stage === 'Seeded'
          ? `Seeded. Funded needs ${strategy.nRequired} observations, evidence ${strategy.evidenceRequired.toFixed(2)}, drawdown under ${bps(strategy.ddLimitBps)}.`
          : strategy.stage === 'Shadow' && strategy.eligible
            ? 'Eligible for Seeded. Post the bond from /manage. A fast-track also opens that button.'
            : 'This strategy is Funded. Settle mints fee shares only when R is above the high-water mark, and a kill can freeze it and slash the bond once.';
  const declared =
    strategy.claimedAlphaBps !== null && strategy.claimedDdBps !== null
      ? divergence(
          { alphaBps: Math.round(strategy.evidence * 100), ddBps: strategy.maxDdBps },
          { alphaBps: strategy.claimedAlphaBps, ddBps: strategy.claimedDdBps },
        )
      : null;
  return (
    <div className="space-y-6">
      {world.banner ? (
        <p
          className="rounded-sm border border-accent/40 bg-accent/10 px-3 py-2 text-sm"
          role="status"
        >
          {world.banner}
        </p>
      ) : null}
      <header className="flex flex-wrap items-center gap-3">
        <h1 className="text-2xl font-semibold">{strategy.name}</h1>
        <StageBadge stage={strategy.stage} />
        <BondBadge
          strategyId={strategy.id}
          stage={strategy.stage}
          unbondAt={strategy.unbondAt}
          live={world.live}
        />
        {declared ? (
          <span
            className={`rounded-sm border px-2 py-0.5 text-xs ${declared.worse ? 'border-loss/40 text-loss' : 'border-line text-muted'}`}
            title="Live alpha and drawdown compared with the alpha and drawdown declared at registration. Alpha below the claim, or drawdown above the claim, is a divergence."
          >
            {declared.worse
              ? `Diverges from declared backtest (${declared.alphaGap} bps alpha, ${declared.ddGap} bps drawdown)`
              : 'Matches declared backtest'}
          </span>
        ) : null}
      </header>
      <p className="max-w-3xl text-sm text-muted">{why}</p>
      {world.live && strategy.stage === 'Shadow' ? (
        <p className="max-w-3xl text-sm text-muted">
          This hook&apos;s deployed bytecode credits the raw shadow fee. A later deploy scales an
          in-range leg by active liquidity over active plus virtual, and getShadowFees returns those
          raw and adjusted totals. That view reverts on the current Sepolia hook.
        </p>
      ) : null}
      <dl className="grid grid-cols-2 gap-3 text-sm sm:grid-cols-4">
        <Stat k="AUM" v={`${quote(strategy.aum, 0)} USDC`} />
        <Stat k="Fee" v={bps(strategy.feeBps)} />
        <Stat k="R / HWM" v={`${strategy.r.toFixed(3)} / ${strategy.hwm.toFixed(3)}`} />
        <Stat k="Price" v={`${quote(price.price)} ${price.label}`} />
        <Stat k="Manager" v={shortAddr(strategy.manager)} />
        <Stat
          k="Operator"
          v={strategy.operator === strategy.manager ? 'self' : shortAddr(strategy.operator)}
        />
        <Stat k="Gate" v={strategy.gate ? shortAddr(strategy.gate) : 'none'} />
        <Stat k="Range" v={`${strategy.lower} → ${strategy.upper}`} />
      </dl>
      {strategy.history.length === 0 ? (
        <p
          className="rounded-sm border border-line bg-panel px-3 py-2 text-sm text-muted"
          role="status"
        >
          {chain.loading
            ? 'Reading getHistory.'
            : 'No observations yet. Roll the epoch, then settle, and one row appears here.'}
        </p>
      ) : (
        <>
          <section className="space-y-2 rounded-md border border-line bg-panel p-4">
            <h2 className="text-sm font-semibold">NAV vs benchmark vs HODL</h2>
            <NavChart history={strategy.history} />
          </section>
          <section className="space-y-2 rounded-md border border-line bg-panel p-4">
            <h2 className="text-sm font-semibold">Range over price</h2>
            <RangeChart history={strategy.history} />
          </section>
        </>
      )}
      <section className="grid gap-3 rounded-md border border-line bg-panel p-4 sm:grid-cols-2">
        <Meter
          label="Observations"
          value={strategy.n}
          max={strategy.nRequired}
          hint={`${strategy.n} / ${strategy.nRequired}`}
        />
        <Meter
          label="Evidence"
          value={Math.max(0, strategy.evidence)}
          max={Math.max(strategy.evidenceRequired, 0.01)}
          hint={`${strategy.evidence.toFixed(2)} / ${strategy.evidenceRequired.toFixed(2)}`}
        />
        <Meter
          label="Drawdown vs limit"
          value={strategy.maxDdBps}
          max={strategy.ddLimitBps || 1}
          hint={`${bps(strategy.maxDdBps)} / ${bps(strategy.ddLimitBps)}`}
        />
        <Meter
          label="Consistency"
          value={strategy.consBps}
          max={10_000}
          hint={`${bps(strategy.consBps)} / ${bps(strategy.consRequiredBps)}`}
        />
      </section>
      <div className="grid gap-4 lg:grid-cols-[1fr_280px]">
        <section className="overflow-x-auto rounded-md border border-line">
          <table className="w-full min-w-[640px] text-left text-xs">
            <caption className="px-3 py-2 text-left text-sm font-semibold">Observations</caption>
            <thead className="text-muted">
              <tr>
                {['Epoch', 'NAV', 'Benchmark', 'α', 't', 'DD', 'Fee shares'].map((h) => (
                  <th key={h} className="px-3 py-2 font-medium">
                    {h}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {strategy.history
                .slice(-12)
                .reverse()
                .map((h) => (
                  <tr key={h.epoch} className="border-t border-line">
                    <td className="num px-3 py-1">{h.epoch}</td>
                    <td className="num px-3 py-1">{quote(h.nav)}</td>
                    <td className="num px-3 py-1">{quote(h.benchmark)}</td>
                    <td className="num px-3 py-1">{bps(h.alphaBps)}</td>
                    <td className="num px-3 py-1">{h.t.toFixed(2)}</td>
                    <td className="num px-3 py-1">{bps(h.ddBps)}</td>
                    <td className="num px-3 py-1">{h.feeShares || '—'}</td>
                  </tr>
                ))}
            </tbody>
          </table>
        </section>
        <div className="space-y-4">
          <CapitalPanel strategy={strategy} others={siblings} pool={pool} live={world.live} />
          {pool && strategy.maxDdBps >= pool.ladder.dSlash ? (
            <p className="rounded-md border border-loss/40 bg-panel px-3 py-2 text-sm text-loss">
              Drawdown is past the slash line ({bps(pool.ladder.dSlash)}). A kill burns{' '}
              {bps(pool.ladder.slashBps)} of the bonded shares once.
            </p>
          ) : null}
          {world.live ? (
            <>
              <FeeTimeline strategyId={strategy.id} enabled />
              <SwitchLog strategyId={strategy.id} enabled />
            </>
          ) : (
            <section className="rounded-md border border-line bg-panel p-4 text-sm">
              <h2 className="font-semibold">Fees</h2>
              {strategy.history.every((h) => h.feeShares === 0) ? (
                <p className="mt-2 text-muted">
                  No fee-share rows in this window. Funded settle mints them when R beats the
                  high-water mark.
                </p>
              ) : (
                <ul className="mt-2 space-y-1">
                  {strategy.history
                    .filter((h) => h.feeShares > 0)
                    .map((f) => (
                      <li key={f.epoch} className="num">
                        Epoch {f.epoch}: R {f.r.toFixed(3)} vs HWM {f.hwm.toFixed(3)} →{' '}
                        {f.feeShares} fee shares
                      </li>
                    ))}
                </ul>
              )}
            </section>
          )}
        </div>
      </div>
    </div>
  );
}

function Stat({ k, v }: { k: string; v: string }) {
  return (
    <div className="rounded-sm border border-line bg-panel px-3 py-2">
      <dt className="text-xs text-muted">{k}</dt>
      <dd className="num">{v}</dd>
    </div>
  );
}
