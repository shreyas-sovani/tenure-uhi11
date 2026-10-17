'use client';

import { useState } from 'react';
import { useAccount } from 'wagmi';
import { ReasonButton } from '@/components/reason-button';
import { decideDeposit, decideSwitch, decideWithdraw } from '@agent/ux/reasons';
import type { StrategyView } from '@/lib/world';
import { isMock } from '@/lib/mock';

export function CapitalPanel({
  strategy,
  others,
}: {
  strategy: StrategyView;
  others: StrategyView[];
}) {
  const { isConnected } = useAccount();
  const mock = isMock();
  const [amount, setAmount] = useState('1');
  const [shares, setShares] = useState('1');
  const [to, setTo] = useState(others.find((s) => s.id !== strategy.id)?.id ?? strategy.id);
  const amt = amount.trim() === '' ? 0n : 1n;
  const shareAmt = shares.trim() === '' || Number(shares) <= 0 ? 0n : 1n;
  const dest = others.find((s) => s.id === to);
  const deposit = decideDeposit({
    connected: isConnected,
    mock,
    stage: strategy.stage,
    depositsPaused: false,
    gateDenied: false,
    amount0: amt,
    amount1: amt,
    allowance0: 0n,
    allowance1: 0n,
  });
  const withdraw = decideWithdraw({
    connected: isConnected,
    mock,
    shares: shareAmt,
    balance: 100n,
  });
  const sw = decideSwitch({
    connected: isConnected,
    mock,
    fromId: strategy.id,
    toId: to,
    shares: shareAmt,
    balance: 100n,
    destStage: dest?.stage ?? 'None',
    destGateDenied: false,
    destPaused: false,
  });
  return (
    <section
      className="space-y-4 rounded-md border border-line bg-panel p-4"
      aria-label="Deposit, withdraw, or switch"
    >
      <h2 className="text-sm font-semibold">Capital</h2>
      <p className="text-xs text-muted">
        Preview uses the hook&apos;s <span className="num">previewDeposit</span> /{' '}
        <span className="num">previewWithdraw</span> / <span className="num">previewSwitch</span>{' '}
        once the chain is live. Mock mode shows the button reasons without sending.
      </p>
      <label className="block text-xs text-muted">
        Amount (both tokens, quote units)
        <input
          className="mt-1 w-full rounded-sm border border-line bg-ink px-2 py-1 text-sm"
          value={amount}
          onChange={(e) => setAmount(e.target.value)}
          inputMode="decimal"
        />
      </label>
      <ReasonButton label={deposit.label} reason={deposit.reason} disabled={deposit.disabled} />
      <label className="block text-xs text-muted">
        Shares
        <input
          className="mt-1 w-full rounded-sm border border-line bg-ink px-2 py-1 text-sm"
          value={shares}
          onChange={(e) => setShares(e.target.value)}
          inputMode="decimal"
        />
      </label>
      <ReasonButton label={withdraw.label} reason={withdraw.reason} disabled={withdraw.disabled} />
      <label className="block text-xs text-muted">
        Switch into
        <select
          className="mt-1 w-full rounded-sm border border-line bg-ink px-2 py-1 text-sm"
          value={to}
          onChange={(e) => setTo(e.target.value)}
        >
          {others.map((s) => (
            <option key={s.id} value={s.id}>
              {s.name} ({s.stage})
            </option>
          ))}
        </select>
      </label>
      <ReasonButton label={sw.label} reason={sw.reason} disabled={sw.disabled} />
      {strategy.stage === 'Frozen' ? (
        <p className="text-xs text-loss">Withdrawals stay open while frozen. Deposits do not.</p>
      ) : null}
    </section>
  );
}
