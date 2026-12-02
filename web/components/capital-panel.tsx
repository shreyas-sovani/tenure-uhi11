'use client';

import { useState } from 'react';
import { formatUnits, maxUint256, type Address, type Hex } from 'viem';
import { useAccount, usePublicClient, useReadContract, useWriteContract } from 'wagmi';
import { ReasonButton } from '@/components/reason-button';
import { TxNote } from '@/components/tx-note';
import { applySlippage, parseTokenAmount } from '@agent/ux/amounts';
import { decideDeposit, decideSwitch, decideWithdraw } from '@agent/ux/reasons';
import { refreshAfterSend } from '@agent/ux/refresh';
import { mockERC20Abi, tenureHookAbi } from '@/lib/abi';
import { isMock } from '@/lib/mock';
import { useTenure } from '@/lib/useTenure';
import type { PoolView, StrategyView } from '@/lib/world';

const ZERO = '0x0000000000000000000000000000000000000000' as Address;

function shareAmount(raw: string): bigint {
  const whole = raw.trim().split('.')[0] ?? '';
  if (!/^\d+$/.test(whole)) return 0n;
  return BigInt(whole);
}

function errorText(err: unknown): string {
  const parts: string[] = [];
  const seen = new Set<unknown>();
  let current: unknown = err;
  while (current != null && typeof current === 'object' && !seen.has(current)) {
    seen.add(current);
    const record = current as {
      message?: unknown;
      metaMessages?: unknown;
      cause?: unknown;
    };
    if (typeof record.message === 'string') parts.push(record.message);
    if (Array.isArray(record.metaMessages)) {
      for (const line of record.metaMessages) {
        if (typeof line === 'string') parts.push(line);
      }
    }
    current = record.cause;
  }
  return parts.join('\n');
}

