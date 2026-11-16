'use client';

import { useState } from 'react';
import { useParams } from 'next/navigation';
import { LeagueActions } from '@/components/league-actions';
import { LeagueCard } from '@/components/league-card';
import { ReasonButton } from '@/components/reason-button';
import { StrategyTable } from '@/components/strategy-table';
import { decideDeposit } from '@agent/ux/reasons';
import { deployments } from '@/lib/addresses';
import { bps, feeTier, pairPrice, quote } from '@/lib/format';
import { quoteDecimalsOf } from '@/lib/chain-view';
import { isMock } from '@/lib/mock';
import { useLiveLeague } from '@/lib/use-league';
import { useWorld } from '@/lib/use-world';
import { findPool } from '@/lib/world';
import { useAccount } from 'wagmi';
import type { Hex } from 'viem';

export default function PoolPage() {
  const params = useParams<{ id: string }>();
  const world = useWorld();
  const pool =
    world.pools.find((p) => p.id.toLowerCase() === params.id.toLowerCase()) ??
    (world.live || world.loading ? undefined : findPool(params.id));
  const { isConnected } = useAccount();
  const [amount, setAmount] = useState('100');
  const chainLeague = useLiveLeague(
    pool?.id as Hex | undefined,
    Boolean(world.live && pool),
    pool ? quoteDecimalsOf(pool) : 6,
  );
  if (world.loading && !pool) {
    const known = Object.values(deployments).some(
      (d) => d?.defaultPoolId?.toLowerCase() === params.id.toLowerCase(),
    );
    return (
      <div className="space-y-6">
        <header className="space-y-1">
          <h1 className="text-2xl font-semibold">{known ? 'WETH / USDC' : 'Pool'}</h1>
          <p className="min-h-16 text-sm text-muted" role="status">
            Reading getPool.
          </p>
          <p className="text-sm text-muted">
            The fee shown is the stored base fee. The hook on Ethereum Sepolia still charges that
            stored fee. Source with a directional fee cap above zero charges more when a swap adds
            to the heavy Funded token and less when it reduces the skew. The charged fee is not a
            getPool field.
          </p>
        </header>
        <div className="overflow-x-auto">
          <table className="w-full min-w-[880px] text-left text-sm">
            <thead className="text-xs uppercase tracking-wide text-muted">
              <tr>
                {[
                  'Strategy',
                  'Stage',
                  'Observations',
                  'Evidence',
                  'Max DD',
                  'AUM',
                  'Fee',
                  'League',
                ].map((h) => (
                  <th key={h} className="py-2 pr-3 font-medium">
                    {h}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {Array.from({ length: 7 }, (_, i) => (
                <tr key={i} className="border-t border-line">
                  <td className="py-3 pr-3 text-muted">…</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    );
  }
  if (!pool) {
    return (
      <p className="text-sm text-muted" role="status">
        That id is not a pool on this chain, and it is not in the demo book.
      </p>
    );
  }
  const price = pairPrice(pool.valuationTick, pool.token0, pool.token1);
  const strategies = world.strategies(pool.id).map((s) => {
    const weight = chainLeague.weights.find((w) => w.id === s.id);
    return weight ? { ...s, leagueWeightBps: weight.bps } : s;
  });
  const league = world.league(pool.id);
  const leagueClosed = world.live && league.weights.length === 0;
  const decision = leagueClosed
    ? {
        disabled: true,
        reason: 'Waiting for getLeague.',
        label: 'Deposit to League',
      }
    : decideDeposit({
        connected: isConnected,
        mock: isMock(),
        stage: 'Funded',
        depositsPaused: pool.depositsPaused,
        gateDenied: false,
        amount0: amount ? 1n : 0n,
        amount1: amount ? 1n : 0n,
        allowance0: 0n,
        allowance1: 1n,
      });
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
      <header className="space-y-1">
        <h1 className="text-2xl font-semibold">{pool.label}</h1>
        <p className="text-sm text-muted">
          Valuation {quote(price.price)} {price.label} · σ {quote(pool.sigmaTicks)} ticks · base fee{' '}
          {feeTier(pool.baseFee)} · epoch {pool.epoch} · directional fee cap{' '}
          {bps(pool.dirFeeMaxBps)} of base
        </p>
        <p className="text-sm text-muted">
          The fee shown is the stored base fee. The hook on Ethereum Sepolia still charges that
          stored fee. Source with a directional fee cap above zero charges more when a swap adds to
          the heavy Funded token and less when it reduces the skew. The charged fee is not a getPool
          field.
        </p>
      </header>
      <div className="grid gap-4 lg:grid-cols-[1fr_280px]">
        <StrategyTable rows={strategies} />
        <div className="space-y-4">
          {world.live ? (
            <LeagueActions pool={pool} strategies={strategies} />
          ) : (
            <>
              <LeagueCard league={league} />
              <section className="space-y-2 rounded-md border border-line bg-panel p-4">
                <h2 className="text-sm font-semibold">Deposit to League</h2>
                <label className="block text-xs text-muted">
                  Quote amount
                  <input
                    className="mt-1 w-full rounded-sm border border-line bg-ink px-2 py-1 text-sm"
                    value={amount}
                    onChange={(e) => setAmount(e.target.value)}
                  />
                </label>
                <ReasonButton
                  label={decision.disabled ? 'Deposit to League' : decision.label}
                  reason={decision.reason || 'Approves token0, then deposits'}
                  disabled={decision.disabled}
                />
              </section>
            </>
          )}
        </div>
      </div>
    </div>
  );
}
