'use client';

import { wadToNumber } from '@agent/chain/view';
import { shortAddr } from '@/lib/format';
import { useStrategyLedger, type FeeEventRow, type SlashEventRow } from '@/lib/use-fee-events';
import { useTenure } from '@/lib/useTenure';

export function FeeTimeline({ strategyId, enabled }: { strategyId: string; enabled: boolean }) {
  const tenure = useTenure();
  const ledger = useStrategyLedger({
    hook: tenure.hook,
    strategyId,
    fromBlock: tenure.deployment?.blockDeployed,
    enabled,
  });
  return (
    <FeeTimelineView
      loading={ledger.loading}
      error={ledger.error}
      fees={ledger.fees}
      slashes={ledger.slashes}
    />
  );
}

function FeeTimelineView({
  loading,
  error,
  fees,
  slashes,
}: {
  loading: boolean;
  error: string;
  fees: FeeEventRow[];
  slashes: SlashEventRow[];
}) {
  return (
    <section className="rounded-md border border-line bg-panel p-4 text-sm">
      <h2 className="font-semibold">Fees and slash</h2>
      {loading ? (
        <p className="mt-2 text-muted" role="status">
          Reading FeeCrystallized and Slashed.
        </p>
      ) : error ? (
        <p className="mt-2 break-words text-loss" role="alert">
          {error}
        </p>
      ) : fees.length === 0 && slashes.length === 0 ? (
        <p className="mt-2 text-muted">
          No fee shares minted in this window. Funded settle mints them when R beats the high-water
          mark.
        </p>
      ) : (
        <>
          {fees.length > 0 ? (
            <ul className="mt-3 divide-y divide-line">
              {fees.map((fee, index) => (
                <li
                  key={`${fee.tx}-${fee.blockNumber.toString()}-${index}`}
                  className="num py-2.5 first:pt-0"
                >
                  Block {fee.blockNumber.toString()}: R {wadToNumber(fee.r).toFixed(3)} vs HWM{' '}
                  {wadToNumber(fee.hwm).toFixed(3)} →{' '}
                  <span className="num">{fee.feeShares.toString()}</span> fee shares{' '}
                  {shortAddr(fee.tx)}
                </li>
              ))}
            </ul>
          ) : null}
          {slashes.map((slash) => (
            <p
              key={`${slash.tx}-${slash.blockNumber.toString()}`}
              className="mt-3 rounded-sm border border-loss/30 bg-loss/5 px-3 py-2 text-loss"
            >
              Slashed <span className="num">{slash.burned.toString()}</span> bonded shares{' '}
              {shortAddr(slash.tx)}. Inventory stays in the strategy, so other holders&apos; tokens
              per share rise.
            </p>
          ))}
        </>
      )}
    </section>
  );
}