export function CapitalPanel({
  strategy,
  others,
  pool,
  live,
}: {
  strategy: StrategyView;
  others: StrategyView[];
  pool?: PoolView;
  live?: boolean;
}) {
  const { address, isConnected } = useAccount();
  const tenure = useTenure();
  const mock = isMock();
  const chainLive = Boolean(live && pool && tenure.ready && tenure.hook);
  const [amount0, setAmount0] = useState('1');
  const [amount1, setAmount1] = useState('1');
  const [shares, setShares] = useState('1');
  const [slippage, setSlippage] = useState('50');
  const [to, setTo] = useState(others.find((s) => s.id !== strategy.id)?.id ?? strategy.id);
  const [status, setStatus] = useState('');
  const { writeContractAsync, isPending } = useWriteContract();
  const publicClient = usePublicClient();

  const hook = tenure.hook ?? ZERO;
  const id = BigInt(strategy.id);
  const parsed0 = chainLive && pool ? parseTokenAmount(amount0, pool.token0.decimals) : null;
  const parsed1 = chainLive && pool ? parseTokenAmount(amount1, pool.token1.decimals) : null;
  const slipBps = Number(slippage);
  const shareAmt = shareAmount(shares);

  const allowance0 = useReadContract({
    address: pool?.token0.address ?? ZERO,
    abi: mockERC20Abi,
    functionName: 'allowance',
    args: [address ?? ZERO, hook],
    query: { enabled: chainLive && address !== undefined },
  });
  const allowance1 = useReadContract({
    address: pool?.token1.address ?? ZERO,
    abi: mockERC20Abi,
    functionName: 'allowance',
    args: [address ?? ZERO, hook],
    query: { enabled: chainLive && address !== undefined },
  });
  const balance0 = useReadContract({
    address: pool?.token0.address ?? ZERO,
    abi: mockERC20Abi,
    functionName: 'balanceOf',
    args: [address ?? ZERO],
    query: { enabled: chainLive && address !== undefined },
  });
  const balance1 = useReadContract({
    address: pool?.token1.address ?? ZERO,
    abi: mockERC20Abi,
    functionName: 'balanceOf',
    args: [address ?? ZERO],
    query: { enabled: chainLive && address !== undefined },
  });
  const balance = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'sharesOf',
    args: [id, address ?? ZERO],
    query: { enabled: chainLive && address !== undefined },
  });
  const hookStrategy = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'getStrategy',
    args: [id],
    query: { enabled: chainLive },
  });
  const previewIn = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'previewDeposit',
    args: [id, parsed0 ?? 0n, parsed1 ?? 0n],
    query: {
      enabled: chainLive && parsed0 !== null && parsed1 !== null && (parsed0 > 0n || parsed1 > 0n),
    },
  });
  const previewOut = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'previewWithdraw',
    args: [id, shareAmt],
    query: { enabled: chainLive && shareAmt > 0n },
  });

  const amt0 = chainLive ? (parsed0 ?? 0n) : amount0.trim() === '' ? 0n : 1n;
  const amt1 = chainLive ? (parsed1 ?? 0n) : amount1.trim() === '' ? 0n : 1n;
  const deposit = decideDeposit({
    connected: isConnected,
    mock,
    stage: strategy.stage,
    depositsPaused: pool?.depositsPaused ?? false,
    gateDenied: false,
    amount0: amt0,
    amount1: amt1,
    allowance0: chainLive ? (allowance0.data ?? 0n) : 0n,
    allowance1: chainLive ? (allowance1.data ?? 0n) : 1n,
    balance0: balance0.data,
    balance1: balance1.data,
    symbol0: pool?.token0.symbol,
    symbol1: pool?.token1.symbol,
  });
  const balancesReady =
    !chainLive ||
    (balance0.isSuccess && balance1.isSuccess) ||
    balance0.isError ||
    balance1.isError;
  const depositDecision =
    chainLive && deposit.action === 'deposit' && !balancesReady
      ? { ...deposit, disabled: true, reason: 'Reading token balances' }
      : chainLive && deposit.action === 'deposit' && !previewIn.isSuccess
        ? { ...deposit, disabled: true, reason: 'Waiting for previewDeposit' }
        : deposit;
  const isManager =
    address !== undefined && address.toLowerCase() === strategy.manager.toLowerCase();
  const bonded = hookStrategy.data?.bondedShares;
  const withdraw = decideWithdraw({
    connected: isConnected,
    mock,
    shares: shareAmt,
    balance: chainLive ? (balance.data ?? 0n) : 100n,
    bondedShares: bonded,
    isManager,
  });
  const withdrawDecision =
    chainLive && isManager && (hookStrategy.isLoading || hookStrategy.isPending)
      ? {
          action: 'none' as const,
          disabled: true,
          reason: 'Reading the bond lock',
          label: 'Withdraw',
        }
      : chainLive && withdraw.action === 'withdraw' && !previewOut.isSuccess
        ? { ...withdraw, disabled: true, reason: 'Waiting for previewWithdraw' }
        : withdraw;
  const dest = others.find((s) => s.id === to);
  const shareBalance = chainLive ? (balance.data ?? 0n) : 100n;
  const sw = decideSwitch({
    connected: isConnected,
    mock,
    fromId: strategy.id,
    toId: to,
    shares: shareAmt,
    balance: shareBalance,
    destStage: dest?.stage ?? 'None',
    destGateDenied: false,
    destPaused: pool?.depositsPaused ?? false,
  });
  const bondLocksSwitch =
    sw.action === 'switch' &&
    isManager &&
    bonded !== undefined &&
    bonded > 0n &&
    shareBalance - shareAmt < bonded;
  const previewSwitchEnabled = chainLive && sw.action === 'switch' && !bondLocksSwitch;
  const preview = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'previewSwitch',
    args: [BigInt(strategy.id), BigInt(to), shareAmt],
    query: { enabled: previewSwitchEnabled },
  });
  let switchDecision = sw;
  if (bondLocksSwitch) {
    switchDecision = {
      ...sw,
      disabled: true,
      reason: 'Bond is locked until unbond after the cooldown',
      label: 'Switch',
    };
  } else if (previewSwitchEnabled && preview.isError) {
    switchDecision = {
      ...sw,
      disabled: true,
      reason: /notimplemented/i.test(errorText(preview.error))
        ? 'switchStrategy still reverts.'
        : 'previewSwitch reverted',
      label: 'Switch',
    };
  } else if (previewSwitchEnabled && preview.isSuccess && preview.data === 0n) {
    switchDecision = {
      ...sw,
      disabled: true,
      reason: 'previewSwitch returned no shares',
      label: 'Switch',
    };
  } else if (previewSwitchEnabled && !preview.isSuccess) {
    switchDecision = {
      ...sw,
      disabled: true,
      reason: 'Waiting for previewSwitch',
      label: 'Switch',
    };
  }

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
        () => balance0.refetch(),
        () => balance1.refetch(),
        () => balance.refetch(),
        () => previewIn.refetch(),
        () => previewOut.refetch(),
        () => preview.refetch(),
      ],
    );
  }

  async function send(kind: 'deposit' | 'withdraw' | 'faucet') {
    if (!pool || !tenure.hook) return;
    setStatus('');
    try {
      if (kind === 'faucet') {
        const h0 = await writeContractAsync({
          address: pool.token0.address,
          abi: mockERC20Abi,
          functionName: 'faucet',
          args: [1000n * 10n ** BigInt(pool.token0.decimals)],
        });
        await refresh(h0);
        setStatus(`Minted test ${pool.token0.symbol}. Confirm the ${pool.token1.symbol} mint.`);
        const h1 = await writeContractAsync({
          address: pool.token1.address,
          abi: mockERC20Abi,
          functionName: 'faucet',
          args: [1000n * 10n ** BigInt(pool.token1.decimals)],
        });
        await refresh(h1);
        setStatus(`Minted test ${pool.token0.symbol} ${h0} and ${pool.token1.symbol} ${h1}`);
        return;
      }
      if (kind === 'deposit') {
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
        const minShares = applySlippage(previewIn.data ?? 0n, slipBps);
        const hash = await writeContractAsync({
          address: tenure.hook,
          abi: tenureHookAbi,
          functionName: 'deposit',
          args: [id, parsed0 ?? 0n, parsed1 ?? 0n, minShares],
        });
        await refresh(hash);
        setStatus(`Deposit ${hash}`);
        return;
      }
      const mins = previewOut.data ?? ([0n, 0n] as const);
      const hash = await writeContractAsync({
        address: tenure.hook,
        abi: tenureHookAbi,
        functionName: 'withdraw',
        args: [id, shareAmt, applySlippage(mins[0], slipBps), applySlippage(mins[1], slipBps)],
      });
      await refresh(hash);
      setStatus(`Withdraw ${hash}`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  async function sendSwitch() {
    if (!tenure.hook || !previewSwitchEnabled || preview.data === undefined) return;
    const minShares = applySlippage(preview.data, slipBps);
    setStatus('');
    try {
      const hash = await writeContractAsync({
        address: tenure.hook,
        abi: tenureHookAbi,
        functionName: 'switchStrategy',
        args: [BigInt(strategy.id), BigInt(to), shareAmt, minShares],
      });
      await refresh(hash);
      setStatus(`Switch ${hash}`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  const token0 = pool?.token0.symbol ?? 'token0';
  const token1 = pool?.token1.symbol ?? 'token1';
  return (
    <section
      className="space-y-4 rounded-md border border-line bg-panel p-5"
      aria-label="Deposit, withdraw, or switch"
    >
      <h2 className="text-lg font-medium">Capital</h2>
      <p className="text-[13px] text-muted">
        {chainLive
          ? 'Deposit and withdraw call the hook. Switch sends when previewSwitch succeeds.'
          : 'Mock mode shows the button reasons without sending.'}
      </p>
      {chainLive ? (
        <ReasonButton
          label="Mint test tokens"
          reason={isConnected ? '' : 'Connect a wallet'}
          disabled={!isConnected || isPending}
          onClick={() => void send('faucet')}
        />
      ) : null}
      <label className="block text-[13px] font-medium text-muted">
        {token0} amount
        {balance0.data !== undefined && pool
          ? ` · balance ${formatUnits(balance0.data, pool.token0.decimals)}`
          : ''}
        <input
          className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
          value={amount0}
          onChange={(e) => setAmount0(e.target.value)}
          inputMode="decimal"
        />
      </label>
      {chainLive ? (
        <label className="block text-[13px] font-medium text-muted">
          {token1} amount
          {balance1.data !== undefined && pool
            ? ` · balance ${formatUnits(balance1.data, pool.token1.decimals)}`
            : ''}
          <input
            className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
            value={amount1}
            onChange={(e) => setAmount1(e.target.value)}
            inputMode="decimal"
          />
        </label>
      ) : null}
      {chainLive && previewIn.data !== undefined ? (
        <p className="text-[13px] text-muted">
          previewDeposit <span className="num">{previewIn.data.toString()}</span> shares
        </p>
      ) : null}
      <ReasonButton
        label={depositDecision.label}
        reason={depositDecision.reason}
        disabled={depositDecision.disabled || isPending}
        onClick={chainLive ? () => void send('deposit') : undefined}
      />
      <label className="block text-[13px] font-medium text-muted">
        Shares
        {chainLive && balance.data !== undefined ? ` (you have ${balance.data.toString()})` : ''}
        <input
          className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
          value={shares}
          onChange={(e) => setShares(e.target.value)}
          inputMode="decimal"
        />
      </label>
      {chainLive && previewOut.data ? (
        <p className="text-[13px] text-muted">
          previewWithdraw <span className="num">{previewOut.data[0].toString()}</span> {token0} /{' '}
          <span className="num">{previewOut.data[1].toString()}</span> {token1}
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
      {bonded !== undefined && bonded > 0n ? (
        <p className="text-[13px] text-muted">
          {`Bonded shares locked: ${bonded.toString()}. The manager withdraws those shares after unbond.`}
        </p>
      ) : null}
      <ReasonButton
        label={withdrawDecision.label}
        reason={withdrawDecision.reason}
        disabled={withdrawDecision.disabled || isPending}
        onClick={chainLive ? () => void send('withdraw') : undefined}
      />
      <label className="block text-[13px] font-medium text-muted">
        Switch into
        <select
          className="mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent"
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
      {previewSwitchEnabled && preview.isSuccess && preview.data !== undefined ? (
        <p className="text-[13px] text-muted">
          previewSwitch <span className="num">{preview.data.toString()}</span> shares
        </p>
      ) : null}
      {dest?.gate != null ? (
        <p className="text-[13px] text-muted">
          This destination has a gate. The switch call checks it.
        </p>
      ) : null}
      <ReasonButton
        label={switchDecision.label}
        reason={switchDecision.reason}
        disabled={switchDecision.disabled || isPending}
        onClick={chainLive ? () => void sendSwitch() : undefined}
      />
      {strategy.stage === 'Frozen' ? (
        <p className="text-[13px] text-loss">
          Withdrawals stay open while frozen. The manager&apos;s bonded shares stay locked until
          unbond.
        </p>
      ) : null}
      {status ? <TxNote text={status} /> : null}
    </section>
  );
}
