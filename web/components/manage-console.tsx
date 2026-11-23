'use client';

import { useState } from 'react';
import { isAddress, maxUint256, type Address, type Hex } from 'viem';
import {
  useAccount,
  useBlock,
  useChainId,
  usePublicClient,
  useReadContract,
  useSignTypedData,
  useWriteContract,
} from 'wagmi';
import { encodeVolbandParams, DEFAULT_VOLBAND } from '@agent/brains/volband';
import { intentDomain, targetTypes } from '@agent/eip712';
import { prepareTarget } from '@agent/policy';
import { parseWad, registerArgs, ZERO_ADDRESS, ZERO_BYTES32 } from '@agent/register';
import { parseTokenAmount } from '@agent/ux/amounts';
import { refreshAfterSend } from '@agent/ux/refresh';
import { decideUnbond } from '@agent/ux/reasons';
import { Meter } from '@/components/meter';
import { ReasonButton } from '@/components/reason-button';
import { TxNote } from '@/components/tx-note';
import { mockERC20Abi, tenureHookAbi } from '@/lib/abi';
import { bps } from '@/lib/format';
import { isMock } from '@/lib/mock';
import { useTenure } from '@/lib/useTenure';
import { useWorld } from '@/lib/use-world';
import type { PoolView, StrategyView } from '@/lib/world';

const ZERO = ZERO_ADDRESS;
const field =
  'mt-1 w-full rounded-sm border border-line bg-white px-3 py-2.5 text-sm text-fg placeholder:text-muted focus:border-accent focus:outline focus:outline-2 focus:outline-accent';

function same(a?: string, b?: string): boolean {
  return a !== undefined && b !== undefined && a.toLowerCase() === b.toLowerCase();
}

export function ManageConsole() {
  const world = useWorld();
  const tenure = useTenure();
  const mock = isMock();
  const { address, isConnected } = useAccount();
  const [poolId, setPoolId] = useState('');
  const pool = world.pools.find((p) => p.id === poolId) ?? world.pools[0];
  const strategies = pool ? world.strategies(pool.id) : [];
  const live = Boolean(world.live && pool && tenure.hook);
  const hook = tenure.hook ?? ZERO;
  const cfg = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'getPool',
    args: [pool?.id ?? ZERO_BYTES32],
    query: { enabled: live && pool !== undefined },
  });
  const programAddr = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'defaultProgram',
    query: { enabled: live },
  });

  if (world.loading && world.pools.length === 0) {
    return <p className="text-sm text-muted">Reading pools.</p>;
  }
  if (!pool) {
    return <p className="text-sm text-muted">No pool on this chain or in the demo book.</p>;
  }

  return (
    <div className="space-y-6">
      <header>
        <h1 className="text-2xl font-medium">Manage</h1>
        <p className="mt-1 max-w-2xl text-sm text-muted">
          Register a shadow against the quote-token bond, sign an EIP-712 target, or point the
          strategy at VolBand. A Shadow posts its bond with postBond once it is ladder-eligible or
          fast-tracked, and unbond releases bonded shares after Frozen or Retired once the cooldown
          has passed.
        </p>
      </header>
      {world.banner ? (
        <p
          className="rounded-sm border border-accent/40 bg-accent/10 px-3 py-2 text-sm"
          role="status"
        >
          {world.banner}
        </p>
      ) : null}
      <label className="block text-[13px] font-medium text-muted">
        Pool
        <select className={field} value={pool.id} onChange={(e) => setPoolId(e.target.value)}>
          {world.pools.map((p) => (
            <option key={p.id} value={p.id}>
              {p.label}
            </option>
          ))}
        </select>
      </label>
      <RegisterForm
        key={pool.id}
        pool={pool}
        live={live}
        mock={mock}
        hook={hook}
        connected={isConnected}
        address={address}
        bond={cfg.data?.ladder.bondReg}
        quote={
          cfg.data
            ? cfg.data.quoteIsCurrency0
              ? cfg.data.key.currency0
              : cfg.data.key.currency1
            : undefined
        }
        quoteSymbol={pool.quoteIsToken0 ? pool.token0.symbol : pool.token1.symbol}
        volband={programAddr.data}
        cap={pool.perfFeeCapBps}
      />
      <TargetForm
        key={`${pool.id}:${strategies.map((s) => s.id).join(',')}`}
        pool={pool}
        strategies={strategies}
        live={live}
        mock={mock}
        hook={hook}
        connected={isConnected}
        address={address}
      />
    </div>
  );
}

