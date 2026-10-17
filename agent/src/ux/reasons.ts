/** Why a depositor or manager button is disabled. Empty reason means the action can be sent. */

export type StageName = 'None' | 'Shadow' | 'Seeded' | 'Funded' | 'Frozen' | 'Retired';

export interface DepositContext {
  connected: boolean;
  mock: boolean;
  stage: StageName;
  depositsPaused: boolean;
  gateDenied: boolean;
  amount0: bigint;
  amount1: bigint;
  allowance0: bigint;
  allowance1: bigint;
}

export type DepositAction = 'approve0' | 'approve1' | 'deposit';

export interface ActionDecision {
  action: DepositAction | 'withdraw' | 'switch' | 'none';
  disabled: boolean;
  reason: string;
  label: string;
}

export function decideDeposit(c: DepositContext): ActionDecision {
  if (c.mock)
    return {
      action: 'none',
      disabled: true,
      reason: 'Mock mode does not send transactions',
      label: 'Deposit',
    };
  if (!c.connected)
    return { action: 'none', disabled: true, reason: 'Connect a wallet', label: 'Deposit' };
  if (c.depositsPaused)
    return { action: 'none', disabled: true, reason: 'Curator paused deposits', label: 'Deposit' };
  if (c.stage === 'Frozen')
    return {
      action: 'none',
      disabled: true,
      reason: 'Frozen strategies do not take deposits',
      label: 'Deposit',
    };
  if (c.stage !== 'Funded')
    return {
      action: 'none',
      disabled: true,
      reason: 'Deposits are only open for Funded strategies',
      label: 'Deposit',
    };
  if (c.gateDenied)
    return { action: 'none', disabled: true, reason: 'Gate denied this address', label: 'Deposit' };
  if (c.amount0 === 0n && c.amount1 === 0n)
    return { action: 'none', disabled: true, reason: 'Enter an amount', label: 'Deposit' };
  if (c.amount0 > c.allowance0)
    return { action: 'approve0', disabled: false, reason: '', label: 'Approve token0' };
  if (c.amount1 > c.allowance1)
    return { action: 'approve1', disabled: false, reason: '', label: 'Approve token1' };
  return { action: 'deposit', disabled: false, reason: '', label: 'Deposit' };
}

export interface WithdrawContext {
  connected: boolean;
  mock: boolean;
  shares: bigint;
  balance: bigint;
}

export function decideWithdraw(c: WithdrawContext): ActionDecision {
  if (c.mock)
    return {
      action: 'none',
      disabled: true,
      reason: 'Mock mode does not send transactions',
      label: 'Withdraw',
    };
  if (!c.connected)
    return { action: 'none', disabled: true, reason: 'Connect a wallet', label: 'Withdraw' };
  if (c.shares === 0n)
    return {
      action: 'none',
      disabled: true,
      reason: 'Enter shares to withdraw',
      label: 'Withdraw',
    };
  if (c.shares > c.balance)
    return {
      action: 'none',
      disabled: true,
      reason: 'Amount exceeds your shares',
      label: 'Withdraw',
    };
  return { action: 'withdraw', disabled: false, reason: '', label: 'Withdraw' };
}

export interface SwitchContext {
  connected: boolean;
  mock: boolean;
  fromId: string;
  toId: string;
  shares: bigint;
  balance: bigint;
  destStage: StageName;
  destGateDenied: boolean;
  destPaused: boolean;
}

export function decideSwitch(c: SwitchContext): ActionDecision {
  if (c.mock)
    return {
      action: 'none',
      disabled: true,
      reason: 'Mock mode does not send transactions',
      label: 'Switch',
    };
  if (!c.connected)
    return { action: 'none', disabled: true, reason: 'Connect a wallet', label: 'Switch' };
  if (c.fromId === c.toId)
    return { action: 'none', disabled: true, reason: 'Pick a different strategy', label: 'Switch' };
  if (c.destStage !== 'Funded')
    return {
      action: 'none',
      disabled: true,
      reason: 'Destination must be Funded',
      label: 'Switch',
    };
  if (c.destPaused)
    return {
      action: 'none',
      disabled: true,
      reason: 'Deposits to the destination pool are paused',
      label: 'Switch',
    };
  if (c.destGateDenied)
    return {
      action: 'none',
      disabled: true,
      reason: 'Destination gate denied this address',
      label: 'Switch',
    };
  if (c.shares === 0n)
    return { action: 'none', disabled: true, reason: 'Enter shares to switch', label: 'Switch' };
  if (c.shares > c.balance)
    return {
      action: 'none',
      disabled: true,
      reason: 'Amount exceeds your shares',
      label: 'Switch',
    };
  return { action: 'switch', disabled: false, reason: '', label: 'Switch' };
}

/** Live evidence vs the backtest the manager declared at registration (P1 S4). */
export function divergence(
  live: { alphaBps: number; ddBps: number },
  claimed: { alphaBps: number; ddBps: number },
) {
  const alphaGap = live.alphaBps - claimed.alphaBps;
  const ddGap = live.ddBps - claimed.ddBps;
  return {
    alphaGap,
    ddGap,
    worse: alphaGap < 0 || ddGap > 0,
  };
}
