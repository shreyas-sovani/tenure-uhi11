/**
 * Flow simulator planning — backlog B1.3.
 * Dataset `amountSpecified` is a positive exact-input. Uniswap v4 treats a negative
 * `amountSpecified` as exact-in, so the planned call negates the scaled amount.
 */
import { MAX_SQRT_PRICE, MIN_SQRT_PRICE } from '../math/tick';
import type { DatasetSwap } from '../data/dataset';

export const PPM = 1_000_000n;

export interface FlowOptions {
  /** Parts per million of the dataset amount to send (10_000 = 1% = scale 0.01). */
  scalePpm: number;
  /** Slippage applied to the post-swap sqrt price to build a limit. Basis points. */
  slippageBps: number;
}

export interface PlannedSwap {
  index: number;
  zeroForOne: boolean;
  /** Signed v4 amount. Negative = exact input. */
  amountSpecified: bigint;
  sqrtPriceLimitX96: bigint;
  block: number;
  ts: number;
}

export type PlanResult =
  { ok: true; swap: PlannedSwap } | { ok: false; index: number; reason: string };

export function parseScale(scale: string): number {
  const n = Number(scale);
  if (!Number.isFinite(n) || n <= 0 || n > 1)
    throw new Error(`scale must be in (0, 1], got ${scale}`);
  return Math.round(n * 1_000_000);
}

export function scaleExactIn(amount: bigint, scalePpm: number): bigint {
  if (amount < 0n) throw new Error('dataset amountSpecified is a positive exact-in');
  if (scalePpm <= 0) return 0n;
  return (amount * BigInt(scalePpm)) / PPM;
}

/** v4 exact-in is a negative amountSpecified. */
export function v4ExactIn(positiveAmount: bigint): bigint {
  if (positiveAmount <= 0n) throw new Error('exact-in amount must be positive');
  return -positiveAmount;
}

export function sqrtPriceLimit(
  zeroForOne: boolean,
  sqrtPriceX96: bigint,
  slippageBps: number,
): bigint {
  const bps = BigInt(Math.min(9_999, Math.max(0, slippageBps)));
  if (zeroForOne) {
    let limit = (sqrtPriceX96 * (10_000n - bps)) / 10_000n;
    if (limit <= MIN_SQRT_PRICE) limit = MIN_SQRT_PRICE + 1n;
    return limit;
  }
  let limit = (sqrtPriceX96 * (10_000n + bps)) / 10_000n;
  if (limit >= MAX_SQRT_PRICE) limit = MAX_SQRT_PRICE - 1n;
  return limit;
}

export function planSwap(swap: DatasetSwap, index: number, opts: FlowOptions): PlanResult {
  let amount: bigint;
  try {
    amount = scaleExactIn(BigInt(swap.amountSpecified), opts.scalePpm);
  } catch (err) {
    return { ok: false, index, reason: err instanceof Error ? err.message : String(err) };
  }
  if (amount === 0n) return { ok: false, index, reason: 'scaled amount is 0' };
  let sqrt: bigint;
  try {
    sqrt = BigInt(swap.sqrtPriceAfter);
  } catch {
    return { ok: false, index, reason: 'bad sqrtPriceAfter' };
  }
  return {
    ok: true,
    swap: {
      index,
      zeroForOne: swap.zeroForOne,
      amountSpecified: v4ExactIn(amount),
      sqrtPriceLimitX96: sqrtPriceLimit(swap.zeroForOne, sqrt, opts.slippageBps),
      block: swap.block,
      ts: swap.ts,
    },
  };
}

/** Deployment router, or the explicit flag when the deployment file omits PoolSwapTest. */
export function flowRouter(deploymentRouter?: string, flag?: string): string {
  const router = flag && flag.length > 0 ? flag : deploymentRouter;
  if (!router) throw new Error('deployment has no poolSwapTest; pass --swap-router');
  return router;
}

export function replayDelayMs(deltaSec: number, speed: number): number {
  if (speed <= 0) throw new Error('speed must be > 0');
  if (deltaSec <= 0) return 0;
  return Math.max(0, Math.round((deltaSec * 1000) / speed));
}

export function sliceSwaps<T>(swaps: readonly T[], offset: number, limit: number): T[] {
  if (!Number.isInteger(offset) || offset < 0)
    throw new Error('--offset must be a non-negative integer');
  if (!Number.isInteger(limit) || limit < 0)
    throw new Error('--limit must be a non-negative integer');
  const rest = swaps.slice(offset);
  return limit > 0 ? rest.slice(0, limit) : rest;
}

export interface FlowSender {
  simulate(swap: PlannedSwap): Promise<void>;
  send(swap: PlannedSwap): Promise<void>;
}

export interface ReplayReport {
  planned: number;
  sent: number;
  skipped: number;
  failed: number;
}

export async function replaySwaps(
  swaps: DatasetSwap[],
  opts: FlowOptions & { speed: number },
  sender: FlowSender,
  hooks: {
    sleep?: (ms: number) => Promise<void>;
    log?: (m: string) => void;
    isRevert?: (e: unknown) => boolean;
  } = {},
): Promise<ReplayReport> {
  const report: ReplayReport = { planned: swaps.length, sent: 0, skipped: 0, failed: 0 };
  const sleep = hooks.sleep ?? ((ms: number) => new Promise((r) => setTimeout(r, ms)));
  const log = hooks.log ?? (() => {});
  const revert =
    hooks.isRevert ?? ((e: unknown) => /revert/i.test(e instanceof Error ? e.message : String(e)));
  let prevTs = swaps[0]?.ts ?? 0;
  for (let i = 0; i < swaps.length; i++) {
    const swap = swaps[i]!;
    const delay = replayDelayMs(swap.ts - prevTs, opts.speed);
    prevTs = swap.ts;
    if (delay > 0) await sleep(delay);
    const planned = planSwap(swap, i, opts);
    if (!planned.ok) {
      report.skipped++;
      log(`skip ${i}: ${planned.reason}`);
      continue;
    }
    try {
      await sender.simulate(planned.swap);
      await sender.send(planned.swap);
      report.sent++;
    } catch (err) {
      if (revert(err)) {
        report.skipped++;
        log(`skip ${i}: ${err instanceof Error ? err.message : String(err)}`);
      } else {
        report.failed++;
        log(`fail ${i}: ${err instanceof Error ? err.message : String(err)}`);
      }
    }
  }
  return report;
}
