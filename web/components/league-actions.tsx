'use client';

import { useState } from 'react';
import { maxUint256, type Address, type Hex } from 'viem';
import { useAccount, usePublicClient, useReadContract, useWriteContract } from 'wagmi';
import { applySlippage, parseTokenAmount } from '@agent/ux/amounts';
import { decideLeagueDeposit, decideLeagueWithdraw } from '@agent/ux/reasons';
import { refreshAfterSend } from '@agent/ux/refresh';
import { LeagueCard } from '@/components/league-card';
import { ReasonButton } from '@/components/reason-button';
import { TxNote } from '@/components/tx-note';
import { mockERC20Abi, tenureHookAbi } from '@/lib/abi';
import { bps } from '@/lib/format';
import { isMock } from '@/lib/mock';
import { useTenure } from '@/lib/useTenure';
import { useLiveLeague } from '@/lib/use-league';
import { quoteDecimalsOf } from '@/lib/chain-view';
import type { PoolView, StrategyView } from '@/lib/world';

const ZERO = '0x0000000000000000000000000000000000000000' as Address;

function shareAmount(raw: string): bigint {
  const whole = raw.trim().split('.')[0] ?? '';
  if (!/^\d+$/.test(whole)) return 0n;
  return BigInt(whole);
}

export function LeagueActions({
  pool,
  strategies,
}: {
  pool: PoolView;
  strategies: StrategyView[];
}) {
  const tenure = useTenure();
  const mock = isMock();
  const { address, isConnected } = useAccount();
  const hook = tenure.hook ?? ZERO;
  const league = useLiveLeague(pool.id as Hex, true, quoteDecimalsOf(pool));
  const names = new Map(strategies.map((s) => [s.id, s.name]));
  const [amount0, setAmount0] = useState('0');
  const [amount1, setAmount1] = useState('100');
  const [shares, setShares] = useState('1');
  const [slippage, setSlippage] = useState('50');
  const [status, setStatus] = useState('');
  const { writeContractAsync, isPending } = useWriteContract();
  const publicClient = usePublicClient();

  const parsed0 = parseTokenAmount(amount0, pool.token0.decimals);
  const parsed1 = parseTokenAmount(amount1, pool.token1.decimals);
  const amt0 = parsed0 ?? 0n;
  const amt1 = parsed1 ?? 0n;
  const shareAmt = shareAmount(shares);
  const slipBps = Number(slippage);

  const allowance0 = useReadContract({
    address: pool.token0.address,
    abi: mockERC20Abi,
    functionName: 'allowance',
    args: [address ?? ZERO, hook],
    query: { enabled: league.open && address !== undefined },
  });
  const allowance1 = useReadContract({
    address: pool.token1.address,
    abi: mockERC20Abi,
    functionName: 'allowance',
    args: [address ?? ZERO, hook],
    query: { enabled: league.open && address !== undefined },
  });
  const balance = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'leagueSharesOf',
    args: [pool.id as Hex, address ?? ZERO],
    query: { enabled: league.open && address !== undefined },
  });
  const preview = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'previewDepositLeague',
    args: [pool.id as Hex, amt0, amt1],
    query: { enabled: league.open && (amt0 > 0n || amt1 > 0n) },
  });

  const deposit = decideLeagueDeposit({
    connected: isConnected,
    mock,
    linked: league.open,
    depositsPaused: pool.depositsPaused,
    amount0: parsed0 === null && amount0.trim() !== '' ? 0n : amt0,
    amount1: parsed1 === null && amount1.trim() !== '' ? 0n : amt1,
    allowance0: allowance0.data ?? 0n,
    allowance1: allowance1.data ?? 0n,
  });
  const depositDecision = league.loading
    ? { ...deposit, disabled: true, reason: 'Reading the league module', label: deposit.label }
    : league.error
      ? { ...deposit, disabled: true, reason: 'getLeague reverted', label: deposit.label }
      : !league.open
        ? deposit
        : parsed0 === null || parsed1 === null
          ? { ...deposit, disabled: true, reason: 'Enter both token amounts', label: deposit.label }
          : deposit.action === 'deposit' && !preview.isSuccess
            ? { ...deposit, disabled: true, reason: 'Waiting for previewDepositLeague' }
            : deposit;
  const withdraw = decideLeagueWithdraw({
    connected: isConnected,
    mock,
    linked: league.open,
    shares: shareAmt,
    balance: balance.data ?? 0n,
  });
  const withdrawDecision = league.loading
    ? { ...withdraw, disabled: true, reason: 'Reading the league module' }
    : league.error
      ? { ...withdraw, disabled: true, reason: 'getLeague reverted' }
      : withdraw;

  async function refresh(hash: Hex) {
    await refreshAfterSend(
      hash,
      async (sent) => {
        if (!publicClient) return 'success';
        const receipt = await publicClient.waitForTransactionReceipt({ hash: sent });
        return receipt.status === 'success' ? 'success' : 'reverted';
      },
      [
        () => allowance0.refetch(),
        () => allowance1.refetch(),
        () => balance.refetch(),
        () => preview.refetch(),
      ],
    );
  }

  async function sendDeposit() {
    if (!tenure.hook || parsed0 === null || parsed1 === null) return;
    setStatus('');
    try {
      if (depositDecision.action === 'approve0') {
        const hash = await writeContractAsync({
          address: pool.token0.address,
          abi: mockERC20Abi,
          functionName: 'approve',
          args: [tenure.hook, maxUint256],
        });
        await refresh(hash);
        setStatus(`Approve ${pool.token0.symbol} ${hash}`);
        return;
      }
      if (depositDecision.action === 'approve1') {
        const hash = await writeContractAsync({
          address: pool.token1.address,
          abi: mockERC20Abi,
          functionName: 'approve',
          args: [tenure.hook, maxUint256],
        });
        await refresh(hash);
        setStatus(`Approve ${pool.token1.symbol} ${hash}`);
        return;
      }
      const minShares = applySlippage(preview.data ?? 0n, slipBps);
      const hash = await writeContractAsync({
        address: tenure.hook,
        abi: tenureHookAbi,
        functionName: 'depositLeague',
        args: [pool.id as Hex, parsed0, parsed1, minShares],
      });
      await refresh(hash);
      setStatus(`League deposit ${hash}`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  async function sendWithdraw() {
    if (!tenure.hook) return;
    setStatus('');
    try {
      const hash = await writeContractAsync({
        address: tenure.hook,
        abi: tenureHookAbi,
        functionName: 'withdrawLeague',
        args: [pool.id as Hex, shareAmt, 0n, 0n],
      });
      await refresh(hash);
      setStatus(`League withdraw ${hash}`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  const card = {
    nav: league.nav,
    totalShares: Number(league.totalShares),
    lastRebalanceEpoch: league.lastRebalanceEpoch,
    weights: league.weights.map((w) => ({
      id: w.id,
      name: names.get(w.id) ?? `Strategy ${w.id}`,
      bps: w.bps,
    })),
  };

  return (
    <div className="space-y-4">
      {league.open && card.weights.length > 0 ? (
        <LeagueCard league={card} />
      ) : league.open ? (
        <section className="rounded-md border border-line bg-panel p-5" aria-label="League">
          <h2 className="text-lg font-medium">League</h2>
          <p className="mt-2 text-sm text-muted">
            NAV <span className="num">{card.nav.toFixed(2)}</span>. Rebalance assigns weights after
            funded strategies settle this epoch. Last rebalance epoch{' '}
            <span className="num">{card.lastRebalanceEpoch}</span>.
          </p>
        </section>
      ) : (
        <section className="rounded-md border border-line bg-panel p-5" aria-label="League">
          <h2 className="text-lg font-medium">League</h2>
          <p className="mt-2 text-sm text-muted">
            {league.loading
              ? 'Reading the league module.'
              : 'League deposit opens when the league module is linked.'}
          </p>
        </section>
      )}
      <section className="space-y-4 rounded-md border border-line bg-panel p-5">
        <h2 className="text-lg font-medium">League capital</h2>
        <p className="text-[13px] text-muted">
          Cap {bps(pool.leagueCapBps)} per strategy. Turnover cap {bps(pool.leagueTurnoverBps)} per
          rebalance.
          {league.open && balance.data !== undefined
            ? ` You hold ${balance.data.toString()} League shares.`
            : ''}
        </p>
        <label className="block text-[13px] font-medium text-muted">
          {pool.token0.symbol}
          <input
            className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
            value={amount0}
            onChange={(e) => setAmount0(e.target.value)}
            inputMode="decimal"
          />
        </label>
        <label className="block text-[13px] font-medium text-muted">
          {pool.token1.symbol}
          <input
            className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
            value={amount1}
            onChange={(e) => setAmount1(e.target.value)}
            inputMode="decimal"
          />
        </label>
        {league.open && preview.data !== undefined ? (
          <p className="text-[13px] text-muted">
            previewDepositLeague <span className="num">{preview.data.toString()}</span> shares
          </p>
        ) : null}
        <label className="block text-[13px] font-medium text-muted">
          Slippage floor (bps)
          <input
            className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
            value={slippage}
            onChange={(e) => setSlippage(e.target.value)}
            inputMode="numeric"
          />
        </label>
        <ReasonButton
          label={depositDecision.label}
          reason={depositDecision.reason}
          disabled={depositDecision.disabled || isPending}
          onClick={() => void sendDeposit()}
        />
        <label className="block text-[13px] font-medium text-muted">
          League shares
          <input
            className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
            value={shares}
            onChange={(e) => setShares(e.target.value)}
            inputMode="decimal"
          />
        </label>
        <p className="text-[13px] text-muted">Withdraw sends a minimum of zero for both tokens.</p>
        <ReasonButton
          label={withdrawDecision.label}
          reason={withdrawDecision.reason}
          disabled={withdrawDecision.disabled || isPending}
          onClick={() => void sendWithdraw()}
        />
        {status ? <TxNote text={status} /> : null}
      </section>
    </div>
  );
}
