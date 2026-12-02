/** Why a depositor or manager button is disabled. Empty reason means the action can be sent. */

export type StageName = 'None' | 'Shadow' | 'Seeded' | 'Funded' | 'Frozen' | 'Retired';

/**
 * A kill burns bonded shares only for a Funded strategy whose drawdown has reached
 * the slash line. Shadow and Seeded do not slash. Matches `LadderLib.evaluate`.
 */
export function slashOnKill(stage: StageName, maxDdBps: number, dSlashBps: number): boolean {
  return stage === 'Funded' && maxDdBps >= dSlashBps;
}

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
  /** When both are set, a deposit larger than either balance stays disabled. */
  balance0?: bigint;
  balance1?: bigint;
  symbol0?: string;
  symbol1?: string;
}

/** Empty when both amounts fit. A zero balance with a positive amount names the mint path. */
export function depositShortfall(c: {
  amount0: bigint;
  amount1: bigint;
  balance0: bigint;
  balance1: bigint;
  symbol0: string;
  symbol1: string;
}): string {
  const short0 = c.amount0 > c.balance0;
  const short1 = c.amount1 > c.balance1;
  if (!short0 && !short1) return '';
  if (short1 && !short0 && c.balance1 === 0n && c.amount1 > 0n) {
    return `Not enough ${c.symbol1}. Mint test ${c.symbol1}, or set that amount to 0 to deposit ${c.symbol0} only.`;
  }
  if (short0 && !short1) return `Not enough ${c.symbol0}.`;
  if (short1 && !short0) return `Not enough ${c.symbol1}.`;
  return `Not enough ${c.symbol0} or ${c.symbol1}.`;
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
  if (c.balance0 !== undefined && c.balance1 !== undefined) {
    const reason = depositShortfall({
      amount0: c.amount0,
      amount1: c.amount1,
      balance0: c.balance0,
      balance1: c.balance1,
      symbol0: c.symbol0 ?? 'token0',
      symbol1: c.symbol1 ?? 'token1',
    });
    if (reason) return { action: 'none', disabled: true, reason, label: 'Deposit' };
  }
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
  bondedShares?: bigint;
  isManager?: boolean;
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
  if (
    c.isManager === true &&
    c.bondedShares !== undefined &&
    c.bondedShares > 0n &&
    c.balance - c.shares < c.bondedShares
  )
    return {
      action: 'none',
      disabled: true,
      reason: 'Bond is locked until unbond after the cooldown',
      label: 'Withdraw',
    };
  return { action: 'withdraw', disabled: false, reason: '', label: 'Withdraw' };
}

export interface UnbondContext {
  connected: boolean;
  mock: boolean;
  isManager: boolean;
  stage: StageName;
  now: number; // unix seconds; 0 means the timestamp is not loaded yet
  unbondAt: number;
  bondedShares: bigint;
}

