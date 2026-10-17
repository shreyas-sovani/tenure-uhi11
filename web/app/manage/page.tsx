'use client';

import { useMemo, useState } from 'react';
import { useAccount } from 'wagmi';
import { ReasonButton } from '@/components/reason-button';
import { targetPolicyErrors } from '@agent/policy';
import { bps } from '@/lib/format';
import { isMock } from '@/lib/mock';
import { DEMO_POOL, findPool, mockStrategies } from '@/lib/world';

export default function ManagePage() {
  const pool = findPool(DEMO_POOL)!;
  const strategies = mockStrategies(DEMO_POOL);
  const { isConnected } = useAccount();
  const mock = isMock();
  const [id, setId] = useState('2');
  const strategy = strategies.find((s) => s.id === id) ?? strategies[1]!;
  const [lower, setLower] = useState(String(strategy.lower));
  const [upper, setUpper] = useState(String(strategy.upper));
  const [core, setCore] = useState(String(strategy.coreWeightBps));
  const [fee, setFee] = useState(String(strategy.feeBps));
  const errors = useMemo(
    () =>
      targetPolicyErrors({
        tickLower: Number(lower),
        tickUpper: Number(upper),
        spacing: pool.tickSpacing,
        valTick: pool.valuationTick,
        minWidth: pool.policy.minWidth,
        maxWidth: pool.policy.maxWidth,
        maxOffset: pool.policy.maxOffset,
        minTargetInterval: pool.policy.minTargetInterval,
        now: 1_700_030_000,
        lastTargetAt: strategy.lastTargetAt,
      }),
    [lower, upper, pool, strategy.lastTargetAt],
  );
  const blocked = mock || !isConnected || errors.length > 0;
  const reason = mock
    ? 'Mock mode does not sign or submit'
    : !isConnected
      ? 'Connect the operator wallet'
      : (errors[0] ?? '');
  return (
    <div className="space-y-6">
      <header>
        <h1 className="text-2xl font-semibold">Manage</h1>
        <p className="mt-1 max-w-2xl text-sm text-muted">
          Register a shadow, set a target by signing the EIP-712 <span className="num">Target</span>{' '}
          type, and post the seeded bond when the ladder says you are eligible.
        </p>
      </header>
      <section className="grid gap-4 rounded-md border border-line bg-panel p-4 md:grid-cols-2">
        <label className="text-xs text-muted">
          Strategy
          <select
            className="mt-1 w-full rounded-sm border border-line bg-ink px-2 py-1 text-sm text-fg"
            value={id}
            onChange={(e) => setId(e.target.value)}
          >
            {strategies.map((s) => (
              <option key={s.id} value={s.id}>
                {s.name} · {s.stage}
              </option>
            ))}
          </select>
        </label>
        <p className="self-end text-sm text-muted">
          Stage progress: {strategy.n}/{strategy.nRequired} observations · evidence{' '}
          {strategy.evidence.toFixed(2)} / {strategy.evidenceRequired.toFixed(2)}
        </p>
        <label className="text-xs text-muted">
          Tick lower
          <input
            className="mt-1 w-full rounded-sm border border-line bg-ink px-2 py-1 text-sm"
            value={lower}
            onChange={(e) => setLower(e.target.value)}
          />
        </label>
        <label className="text-xs text-muted">
          Tick upper
          <input
            className="mt-1 w-full rounded-sm border border-line bg-ink px-2 py-1 text-sm"
            value={upper}
            onChange={(e) => setUpper(e.target.value)}
          />
        </label>
        <label className="text-xs text-muted">
          Core weight (bps)
          <input
            className="mt-1 w-full rounded-sm border border-line bg-ink px-2 py-1 text-sm"
            value={core}
            onChange={(e) => setCore(e.target.value)}
          />
        </label>
        <label className="text-xs text-muted">
          Performance fee (bps, cap {pool.perfFeeCapBps})
          <input
            className="mt-1 w-full rounded-sm border border-line bg-ink px-2 py-1 text-sm"
            value={fee}
            onChange={(e) => setFee(e.target.value)}
          />
        </label>
        <div className="md:col-span-2 text-sm">
          <p className="text-xs uppercase tracking-wide text-muted">Policy preview</p>
          {errors.length === 0 ? (
            <p className="text-gain">
              Inside policy. Valuation tick {pool.valuationTick}, width{' '}
              {Number(upper) - Number(lower)}.
            </p>
          ) : (
            <ul className="list-disc pl-4 text-loss">
              {errors.map((e) => (
                <li key={e}>{e}</li>
              ))}
            </ul>
          )}
          <p className="mt-2 text-xs text-muted">
            Fee {bps(Number(fee) || 0)}. Raises apply next epoch; cuts apply now. Gate and backtest
            hash are optional registration fields (P1).
          </p>
        </div>
        <ReasonButton label="Sign and submit target" reason={reason} disabled={blocked} />
        <ReasonButton
          label="Post bond"
          reason={strategy.eligible ? reason : 'Not eligible for Seeded yet'}
          disabled={blocked || !strategy.eligible}
        />
        <ReasonButton
          label="Retire"
          reason={mock ? 'Mock mode does not send transactions' : ''}
          disabled={mock || !isConnected}
        />
      </section>
    </div>
  );
}