function RegisterForm({
  pool,
  live,
  mock,
  hook,
  connected,
  address,
  bond,
  quote,
  quoteSymbol,
  volband,
  cap,
}: {
  pool: PoolView;
  live: boolean;
  mock: boolean;
  hook: Address;
  connected: boolean;
  address?: Address;
  bond?: bigint;
  quote?: Address;
  quoteSymbol: string;
  volband?: Address;
  cap: number;
}) {
  const { writeContractAsync, isPending } = useWriteContract();
  const publicClient = usePublicClient();
  const [operator, setOperator] = useState(address ?? '');
  const [fee, setFee] = useState('500');
  const [mode, setMode] = useState<'intent' | 'volband'>('intent');
  const [k, setK] = useState(String(DEFAULT_VOLBAND.k));
  const [horizon, setHorizon] = useState(String(DEFAULT_VOLBAND.horizonBlocks));
  const [tau, setTau] = useState('0.5');
  const [minHalf, setMinHalf] = useState(String(DEFAULT_VOLBAND.minW));
  const [maxHalf, setMaxHalf] = useState(String(DEFAULT_VOLBAND.maxW));
  const [lower, setLower] = useState(String(pool.valuationTick - 600));
  const [upper, setUpper] = useState(String(pool.valuationTick + 600));
  const [core, setCore] = useState('10000');
  const [gate, setGate] = useState('');
  const [backtest, setBacktest] = useState('');
  const [claimedAlpha, setClaimedAlpha] = useState('');
  const [claimedDd, setClaimedDd] = useState('');
  const [agentId, setAgentId] = useState('');
  const [status, setStatus] = useState('');
  const allowance = useReadContract({
    address: quote ?? ZERO,
    abi: mockERC20Abi,
    functionName: 'allowance',
    args: [address ?? ZERO, hook],
    query: { enabled: live && address !== undefined && quote !== undefined },
  });
  const prepared = prepareTarget({
    tickLower: Number(lower),
    tickUpper: Number(upper),
    coreWeightBps: Number(core),
    spacing: pool.tickSpacing,
    valTick: pool.valuationTick,
    minWidth: pool.policy.minWidth,
    maxWidth: pool.policy.maxWidth,
    maxOffset: pool.policy.maxOffset,
    minTargetInterval: pool.policy.minTargetInterval,
    now: 1,
    lastTargetAt: 0,
  });
  const feeN = Number(fee);
  const feeBad = !Number.isInteger(feeN) || feeN < 0 || feeN > cap;
  const operatorOk = isAddress(operator);
  const needsApprove = live && (bond ?? 0n) > 0n && (allowance.data ?? 0n) < (bond ?? 0n);
  const gateOk = gate.trim() === '' || isAddress(gate.trim());
  const backtestOk = backtest.trim() === '' || /^0x[0-9a-fA-F]{64}$/.test(backtest.trim());
  let reason = '';
  if (mock) reason = 'Mock mode does not send transactions';
  else if (!live) reason = 'This chain has no live pool';
  else if (!connected) reason = 'Connect the manager wallet';
  else if (!operatorOk) reason = 'Operator must be an address';
  else if (feeBad) reason = `Fee must be an integer from 0 to ${cap}`;
  else if (!gateOk) reason = 'Gate must be an address or empty';
  else if (!backtestOk) reason = 'Backtest hash must be a bytes32 or empty';
  else if (bond === undefined) reason = 'Reading the registration bond';
  else if (mode === 'volband' && !volband) reason = 'Reading VolBandProgram';
  else if (prepared.errors.length > 0) reason = prepared.errors[0] ?? '';
  const disabled = reason !== '' || isPending;

  async function refresh(hash: Hex) {
    await refreshAfterSend(
      hash,
      async (sent) => {
        if (!publicClient) return 'success';
        const receipt = await publicClient.waitForTransactionReceipt({ hash: sent });
        return receipt.status === 'success' ? 'success' : 'reverted';
      },
      [() => allowance.refetch()],
    );
  }

  async function send() {
    if (!quote || bond === undefined || !address) return;
    setStatus('');
    try {
      if (needsApprove) {
        const hash = await writeContractAsync({
          address: quote,
          abi: mockERC20Abi,
          functionName: 'approve',
          args: [hook, maxUint256],
        });
        await refresh(hash);
        setStatus(`Approve ${quoteSymbol} ${hash}`);
        return;
      }
      const program = mode === 'volband' ? (volband ?? ZERO) : ZERO;
      const programParams =
        mode === 'volband'
          ? encodeVolbandParams({
              kWad: parseWad(k),
              horizonBlocks: BigInt(horizon),
              tauWad: parseWad(tau),
              minHalf: Number(minHalf),
              maxHalf: Number(maxHalf),
              coreWeightBps: Number(core),
            })
          : '0x';
      const hash = await writeContractAsync({
        address: hook,
        abi: tenureHookAbi,
        functionName: 'registerStrategy',
        args: [
          registerArgs({
            pool: pool.id,
            manager: address,
            operator: operator as Address,
            program,
            programParams,
            lower: prepared.tickLower,
            upper: prepared.tickUpper,
            coreWeightBps: Number(core),
            perfFeeBps: feeN,
            gate: gate.trim() === '' ? ZERO : (gate.trim() as Address),
            backtestHash: backtest.trim() === '' ? ZERO_BYTES32 : (backtest.trim() as Hex),
            claimedAlphaBps: claimedAlpha.trim() === '' ? 0 : Number(claimedAlpha),
            claimedDDBps: claimedDd.trim() === '' ? 0 : Number(claimedDd),
            agentId: agentId.trim() === '' ? 0n : BigInt(agentId),
          }),
        ],
      });
      setStatus(`Registered ${hash}. The new id is in StrategyRegistered.`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  return (
    <section className="space-y-4 rounded-md border border-line bg-panel p-5">
      <h2 className="text-lg font-medium">Register a shadow</h2>
      <p className="text-[13px] text-muted">
        Bond {bond === undefined ? '…' : bond.toString()} raw {quoteSymbol}. The connected wallet is
        the manager. Raises of the fee wait until the next epoch; this sets the opening fee.
      </p>
      <div className="grid gap-3 md:grid-cols-2">
        <label className="text-[13px] font-medium text-muted">
          Operator
          <input className={field} value={operator} onChange={(e) => setOperator(e.target.value)} />
        </label>
        <label className="text-[13px] font-medium text-muted">
          Performance fee (bps, cap {cap})
          <input className={field} value={fee} onChange={(e) => setFee(e.target.value)} />
        </label>
        <label className="text-[13px] font-medium text-muted">
          Brain
          <select
            className={field}
            value={mode}
            onChange={(e) => setMode(e.target.value === 'volband' ? 'volband' : 'intent')}
          >
            <option value="intent">Intent (you sign targets)</option>
            <option value="volband">VolBandProgram</option>
          </select>
        </label>
        <label className="text-[13px] font-medium text-muted">
          Core weight (bps)
          <input className={field} value={core} onChange={(e) => setCore(e.target.value)} />
        </label>
        {mode === 'volband' ? (
          <>
            <label className="text-[13px] font-medium text-muted">
              k
              <input className={field} value={k} onChange={(e) => setK(e.target.value)} />
            </label>
            <label className="text-[13px] font-medium text-muted">
              Horizon (blocks)
              <input
                className={field}
                value={horizon}
                onChange={(e) => setHorizon(e.target.value)}
              />
            </label>
            <label className="text-[13px] font-medium text-muted">
              tau
              <input className={field} value={tau} onChange={(e) => setTau(e.target.value)} />
            </label>
            <label className="text-[13px] font-medium text-muted">
              Min / max half
              <span className="mt-1 flex gap-2">
                <input
                  className={field}
                  value={minHalf}
                  onChange={(e) => setMinHalf(e.target.value)}
                />
                <input
                  className={field}
                  value={maxHalf}
                  onChange={(e) => setMaxHalf(e.target.value)}
                />
              </span>
            </label>
          </>
        ) : null}
        <label className="text-[13px] font-medium text-muted">
          Tick lower
          <input className={field} value={lower} onChange={(e) => setLower(e.target.value)} />
        </label>
        <label className="text-[13px] font-medium text-muted">
          Tick upper
          <input className={field} value={upper} onChange={(e) => setUpper(e.target.value)} />
        </label>
        <label className="text-[13px] font-medium text-muted">
          Gate (optional)
          <input className={field} value={gate} onChange={(e) => setGate(e.target.value)} />
        </label>
        <label className="text-[13px] font-medium text-muted">
          Backtest hash (optional bytes32)
          <input className={field} value={backtest} onChange={(e) => setBacktest(e.target.value)} />
        </label>
        <label className="text-[13px] font-medium text-muted">
          Claimed alpha (bps, optional)
          <input
            className={field}
            value={claimedAlpha}
            onChange={(e) => setClaimedAlpha(e.target.value)}
          />
        </label>
        <label className="text-[13px] font-medium text-muted">
          Claimed drawdown (bps, optional)
          <input
            className={field}
            value={claimedDd}
            onChange={(e) => setClaimedDd(e.target.value)}
          />
        </label>
        <label className="text-[13px] font-medium text-muted">
          ERC-8004 agent id (optional)
          <input className={field} value={agentId} onChange={(e) => setAgentId(e.target.value)} />
        </label>
      </div>
      <PolicyList errors={prepared.errors} width={prepared.tickUpper - prepared.tickLower} />
      <ReasonButton
        label={needsApprove ? `Approve ${quoteSymbol} bond` : 'Register shadow'}
        reason={reason}
        disabled={disabled}
        onClick={() => void send()}
      />
      {status ? <TxNote text={status} /> : null}
    </section>
  );
}

function TargetForm({
  pool,
  strategies,
  live,
  mock,
  hook,
  connected,
  address,
}: {
  pool: PoolView;
  strategies: StrategyView[];
  live: boolean;
  mock: boolean;
  hook: Address;
  connected: boolean;
  address?: Address;
}) {
  const { writeContractAsync, isPending } = useWriteContract();
  const publicClient = usePublicClient();
  const { signTypedDataAsync } = useSignTypedData();
  const chainId = useChainId();
  const block = useBlock({ query: { enabled: live } });
  const [id, setId] = useState(strategies[0]?.id ?? '');
  const strategy = strategies.find((s) => s.id === id) ?? strategies[0];
  const [lower, setLower] = useState(String(strategy?.lower ?? pool.valuationTick - 600));
  const [upper, setUpper] = useState(String(strategy?.upper ?? pool.valuationTick + 600));
  const [core, setCore] = useState(String(strategy?.coreWeightBps ?? 10000));
  const [fee, setFee] = useState(String(strategy?.feeBps ?? 0));
  const [operator, setOperator] = useState(strategy?.operator ?? '');
  const [bond0, setBond0] = useState('0');
  const [bond1, setBond1] = useState('1000');
  const [status, setStatus] = useState('');
  const sid = BigInt(strategy?.id ?? '0');
  const tracked = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'isFastTracked',
    args: [sid],
    query: { enabled: live && strategy !== undefined },
  });
  const hookStrategy = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'getStrategy',
    args: [sid],
    query: { enabled: live && strategy !== undefined },
  });
  const ladder = useReadContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'getLadderProgress',
    args: [sid],
    query: { enabled: live && strategy !== undefined },
  });
  const allow0 = useReadContract({
    address: pool.token0.address,
    abi: mockERC20Abi,
    functionName: 'allowance',
    args: [address ?? ZERO, hook],
    query: { enabled: live && address !== undefined },
  });
  const allow1 = useReadContract({
    address: pool.token1.address,
    abi: mockERC20Abi,
    functionName: 'allowance',
    args: [address ?? ZERO, hook],
    query: { enabled: live && address !== undefined },
  });
  const now = Number(block.data?.timestamp ?? 0);
  const prepared = prepareTarget({
    tickLower: Number(lower),
    tickUpper: Number(upper),
    coreWeightBps: Number(core),
    spacing: pool.tickSpacing,
    valTick: pool.valuationTick,
    minWidth: pool.policy.minWidth,
    maxWidth: pool.policy.maxWidth,
    maxOffset: pool.policy.maxOffset,
    minTargetInterval: pool.policy.minTargetInterval,
    now: now || 1,
    lastTargetAt: strategy?.lastTargetAt ?? 0,
  });
  if (!strategy) {
    return (
      <section className="rounded-md border border-line bg-panel p-5 text-sm text-muted">
        This pool has no strategies yet.
      </section>
    );
  }
  const selected = strategy;
  const signer = same(address, selected.manager) || same(address, selected.operator);
  const isManager = same(address, selected.manager);
  let signReason = '';
  if (mock) signReason = 'Mock mode does not sign or submit';
  else if (!live) signReason = 'This chain has no live pool';
  else if (!connected) signReason = 'Connect the manager or operator wallet';
  else if (selected.manager === ZERO && selected.operator === ZERO)
    signReason = 'DEFAULT has no manager. Register a shadow to sign targets.';
  else if (!signer) signReason = 'Connect the manager or the operator';
  else if (!block.data) signReason = 'Waiting for the block timestamp';
  else if (prepared.errors.length > 0) signReason = prepared.errors[0] ?? '';
  const managerReason = mock
    ? 'Mock mode does not send transactions'
    : !connected
      ? 'Connect the manager wallet'
      : !isManager
        ? 'Connect the manager wallet'
        : '';
  const retireReason =
    managerReason || (selected.stage === 'Shadow' ? '' : 'Retire is only open for a Shadow');
  const unbondBase = decideUnbond({
    connected,
    mock,
    isManager,
    stage: selected.stage,
    now,
    unbondAt: selected.unbondAt,
    bondedShares: hookStrategy.data?.bondedShares ?? 0n,
  });
  const readingBond =
    live &&
    (selected.stage === 'Frozen' || selected.stage === 'Retired') &&
    (hookStrategy.isLoading || hookStrategy.isPending);
  const unbond =
    !mock && !live
      ? { disabled: true, reason: 'This chain has no live pool', label: 'Unbond' }
      : readingBond
        ? { disabled: true, reason: 'Reading bonded shares', label: 'Unbond' }
        : unbondBase;
  const feeN = Number(fee);
  const feeReason =
    managerReason ||
    (!Number.isInteger(feeN) || feeN < 0 || feeN > pool.perfFeeCapBps
      ? `Fee must be an integer from 0 to ${pool.perfFeeCapBps}`
      : '');

  async function submit() {
    if (!block.data) return;
    setStatus('');
    try {
      const message = {
        strategyId: BigInt(selected.id),
        tickLower: prepared.tickLower,
        tickUpper: prepared.tickUpper,
        coreWeightBps: prepared.coreWeightBps,
        nonce: selected.nonce + 1n,
        deadline: block.data.timestamp + 3600n,
      };
      const signature = await signTypedDataAsync({
        domain: intentDomain(chainId, hook),
        types: targetTypes,
        primaryType: 'Target',
        message,
      });
      const hash = await writeContractAsync({
        address: hook,
        abi: tenureHookAbi,
        functionName: 'submitTarget',
        args: [
          BigInt(selected.id),
          {
            lower: prepared.tickLower,
            upper: prepared.tickUpper,
            coreWeightBps: prepared.coreWeightBps,
          },
          message.nonce,
          message.deadline,
          signature,
        ],
      });
      setStatus(`Submitted ${hash}`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  async function sendFee() {
    setStatus('');
    try {
      const hash = await writeContractAsync({
        address: hook,
        abi: tenureHookAbi,
        functionName: 'setFee',
        args: [BigInt(selected.id), feeN],
      });
      setStatus(`Fee set ${hash}. A raise applies next epoch.`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  async function sendOperator() {
    if (!isAddress(operator)) {
      setStatus('Operator must be an address');
      return;
    }
    setStatus('');
    try {
      const hash = await writeContractAsync({
        address: hook,
        abi: tenureHookAbi,
        functionName: 'setOperator',
        args: [BigInt(selected.id), operator],
      });
      setStatus(`Operator set ${hash}`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  const amt0 = parseTokenAmount(bond0, pool.token0.decimals);
  const amt1 = parseTokenAmount(bond1, pool.token1.decimals);
  const fastTracked = tracked.data === true;
  const ladderEligible = ladder.data?.eligible === true;
  let bondReason = '';
  let bondLabel = 'Post bond';
  if (mock) bondReason = 'Mock mode does not send transactions';
  else if (!live) bondReason = 'This chain has no live pool';
  else if (!connected) bondReason = 'Connect the manager wallet';
  else if (!isManager) bondReason = 'Connect the manager wallet';
  else if (selected.stage !== 'Shadow') bondReason = 'Post bond is only open for a Shadow';
  else if (ladder.isLoading || tracked.isLoading) bondReason = 'Reading ladder progress';
  else if (!ladderEligible && !fastTracked)
    bondReason = 'Not eligible yet. Wait for the ladder, or ask the curator to fast-track.';
  else if (amt0 === null || amt1 === null) bondReason = 'Enter both bond amounts';
  else if (amt0 === 0n && amt1 === 0n) bondReason = 'Enter a bond of at least the pool minimum';
  else if ((allow0.data ?? 0n) < amt0) bondLabel = `Approve ${pool.token0.symbol}`;
  else if ((allow1.data ?? 0n) < amt1) bondLabel = `Approve ${pool.token1.symbol}`;

  async function refreshBond(hash: Hex) {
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

  async function sendBond() {
    if (amt0 === null || amt1 === null) return;
    setStatus('');
    try {
      if ((allow0.data ?? 0n) < amt0) {
        const hash = await writeContractAsync({
          address: pool.token0.address,
          abi: mockERC20Abi,
          functionName: 'approve',
          args: [hook, maxUint256],
        });
        await refreshBond(hash);
        setStatus(`Approve ${pool.token0.symbol} ${hash}`);
        return;
      }
      if ((allow1.data ?? 0n) < amt1) {
        const hash = await writeContractAsync({
          address: pool.token1.address,
          abi: mockERC20Abi,
          functionName: 'approve',
          args: [hook, maxUint256],
        });
        await refreshBond(hash);
        setStatus(`Approve ${pool.token1.symbol} ${hash}`);
        return;
      }
      const hash = await writeContractAsync({
        address: hook,
        abi: tenureHookAbi,
        functionName: 'postBond',
        args: [sid, amt0, amt1],
      });
      setStatus(`Bond posted ${hash}. The strategy is Seeded and the shares are locked.`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  async function sendRetire() {
    setStatus('');
    try {
      const hash = await writeContractAsync({
        address: hook,
        abi: tenureHookAbi,
        functionName: 'retire',
        args: [BigInt(selected.id)],
      });
      setStatus(`Retired ${hash}. 90% of the bond returns; 10% stays in the sensor reserve.`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  async function sendUnbond() {
    setStatus('');
    try {
      const hash = await writeContractAsync({
        address: hook,
        abi: tenureHookAbi,
        functionName: 'unbond',
        args: [BigInt(selected.id)],
      });
      setStatus(`Unbonded ${hash}. Bonded shares are cleared; withdraw moves the tokens.`);
    } catch (err) {
      setStatus(err instanceof Error ? err.message : String(err));
    }
  }

  return (
    <section className="space-y-4 rounded-md border border-line bg-panel p-5">
      <h2 className="text-lg font-medium">Strategy</h2>
      <label className="block text-[13px] font-medium text-muted">
        Strategy
        <select
          className={field}
          value={strategy.id}
          onChange={(e) => {
            const next = strategies.find((s) => s.id === e.target.value);
            setId(e.target.value);
            if (!next) return;
            setLower(String(next.lower));
            setUpper(String(next.upper));
            setCore(String(next.coreWeightBps));
            setFee(String(next.feeBps));
            setOperator(next.operator);
          }}
        >
          {strategies.map((s) => (
            <option key={s.id} value={s.id}>
              {s.name} · {s.stage}
            </option>
          ))}
        </select>
      </label>
      <div className="grid gap-3 md:grid-cols-2">
        <Meter
          label="Observations"
          value={strategy.n}
          max={Math.max(strategy.nRequired, 1)}
          hint={`${strategy.n}/${strategy.nRequired}`}
        />
        <Meter
          label="Evidence"
          value={strategy.evidence}
          max={Math.max(strategy.evidenceRequired, 0.01)}
          hint={`${strategy.evidence.toFixed(2)} / ${strategy.evidenceRequired.toFixed(2)}`}
        />
      </div>
      <p className="text-[13px] text-muted">
        {strategy.stage === 'Shadow' && !strategy.eligible
          ? `Not promoted yet: need ${strategy.nRequired} observations (have ${strategy.n}) and evidence ${strategy.evidenceRequired.toFixed(2)}.`
          : `Stage ${strategy.stage}. Drawdown ${bps(strategy.maxDdBps)} against ${bps(strategy.ddLimitBps)}.`}
      </p>
      <div className="grid gap-3 md:grid-cols-2">
        <label className="text-[13px] font-medium text-muted">
          Tick lower
          <input className={field} value={lower} onChange={(e) => setLower(e.target.value)} />
        </label>
        <label className="text-[13px] font-medium text-muted">
          Tick upper
          <input className={field} value={upper} onChange={(e) => setUpper(e.target.value)} />
        </label>
        <label className="text-[13px] font-medium text-muted">
          Core weight (bps)
          <input className={field} value={core} onChange={(e) => setCore(e.target.value)} />
        </label>
        <label className="text-[13px] font-medium text-muted">
          Performance fee (bps)
          <input className={field} value={fee} onChange={(e) => setFee(e.target.value)} />
        </label>
        <label className="text-[13px] font-medium text-muted md:col-span-2">
          Operator
          <input className={field} value={operator} onChange={(e) => setOperator(e.target.value)} />
        </label>
      </div>
      <PolicyList errors={prepared.errors} width={prepared.tickUpper - prepared.tickLower} />
      <div className="grid gap-3 md:grid-cols-2">
        <ReasonButton
          label="Sign and submit target"
          reason={signReason}
          disabled={signReason !== '' || isPending}
          onClick={() => void submit()}
        />
        <ReasonButton
          label="Set fee"
          reason={feeReason}
          disabled={feeReason !== '' || isPending}
          onClick={() => void sendFee()}
        />
        <ReasonButton
          label="Set operator"
          reason={managerReason}
          disabled={managerReason !== '' || isPending}
          onClick={() => void sendOperator()}
        />
        <ReasonButton
          label="Retire"
          reason={retireReason}
          disabled={retireReason !== '' || isPending}
          onClick={() => void sendRetire()}
        />
        <ReasonButton
          label={unbond.label}
          reason={unbond.reason}
          disabled={unbond.disabled || isPending}
          onClick={() => void sendUnbond()}
        />
        <label className="text-[13px] font-medium text-muted">
          Bond {pool.token0.symbol}
          <input className={field} value={bond0} onChange={(e) => setBond0(e.target.value)} />
        </label>
        <label className="text-[13px] font-medium text-muted">
          Bond {pool.token1.symbol}
          <input className={field} value={bond1} onChange={(e) => setBond1(e.target.value)} />
        </label>
        <ReasonButton
          label={bondLabel}
          reason={bondReason}
          disabled={bondReason !== '' || isPending}
          onClick={() => void sendBond()}
        />
      </div>
      {live ? (
        <p className="text-sm text-muted">
          Sign and submit reshapes immediately. Source queueTarget stores a signed target for the
          next swap. A failed apply stays queued for reapply and is not tried again on later swaps.
          The Sepolia hook does not have those calls.
        </p>
      ) : null}
      {status ? <TxNote text={status} /> : null}
    </section>
  );
}

function PolicyList({ errors, width }: { errors: string[]; width: number }) {
  return (
    <div className="text-sm">
      <p className="text-[13px] font-medium uppercase tracking-wide text-muted">Policy preview</p>
      {errors.length === 0 ? (
        <p className="text-gain">Inside policy. Width {width} after alignment.</p>
      ) : (
        <ul className="list-disc pl-4 text-loss">
          {errors.map((e) => (
            <li key={e}>{e}</li>
          ))}
        </ul>
      )}
    </div>
  );
}
