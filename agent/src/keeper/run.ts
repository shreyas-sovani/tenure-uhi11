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

/**
 * Gas limit pinned on `settle` and `rebalanceLeague`.
 *
 * The deployed Sepolia hook outlines `applyLadder`. A settle limited to 820805
 * gas handed that frame 15943 gas and it died on a cold SLOAD (`0x53beec97…`).
 * The same call at limit 1041146 handed the frame 40662 gas, used 24881, and the
 * transaction used 1000282 (`0x9a073155…`). `eth_estimateGas` returns the failing
 * limit because the low-gas path reverts without a reason, so these sends do not
 * use the estimate.
 */
export const LADDER_TX_GAS = 2_000_000n;

export function transactionGas(kind: string): bigint | undefined {
  if (kind === 'settle' || kind === 'rebalanceLeague') return LADDER_TX_GAS;
  return undefined;
}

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

/** A revert that a second attempt in this pass cannot fix. */
function terminalRevert(err: unknown): boolean {
  const text = err instanceof Error ? err.message : String(err);
  return text.includes('LeagueAlreadyRebalanced') || text.includes('LeagueNotReady');
}

function alreadyObserved(err: unknown): boolean {
  const text = err instanceof Error ? err.message : String(err);
  return text.includes('AlreadyObserved');
}

function shortReason(err: unknown): string {
  const text = err instanceof Error ? err.message : String(err);
  const named = text.match(/Error: ([A-Za-z0-9_]+(?:\([^)]*\))?)/);
  if (named?.[1]) return named[1];
  if (text.includes('receipt status 0')) return 'receipt status 0';
  return (text.split('\n', 1)[0] ?? text).slice(0, 160);
}

function epochNotDue(err: unknown): boolean {
  const text = err instanceof Error ? err.message : String(err);
  return text.includes('EpochNotDue');
}

/**
 * Simulate-then-send. Reverts are logged and skipped (stub hooks must not crash the loop).
 * Transport errors retry with backoff. A revert is not retried, except `settle` and
 * `rebalanceLeague`: each is simulated and sent once more before the next action. The settle
 * retry lands the observation before `rebalanceLeague`. The rebalance retry covers a receipt
 * that reverts after simulation succeeded. `LeagueAlreadyRebalanced` and `LeagueNotReady`
 * are not retried. `AlreadyObserved` waits briefly and is read once more, because the first
 * read can be stale just after `roll`, and it is sent only if that second read succeeds.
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
  for (const action of actions) {
    if (action.kind === 'claimBounty' && !opts.supportsBounty) {
      log(
        { action: action.kind },
        'bounty is paid inside settle and roll on a future deploy — this hook has no separate claim',
      );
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
          if (action.kind === 'roll' && epochNotDue(err)) {
            log({ action: action.kind, args: call.args.map(String) }, 'skipped');
            report.skipped++;
            sent = true;
            break;
          }
          const recoverable =
            (action.kind === 'settle' || action.kind === 'rebalanceLeague') && !terminalRevert(err);
          if (!recoverable) {
            log(
              { action: action.kind, err: err instanceof Error ? err.message : String(err) },
              'reverted',
            );
            report.skipped++;
            sent = true;
            break;
          }
          try {
            if (alreadyObserved(err)) await wait(1_500);
            await sender.simulate(call);
            const hash = await sender.send(call);
            log({ action: action.kind, hash, args: call.args.map(String), retry: true }, 'sent');
            report.sent++;
          } catch (retryErr) {
            const text = retryErr instanceof Error ? retryErr.message : String(retryErr);
            if (isRevert(retryErr)) {
              log(
                {
                  action: action.kind,
                  args: call.args.map(String),
                  retry: true,
                  reason: shortReason(retryErr),
                },
                alreadyObserved(retryErr) ? 'skipped' : 'reverted',
              );
              report.skipped++;
            } else {
              log(
                { action: action.kind, err: text, args: call.args.map(String), retry: true },
                'failed',
              );
              report.failed++;
            }
          }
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
