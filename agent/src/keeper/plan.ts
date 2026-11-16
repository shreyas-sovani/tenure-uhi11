/** Keeper ordering — PRD §8.1 / backlog B1.2, B2.3, B4.5. Pure: no RPC. */

export interface StrategySnap {
  id: bigint;
  /** Checkpoint epoch already settled. */
  cpEpoch: number;
  hasProgram: boolean;
  /** False when `settle` would revert (Frozen, Retired, None). Omitted means settleable. */
  settleable?: boolean;
}

/** Shadow, Seeded, and Funded. Frozen and Retired revert `WrongStage`. */
export function stageCanSettle(stage: number): boolean {
  return stage === 1 || stage === 2 || stage === 3;
}

export interface KeeperSnap {
  now: number;
  epoch: number;
  epochStart: number;
  epochLength: number;
  lastLeagueEpoch: number;
  /**
   * False when the `LEAGUE` immutable is the zero address, so `rebalanceLeague` would revert
   * `NotImplemented`. Omitted means the module is linked.
   */
  leagueLinked?: boolean;
  /**
   * `pool.fundedIds`. When present, plan `rebalanceLeague` only if every id is in `strategies`
   * and will be at the target epoch by the end of this plan (already there, or settleable and
   * behind so settle runs first). Omitted keeps the epoch-only rule.
   */
  fundedIds?: readonly bigint[];
  /** Epoch in which a bounty was last claimed. 0 if never. */
  bountyEpoch?: number;
  strategies: StrategySnap[];
}

export type KeeperAction =
  | { kind: 'roll' }
  | { kind: 'settle'; id: bigint }
  | { kind: 'rebalanceLeague' }
  | { kind: 'poke'; id: bigint }
  | { kind: 'claimBounty' };

export interface PlanOptions {
  /** Include a bounty claim after roll (P1 S8). The runner sends it only if the ABI has the call. */
  bounty?: boolean;
}

/**
 * roll (if the epoch clock is due) → settle strategies whose checkpoint is behind the
 * epoch that will be current after this plan → rebalanceLeague once per epoch → poke programs.
 * A funded id that cannot reach that epoch in this plan suppresses rebalance. Idempotent: a snap
 * that already reflects those effects yields only pokes.
 */
export function planKeeper(snap: KeeperSnap, opts: PlanOptions = {}): KeeperAction[] {
  if (snap.epochLength <= 0) throw new Error('epochLength must be > 0');
  const actions: KeeperAction[] = [];
  const due = snap.now >= snap.epochStart + snap.epochLength;
  if (due) actions.push({ kind: 'roll' });
  const targetEpoch = due ? snap.epoch + 1 : snap.epoch;
  for (const s of snap.strategies) {
    if (s.settleable !== false && s.cpEpoch < targetEpoch)
      actions.push({ kind: 'settle', id: s.id });
  }
  if (
    snap.leagueLinked !== false &&
    snap.lastLeagueEpoch < targetEpoch &&
    fundedIdsReady(snap, targetEpoch)
  )
    actions.push({ kind: 'rebalanceLeague' });
  for (const s of snap.strategies) {
    if (s.hasProgram) actions.push({ kind: 'poke', id: s.id });
  }
  if (opts.bounty && (snap.bountyEpoch ?? 0) < targetEpoch) actions.push({ kind: 'claimBounty' });
  return actions;
}

/**
 * Omitted `fundedIds` is ready. Otherwise every funded id must be in `strategies` and either
 * already at `targetEpoch`, or settleable and behind so the settle queued above makes it current.
 */
function fundedIdsReady(snap: KeeperSnap, targetEpoch: number): boolean {
  if (snap.fundedIds === undefined) return true;
  for (const id of snap.fundedIds) {
    const strategy = snap.strategies.find((s) => s.id === id);
    if (!strategy) return false;
    if (strategy.cpEpoch >= targetEpoch) continue;
    if (strategy.settleable === false) return false;
  }
  return true;
}

/** Exponential backoff capped at 30s. Attempt 0 → 250ms. */
export function backoffMs(attempt: number): number {
  if (attempt < 0) return 250;
  return Math.min(30_000, 250 * 2 ** attempt);
}

export function isRevert(err: unknown): boolean {
  const m = (err instanceof Error ? err.message : String(err)).toLowerCase();
  return /revert|notimplemented|execution reverted|0x08c379a0/.test(m);
}