export function decideUnbond(c: UnbondContext): {
  disabled: boolean;
  reason: string;
  label: string;
} {
  if (c.mock)
    return { disabled: true, reason: 'Mock mode does not send transactions', label: 'Unbond' };
  if (!c.connected || !c.isManager)
    return { disabled: true, reason: 'Connect the manager wallet', label: 'Unbond' };
  if (c.stage !== 'Frozen' && c.stage !== 'Retired')
    return {
      disabled: true,
      reason: 'Unbond opens after the strategy is Frozen or Retired',
      label: 'Unbond',
    };
  if (c.bondedShares === 0n)
    return { disabled: true, reason: 'No bonded shares are locked', label: 'Unbond' };
  if (c.now === 0)
    return { disabled: true, reason: 'Waiting for the block timestamp', label: 'Unbond' };
  if (c.now < c.unbondAt)
    return { disabled: true, reason: `Cooldown until ${c.unbondAt}`, label: 'Unbond' };
  return { disabled: false, reason: '', label: 'Unbond' };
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

export interface LeagueDepositContext {
  connected: boolean;
  mock: boolean;
  linked: boolean;
  depositsPaused: boolean;
  amount0: bigint;
  amount1: bigint;
  allowance0: bigint;
  allowance1: bigint;
}

export function decideLeagueDeposit(c: LeagueDepositContext): ActionDecision {
  if (c.mock)
    return {
      action: 'none',
      disabled: true,
      reason: 'Mock mode does not send transactions',
      label: 'Deposit to League',
    };
  if (!c.connected)
    return {
      action: 'none',
      disabled: true,
      reason: 'Connect a wallet',
      label: 'Deposit to League',
    };
  if (!c.linked)
    return {
      action: 'none',
      disabled: true,
      reason: 'League deposit opens when the league module is linked',
      label: 'Deposit to League',
    };
  if (c.depositsPaused)
    return {
      action: 'none',
      disabled: true,
      reason: 'Curator paused deposits',
      label: 'Deposit to League',
    };
  if (c.amount0 === 0n && c.amount1 === 0n)
    return {
      action: 'none',
      disabled: true,
      reason: 'Enter an amount',
      label: 'Deposit to League',
    };
  if (c.amount0 > c.allowance0)
    return { action: 'approve0', disabled: false, reason: '', label: 'Approve token0' };
  if (c.amount1 > c.allowance1)
    return { action: 'approve1', disabled: false, reason: '', label: 'Approve token1' };
  return { action: 'deposit', disabled: false, reason: '', label: 'Deposit to League' };
}

export interface LeagueWithdrawContext {
  connected: boolean;
  mock: boolean;
  linked: boolean;
  shares: bigint;
  balance: bigint;
}

export function decideLeagueWithdraw(c: LeagueWithdrawContext): ActionDecision {
  if (c.mock)
    return {
      action: 'none',
      disabled: true,
      reason: 'Mock mode does not send transactions',
      label: 'Withdraw from League',
    };
  if (!c.connected)
    return {
      action: 'none',
      disabled: true,
      reason: 'Connect a wallet',
      label: 'Withdraw from League',
    };
  if (!c.linked)
    return {
      action: 'none',
      disabled: true,
      reason: 'League withdraw opens when the league module is linked',
      label: 'Withdraw from League',
    };
  if (c.shares === 0n)
    return {
      action: 'none',
      disabled: true,
      reason: 'Enter shares to withdraw',
      label: 'Withdraw from League',
    };
  if (c.shares > c.balance)
    return {
      action: 'none',
      disabled: true,
      reason: 'Amount exceeds your League shares',
      label: 'Withdraw from League',
    };
  return { action: 'withdraw', disabled: false, reason: '', label: 'Withdraw from League' };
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

/** Compare the latest observation's alpha with the registration claim. No history means no badge. */
export function liveBacktest(input: {
  claimedAlphaBps: number | null;
  claimedDdBps: number | null;
  latestAlphaBps: number | null;
  maxDdBps: number;
}): ReturnType<typeof divergence> | null {
  if (
    input.claimedAlphaBps === null ||
    input.claimedDdBps === null ||
    input.latestAlphaBps === null
  ) {
    return null;
  }
  return divergence(
    { alphaBps: input.latestAlphaBps, ddBps: input.maxDdBps },
    { alphaBps: input.claimedAlphaBps, ddBps: input.claimedDdBps },
  );
}

const CHAIN_NAMES: Record<number, string> = {
  11155111: 'Ethereum Sepolia',
  84532: 'Base Sepolia',
  31337: 'Anvil',
};

/** Pool-page fee sentence. Only the Ethereum Sepolia hook still ignores the directional cap. */
export function directionalFeeNote(chainId: number): string {
  const charged =
    'A cap above zero charges more when a swap adds to the heavy Funded token and less when it reduces the skew. The charged fee is not a getPool field.';
  if (chainId === 11155111) {
    return `The fee shown is the stored base fee. The hook on Ethereum Sepolia still charges that stored fee. ${charged}`;
  }
  return `The fee shown is the stored base fee. This hook applies the directional override when the cap is above zero. ${charged}`;
}

/** Shadow-fee sentence. `getShadowFees` reverts on the Ethereum Sepolia hook. */
export function shadowFeeNote(chainId: number): string {
  if (chainId === 11155111) {
    return "This hook's deployed bytecode credits the raw shadow fee. A later deploy scales an in-range leg by active liquidity over active plus virtual, and getShadowFees returns those raw and adjusted totals. That view reverts on the current Sepolia hook.";
  }
  return 'getShadowFees returns the raw shadow fee and the capacity-adjusted fee. In range the credit is raw times active liquidity over active plus virtual.';
}

/** Shown only when a connected wallet is on a chain other than the app default. */
export function decideChainSwitch(
  connected: boolean,
  chainId: number,
  expected: number,
): { show: boolean; label: string } {
  if (!connected || chainId === expected) return { show: false, label: '' };
  const name = CHAIN_NAMES[expected] ?? `chain ${expected}`;
  return { show: true, label: `Switch to ${name}` };
}
