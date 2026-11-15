import type { Hex } from 'viem';
import { backoffMs, isRevert, type KeeperAction } from './plan';

export interface KeeperCall {
  functionName: 'roll' | 'settle' | 'rebalanceLeague' | 'poke' | 'claimBounty';
  args: readonly unknown[];
}

export interface KeeperSender {
  simulate(call: KeeperCall): Promise<void>;
  send(call: KeeperCall): Promise<Hex>;
}

export interface ExecuteOptions {
  poolId: Hex;
  retries?: number;
  /** When false, `claimBounty` is logged and skipped (ABI not shipped yet). */
  supportsBounty?: boolean;
  sleep?: (ms: number) => Promise<void>;
  log?: (fields: Record<string, unknown>, msg: string) => void;
}

export interface ExecuteReport {
  sent: number;
  skipped: number;
  failed: number;
}

const sleep = (ms: number) => new Promise<void>((r) => setTimeout(r, ms));

export function actionToCall(action: KeeperAction, poolId: Hex): KeeperCall {
  switch (action.kind) {
    case 'roll':
      return { functionName: 'roll', args: [poolId] };
    case 'settle':
      return { functionName: 'settle', args: [action.id] };
    case 'rebalanceLeague':
      return { functionName: 'rebalanceLeague', args: [poolId] };
    case 'poke':
      return { functionName: 'poke', args: [action.id] };
    case 'claimBounty':
      return { functionName: 'claimBounty', args: [poolId] };
  }
}

/**
 * Simulate-then-send. Reverts are logged and skipped (stub hooks must not crash the loop).
 * Transport errors retry with backoff. A revert is not retried, except `settle`: the first
 * revert is held, then that settle is simulated and sent once more after the plan. A mined
 * receipt can revert after simulation succeeds; a later attempt in the same epoch can succeed.
 */
export async function executePlan(
  actions: KeeperAction[],
  sender: KeeperSender,
  opts: ExecuteOptions,
): Promise<ExecuteReport> {
  const report: ExecuteReport = { sent: 0, skipped: 0, failed: 0 };
  const retries = opts.retries ?? 3;
  const wait = opts.sleep ?? sleep;
  const log = opts.log ?? (() => {});
  const retrySettles: KeeperCall[] = [];
  for (const action of actions) {
    if (action.kind === 'claimBounty' && !opts.supportsBounty) {
      log({ action: action.kind }, 'bounty call not in the frozen ABI yet — skipped');
      report.skipped++;
      continue;
    }
    const call = actionToCall(action, opts.poolId);
    let sent = false;
    for (let attempt = 0; attempt <= retries; attempt++) {
      try {
        await sender.simulate(call);
        const hash = await sender.send(call);
        log({ action: action.kind, hash, args: call.args.map(String) }, 'sent');
        report.sent++;
        sent = true;
        break;
      } catch (err) {
        if (isRevert(err)) {
          log(
            { action: action.kind, err: err instanceof Error ? err.message : String(err) },
            'reverted',
          );
          if (action.kind === 'settle') retrySettles.push(call);
          else report.skipped++;
          sent = true;
          break;
        }
        if (attempt === retries) {
          log(
            { action: action.kind, err: err instanceof Error ? err.message : String(err) },
            'failed',
          );
          report.failed++;
          sent = true;
          break;
        }
        await wait(backoffMs(attempt));
      }
    }
    if (!sent) report.failed++;
  }
  for (const call of retrySettles) {
    try {
      await sender.simulate(call);
      const hash = await sender.send(call);
      log({ action: 'settle', hash, retry: true }, 'sent');
      report.sent++;
    } catch (err) {
      const text = err instanceof Error ? err.message : String(err);
      if (isRevert(err)) {
        log({ action: 'settle', err: text, retry: true }, 'reverted');
        report.skipped++;
      } else {
        log({ action: 'settle', err: text, retry: true }, 'failed');
        report.failed++;
      }
    }
  }
  return report;
}

export interface LoopMetrics {
  loops: number;
  sent: number;
  skipped: number;
  failed: number;
}

export function addMetrics(m: LoopMetrics, r: ExecuteReport): LoopMetrics {
  return {
    loops: m.loops + 1,
    sent: m.sent + r.sent,
    skipped: m.skipped + r.skipped,
    failed: m.failed + r.failed,
  };
}
