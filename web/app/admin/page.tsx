'use client';

import { useState } from 'react';
import { useAccount } from 'wagmi';
import { ReasonButton } from '@/components/reason-button';
import { DEMO_CREATE, createPoolErrors, type CreateDraft } from '@agent/ux/bounds';
import { isMock } from '@/lib/mock';
import { DEMO_POOL, findPool } from '@/lib/world';

export default function AdminPage() {
  const pool = findPool(DEMO_POOL)!;
  const { address, isConnected } = useAccount();
  const mock = isMock();
  const isCurator = !mock && isConnected && address?.toLowerCase() === pool.curator.toLowerCase();
  const [draft, setDraft] = useState<CreateDraft>(DEMO_CREATE);
  const [preset, setPreset] = useState<'gentle' | 'fast'>('gentle');
  const [control, setControl] = useState('Local control server is not running.');
  const errors = createPoolErrors(draft);
  const curatorReason = mock
    ? 'Mock mode does not send transactions'
    : !isConnected
      ? 'Connect the curator wallet'
      : !isCurator
        ? 'Connected wallet is not this pool’s curator'
        : (errors[0] ?? '');
  const onVercel = process.env.NEXT_PUBLIC_VERCEL === '1';
  return (
    <div className="space-y-6">
      <header>
        <h1 className="text-2xl font-semibold">Admin</h1>
        <p className="mt-1 max-w-2xl text-sm text-muted">
          Curators create pools, fast-track a manager, and pause deposits. They cannot move funds.
        </p>
      </header>
      <section className="space-y-3 rounded-md border border-line bg-panel p-4">
        <h2 className="text-sm font-semibold">Create pool</h2>
        <div className="grid gap-3 sm:grid-cols-3">
          <Field
            label="Tick spacing"
            value={draft.tickSpacing}
            onChange={(n) => setDraft({ ...draft, tickSpacing: n })}
          />
          <Field
            label="Base fee"
            value={draft.baseFee}
            onChange={(n) => setDraft({ ...draft, baseFee: n })}
          />
          <Field
            label="Epoch seconds"
            value={draft.epochLength}
            onChange={(n) => setDraft({ ...draft, epochLength: n })}
          />
          <Field
            label="K twap"
            value={draft.kTwap}
            onChange={(n) => setDraft({ ...draft, kTwap: n })}
          />
          <Field
            label="Curator cut bps"
            value={draft.curatorCutBps}
            onChange={(n) => setDraft({ ...draft, curatorCutBps: n })}
          />
          <Field
            label="Max funded"
            value={draft.maxFundedStrategies}
            onChange={(n) => setDraft({ ...draft, maxFundedStrategies: n })}
          />
        </div>
        {errors.length > 0 ? (
          <ul className="list-disc pl-4 text-sm text-loss">
            {errors.map((e) => (
              <li key={e}>{e}</li>
            ))}
          </ul>
        ) : (
          <p className="text-sm text-gain">Inside the global bounds.</p>
        )}
        <ReasonButton
          label="Create pool"
          reason={curatorReason}
          disabled={Boolean(curatorReason) || errors.length > 0}
        />
      </section>
      <section className="space-y-3 rounded-md border border-line bg-panel p-4">
        <h2 className="text-sm font-semibold">Curator actions</h2>
        <ReasonButton
          label="Fast-track strategy 4"
          reason={curatorReason}
          disabled={Boolean(curatorReason)}
        />
        <ReasonButton
          label={pool.depositsPaused ? 'Resume deposits' : 'Pause deposits'}
          reason={curatorReason}
          disabled={Boolean(curatorReason)}
        />
      </section>
      <section className="space-y-3 rounded-md border border-line bg-panel p-4">
        <h2 className="text-sm font-semibold">Flow simulator</h2>
        {onVercel ? (
          <p className="text-sm text-muted">
            Disabled on Vercel. Run `pnpm tenure control` locally.
          </p>
        ) : (
          <>
            <label className="text-xs text-muted">
              Preset
              <select
                className="ml-2 rounded-sm border border-line bg-ink px-2 py-1 text-sm"
                value={preset}
                onChange={(e) => setPreset(e.target.value as 'gentle' | 'fast')}
              >
                <option value="gentle">gentle · scale 0.01 · 20×</option>
                <option value="fast">fast · scale 0.05 · 200×</option>
              </select>
            </label>
            <div className="flex gap-2">
              <ReasonButton
                label="Start"
                reason=""
                disabled={false}
                onClick={() => {
                  void fetch('http://127.0.0.1:8787/flow', {
                    method: 'POST',
                    headers: { 'content-type': 'application/json' },
                    body: JSON.stringify({ op: 'start', preset }),
                  })
                    .then(async (r) => setControl(await r.text()))
                    .catch(() =>
                      setControl(
                        'Local control server is not running. Start it with `pnpm tenure control`.',
                      ),
                    );
                }}
              />
              <ReasonButton
                label="Stop"
                reason=""
                disabled={false}
                onClick={() => {
                  void fetch('http://127.0.0.1:8787/flow', {
                    method: 'POST',
                    headers: { 'content-type': 'application/json' },
                    body: JSON.stringify({ op: 'stop' }),
                  })
                    .then(async (r) => setControl(await r.text()))
                    .catch(() => setControl('Local control server is not running.'));
                }}
              />
            </div>
            <p className="text-xs text-muted" role="status">
              {control}
            </p>
          </>
        )}
      </section>
    </div>
  );
}

function Field({
  label,
  value,
  onChange,
}: {
  label: string;
  value: number;
  onChange: (n: number) => void;
}) {
  return (
    <label className="text-xs text-muted">
      {label}
      <input
        className="mt-1 w-full rounded-sm border border-line bg-ink px-2 py-1 text-sm text-fg"
        value={value}
        onChange={(e) => onChange(Number(e.target.value))}
        inputMode="numeric"
      />
    </label>
  );
}
