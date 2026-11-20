/** Shadow registration arguments shared by `tenure register` and `/manage`. */
import type { Address, Hex } from 'viem';

export const ZERO_ADDRESS = '0x0000000000000000000000000000000000000000' as const;
export const ZERO_BYTES32 = `0x${'0'.repeat(64)}` as Hex;

/** Decimal string → WAD. `3` is 3e18, `0.5` is 0.5e18. */
export function parseWad(raw: string): bigint {
  const trimmed = raw.trim();
  if (!/^\d+(\.\d+)?$/.test(trimmed)) throw new Error(`not a wad amount: ${raw}`);
  const [whole, frac = ''] = trimmed.split('.');
  const padded = (frac + '0'.repeat(18)).slice(0, 18);
  return BigInt(whole ?? '0') * 10n ** 18n + BigInt(padded);
}

export interface RegisterDraft {
  pool: Hex;
  manager: Address;
  operator: Address;
  program: Address;
  programParams: Hex;
  lower: number;
  upper: number;
  coreWeightBps: number;
  perfFeeBps: number;
  gate?: Address;
  backtestHash?: Hex;
  claimedAlphaBps?: number;
  claimedDDBps?: number;
  agentId?: bigint;
}

/** Registration backtest fields. An empty hash stores the zero bytes32 and hides the badge. */
export function backtestDeclaration(input: { hash?: string; alpha?: string; dd?: string }): {
  backtestHash: Hex;
  claimedAlphaBps: number;
  claimedDDBps: number;
} {
  const hash = (input.hash ?? '').trim();
  const backtestHash = (hash === '' ? ZERO_BYTES32 : hash) as Hex;
  if (backtestHash !== ZERO_BYTES32 && !/^0x[0-9a-fA-F]{64}$/.test(backtestHash)) {
    throw new Error('backtest hash must be bytes32');
  }
  const claimedAlphaBps =
    input.alpha === undefined || input.alpha.trim() === '' ? 0 : Number(input.alpha);
  const claimedDDBps = input.dd === undefined || input.dd.trim() === '' ? 0 : Number(input.dd);
  if (!Number.isInteger(claimedAlphaBps) || !Number.isInteger(claimedDDBps)) {
    throw new Error('claimed alpha and drawdown must be integers');
  }
  return { backtestHash, claimedAlphaBps, claimedDDBps };
}

export function registerArgs(d: RegisterDraft) {
  return {
    pool: d.pool,
    manager: d.manager,
    operator: d.operator,
    program: d.program,
    programParams: d.programParams,
    initialTarget: {
      lower: d.lower,
      upper: d.upper,
      coreWeightBps: d.coreWeightBps,
    },
    perfFeeBps: d.perfFeeBps,
    gate: d.gate ?? ZERO_ADDRESS,
    backtestHash: d.backtestHash ?? ZERO_BYTES32,
    claimedAlphaBps: d.claimedAlphaBps ?? 0,
    claimedDDBps: d.claimedDDBps ?? 0,
    agentId: d.agentId ?? 0n,
  } as const;
}
