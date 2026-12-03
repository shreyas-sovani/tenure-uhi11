'use client';

import { useState } from 'react';
import { maxUint256, type Address, type Hex } from 'viem';
import {
  useAccount,
  usePublicClient,
  useReadContract,
  useSendCalls,
  useWriteContract,
} from 'wagmi';
import { getSqrtPriceAtTick } from '@agent/math/tick';
import { ReasonButton } from '@/components/reason-button';
import { TxNote } from '@/components/tx-note';
import { DEMO_CREATE, createPoolErrors, type CreateDraft } from '@agent/ux/bounds';
import { refreshAfterSend } from '@agent/ux/refresh';
import { mockERC20Abi, tenureHookAbi } from '@/lib/abi';
import { isMock } from '@/lib/mock';
import { isEip7702ChainError } from '@/lib/tx-error';
import { useTenure } from '@/lib/useTenure';
import { useWorld } from '@/lib/use-world';
import { DEMO_POOL, findPool } from '@/lib/world';

export default function AdminPage() {
  const world = useWorld();
  const tenure = useTenure();
  const { writeContractAsync, isPending } = useWriteContract();
  const { sendCallsAsync, isPending: callsPending } = useSendCalls();
  const sending = isPending || callsPending;
  const publicClient = usePublicClient();
  const livePool = world.live ? world.pools[0] : undefined;
  const pool = livePool ?? findPool(DEMO_POOL)!;
  const strategies = livePool ? world.strategies(livePool.id) : [];
  const { address, isConnected } = useAccount();
  const mock = isMock();
  const [trackId, setTrackId] = useState('');
  const [status, setStatus] = useState('');
  const picked = strategies.find((s) => s.id === trackId) ?? strategies[0];
  const isCurator = !mock && isConnected && address?.toLowerCase() === pool.curator.toLowerCase();
  const [draft, setDraft] = useState<CreateDraft>(DEMO_CREATE);
  const [tick, setTick] = useState('-200280');
  const weth = tenure.deployment?.weth;
  const usdc = tenure.deployment?.usdc;
  const currency0 = weth && usdc && weth.toLowerCase() < usdc.toLowerCase() ? weth : usdc;
  const currency1 = currency0 && weth && usdc ? (currency0 === weth ? usdc : weth) : undefined;
  const hook = tenure.hook;
  const allow0 = useReadContract({
    address: (currency0 ?? '0x0000000000000000000000000000000000000000') as Address,
    abi: mockERC20Abi,
    functionName: 'allowance',
    args: [
      address ?? '0x0000000000000000000000000000000000000000',
      hook ?? '0x0000000000000000000000000000000000000000',
    ],
    query: { enabled: Boolean(currency0 && hook && address) },
  });
  const allow1 = useReadContract({
    address: (currency1 ?? '0x0000000000000000000000000000000000000000') as Address,
    abi: mockERC20Abi,
    functionName: 'allowance',
    args: [
      address ?? '0x0000000000000000000000000000000000000000',
      hook ?? '0x0000000000000000000000000000000000000000',
    ],
    query: { enabled: Boolean(currency1 && hook && address) },
  });
  const [preset, setPreset] = useState<'gentle' | 'fast'>('gentle');
  const [control, setControl] = useState('Local control server is not running.');
  const errors = createPoolErrors(draft);
  const curatorReason = mock
    ? 'Mock mode does not send transactions'
    : !isConnected
      ? 'Connect the curator wallet'
      : !isCurator
        ? 'Connected wallet is not this pool’s curator'
        : '';
  const tickNumber = Number(tick);
  const createReason = mock
    ? 'Mock mode does not send transactions'
    : !isConnected
      ? 'Connect a wallet. That wallet becomes the curator.'
      : !hook || !currency0 || !currency1
        ? 'No deployment for this chain'
        : !Number.isInteger(tickNumber)
          ? 'Starting tick must be an integer'
          : tickOutOfRange(tickNumber)
            ? 'Starting tick is outside the Uniswap range'
            : (errors[0] ?? '');
  const fastReason = curatorReason
    ? curatorReason
    : !world.live
      ? 'No live pool on this chain'
      : !picked
        ? 'This pool has no strategy'
        : picked.stage !== 'Shadow'
          ? 'Fast-track is only for a Shadow'
          : '';
  const onVercel = process.env.NEXT_PUBLIC_VERCEL === '1';

  async function refresh(hash: Hex) {
    await refreshAfterSend(
      hash,
      async (sent) => {
        if (!publicClient) return 'success';
        const receipt = await publicClient.waitForTransactionReceipt({ hash: sent });
        return receipt.status === 'success' ? 'success' : 'reverted';
      },
      [() => allow0.refetch(), () => allow1.refetch()],
    );
  }

  async function sendCreate() {
    if (!hook || !currency0 || !currency1 || !address) return;
    const sensor = 1_000_000n;
    setStatus('');
    try {
      if ((allow0.data ?? 0n) < sensor) {
        const hash = await writeContractAsync({
          address: currency0,
          abi: mockERC20Abi,
          functionName: 'approve',
          args: [hook, maxUint256],
        });
        await refresh(hash);
        setStatus(`Approve token0 ${hash}`);
        return;
      }
      if ((allow1.data ?? 0n) < sensor) {
        const hash = await writeContractAsync({
          address: currency1,
          abi: mockERC20Abi,
          functionName: 'approve',
          args: [hook, maxUint256],
        });
        await refresh(hash);
        setStatus(`Approve token1 ${hash}`);
        return;
      }
      const hash = await writeContractAsync({
        address: hook,
        abi: tenureHookAbi,
        functionName: 'createPool',
        args: [
          {
            currency0,
            currency1,
            tickSpacing: draft.tickSpacing,
            baseFee: draft.baseFee,
            sqrtPriceX96: getSqrtPriceAtTick(tickNumber),
            exclusive: true,
            quoteIsCurrency0: currency0.toLowerCase() === usdc?.toLowerCase(),
            epochLength: draft.epochLength,
            kTwap: draft.kTwap,
            benchmark: 0,
            bandWidth: 0,
            dirFeeMaxBps: draft.dirFeeMaxBps,
            maxFundedStrategies: draft.maxFundedStrategies,
            leagueCapBps: 4000,
            leagueTurnoverBps: 2500,
            perfFeeCapBps: 3000,
            curatorCutBps: draft.curatorCutBps,
            shadowV0: 10_000n * 10n ** 6n,
            ladder: {
              n1: 24,
              n2: 12,
              t1: 2n * 10n ** 18n,
              t2: 15n * 10n ** 17n,
              d1: 300,
              d2: 400,
              c1: 5500,
              dKill: 600,
              wKill: 24,
              tKill: 0n,
              dSlash: 1000,
              slashBps: 5000,
              mEarly: 12,
              bMin: 1000n * 10n ** 6n,
              bondReg: 25n * 10n ** 6n,
              maxShadows: 8,
              kDeflate: 5000,
              nMax: 96,
              bondCooldown: 3600,
            },
            policy: {
              minWidth: draft.minWidth,
              maxWidth: draft.maxWidth,
              maxOffset: 2000,
              minTargetInterval: 60,
            },
            sensorReserve0: sensor,
            sensorReserve1: sensor,
            seed0: 0n,
            seed1: 0n,
          },
        ],
      });
      setStatus(`Pool created ${hash}. You are the curator. Sensor reserve is 1e6 of each token.`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  async function sendFastTrack() {
    if (!picked || !tenure.hook) return;
    setStatus('');
    try {
      const args = [BigInt(picked.id)] as const;
      try {
        const hash = await writeContractAsync({
          address: tenure.hook,
          abi: tenureHookAbi,
          functionName: 'fastTrack',
          args,
        });
        setStatus(
          `Fast-tracked ${hash}. The manager can post the bond without the evidence check.`,
        );
      } catch (err) {
        if (!isEip7702ChainError(err)) throw err;
        // MetaMask refuses a plain send from this delegated curator. wallet_sendCalls
        // falls back to a normal transaction when the chain is outside its 7702 list.
        const sent = await sendCallsAsync({
          calls: [
            {
              to: tenure.hook,
              abi: tenureHookAbi,
              functionName: 'fastTrack',
              args,
            },
          ],
        });
        setStatus(
          `Fast-tracked ${sent.id}. The manager can post the bond without the evidence check.`,
        );
      }
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  async function sendPause() {
    if (!tenure.hook) return;
    setStatus('');
    try {
      const hash = await writeContractAsync({
        address: tenure.hook,
        abi: tenureHookAbi,
        functionName: 'pauseDeposits',
        args: [pool.id, !pool.depositsPaused],
      });
      setStatus(`${pool.depositsPaused ? 'Resumed' : 'Paused'} deposits ${hash}`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  return (
    <main id="top" className="mx-auto max-w-6xl space-y-6 px-4 pb-16 pt-[120px] max-sm:pt-[156px]">
      <header>
        <h1 className="text-2xl font-medium">Admin</h1>
        <p className="mt-1 max-w-2xl text-sm text-muted">
          Curators create pools, fast-track a manager, and pause deposits. They cannot move funds.
        </p>
      </header>
      <section className="space-y-4 rounded-md border border-line bg-panel p-5">
        <h2 className="text-lg font-medium">Create pool</h2>
        <div className="space-y-4">
          <div className="space-y-3 rounded-sm border border-line p-4">
            <p className="text-[13px] font-medium text-muted">Pool parameters</p>
            <div className="grid gap-3 sm:grid-cols-2">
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
              <label className="text-[13px] font-medium text-muted">
                Starting tick
                <input
                  className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
                  value={tick}
                  onChange={(e) => setTick(e.target.value)}
                />
              </label>
            </div>
          </div>
          <div className="space-y-3 rounded-sm border border-line p-4">
            <p className="text-[13px] font-medium text-muted">Program settings</p>
            <div className="grid gap-3 sm:grid-cols-3">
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
          </div>
        </div>
        <p className="text-[13px] text-muted">
          Pair is this deployment&apos;s WETH/USDC. The ladder is the demo ladder. Each token
          approves a 1e6 sensor reserve.
        </p>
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
          reason={createReason}
          disabled={Boolean(createReason) || sending}
          onClick={() => void sendCreate()}
        />
      </section>
      <section className="space-y-4 rounded-md border border-line bg-panel p-5">
        <h2 className="text-lg font-medium">Curator actions</h2>
        {world.live ? (
          <label className="block text-[13px] font-medium text-muted">
            Strategy
            <select
              className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
              value={picked?.id ?? ''}
              onChange={(e) => setTrackId(e.target.value)}
            >
              {strategies.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.name} · {s.stage}
                </option>
              ))}
            </select>
          </label>
        ) : null}
        <ReasonButton
          label={picked ? `Fast-track ${picked.name}` : 'Fast-track'}
          reason={fastReason}
          disabled={
            Boolean(curatorReason) || !world.live || !picked || picked.stage !== 'Shadow' || sending
          }
          onClick={() => void sendFastTrack()}
        />
        <ReasonButton
          label={pool.depositsPaused ? 'Resume deposits' : 'Pause deposits'}
          reason={curatorReason || (world.live ? '' : 'No live pool on this chain')}
          disabled={Boolean(curatorReason) || !world.live || sending}
          onClick={() => void sendPause()}
        />
        {status ? <TxNote text={status} /> : null}
      </section>
      <section className="space-y-4 rounded-md border border-line bg-panel p-5">
        <h2 className="text-lg font-medium">Flow simulator</h2>
        {onVercel ? (
          <p className="text-sm text-muted">
            Disabled on Vercel. Run `pnpm tenure control` locally.
          </p>
        ) : (
          <>
            <label className="block text-[13px] font-medium text-muted">
              Preset
              <select
                className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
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
            <p className="text-[13px] text-muted" role="status">
              {control}
            </p>
          </>
        )}
      </section>
    </main>
  );
}

function tickOutOfRange(tick: number): boolean {
  try {
    getSqrtPriceAtTick(tick);
    return false;
  } catch {
    return true;
  }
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
    <label className="text-[13px] font-medium text-muted">
      {label}
      <input
        className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
        value={value}
        onChange={(e) => onChange(Number(e.target.value))}
        inputMode="numeric"
      />
    </label>
  );
}
