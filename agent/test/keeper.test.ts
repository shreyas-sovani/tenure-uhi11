import { describe, expect, it } from 'vitest';
import { backoffMs, planKeeper, stageCanSettle, type KeeperSnap } from '../src/keeper/plan';
import { actionToCall, executePlan, LADDER_TX_GAS, transactionGas } from '../src/keeper/run';

function snap(over: Partial<KeeperSnap> = {}): KeeperSnap {
  return {
    now: 1_700_000_600,
    epoch: 3,
    epochStart: 1_700_000_000,
    epochLength: 600,
    lastLeagueEpoch: 3,
    strategies: [
      { id: 1n, cpEpoch: 3, hasProgram: true },
      { id: 2n, cpEpoch: 2, hasProgram: false },
    ],
    ...over,
  };
}

describe('keeper plan', () => {
  it('orders roll → settle laggards → rebalance → poke when the epoch is due', () => {
    const actions = planKeeper(snap());
    expect(actions.map((a) => a.kind)).toEqual([
      'roll',
      'settle',
      'settle',
      'rebalanceLeague',
      'poke',
    ]);
    expect(
      actions.filter((a) => a.kind === 'settle').map((a) => (a.kind === 'settle' ? a.id : 0n)),
    ).toEqual([1n, 2n]);
  });

  it('skips roll and rebalance when the epoch is current and the league already ran', () => {
    const actions = planKeeper(snap({ now: 1_700_000_100 }));
    expect(actions.map((a) => a.kind)).toEqual(['settle', 'poke']);
    expect(actions[0]).toEqual({ kind: 'settle', id: 2n });
  });

  it('is idempotent once checkpoints and the league epoch catch up', () => {
    const actions = planKeeper(
      snap({
        now: 1_700_000_100,
        epoch: 4,
        epochStart: 1_700_000_600,
        lastLeagueEpoch: 4,
        strategies: [
          { id: 1n, cpEpoch: 4, hasProgram: true },
          { id: 2n, cpEpoch: 4, hasProgram: false },
        ],
      }),
    );
    expect(actions).toEqual([{ kind: 'poke', id: 1n }]);
  });

  it('appends a bounty claim once per target epoch when enabled', () => {
    const actions = planKeeper(snap({ bountyEpoch: 3 }), { bounty: true });
    expect(actions.at(-1)).toEqual({ kind: 'claimBounty' });
    const again = planKeeper(
      snap({
        epoch: 4,
        now: 1_700_000_700,
        epochStart: 1_700_000_600,
        bountyEpoch: 4,
        lastLeagueEpoch: 4,
        strategies: [],
      }),
      {
        bounty: true,
      },
    );
    expect(again.some((a) => a.kind === 'claimBounty')).toBe(false);
  });

  it('settles a shadow and skips a frozen strategy', () => {
    expect(stageCanSettle(1)).toBe(true);
    expect(stageCanSettle(2)).toBe(true);
    expect(stageCanSettle(3)).toBe(true);
    expect(stageCanSettle(4)).toBe(false);
  });

  it('skips rebalance while the league module is unlinked', () => {
    const actions = planKeeper(snap({ leagueLinked: false }));
    expect(actions.map((a) => a.kind)).toEqual(['roll', 'settle', 'settle', 'poke']);
  });

  it('settles a behind funded id before rebalanceLeague when the epoch is due', () => {
    const actions = planKeeper(
      snap({
        fundedIds: [2n],
        strategies: [
          { id: 1n, cpEpoch: 3, hasProgram: true },
          { id: 2n, cpEpoch: 2, hasProgram: false, settleable: true },
        ],
      }),
    );
    const settleAt = actions.findIndex((a) => a.kind === 'settle' && a.id === 2n);
    const rebalanceAt = actions.findIndex((a) => a.kind === 'rebalanceLeague');
    expect(settleAt).toBeGreaterThanOrEqual(0);
    expect(rebalanceAt).toBeGreaterThan(settleAt);
  });

  it('omits rebalanceLeague when a funded id is behind and not settleable', () => {
    const actions = planKeeper(
      snap({
        fundedIds: [2n],
        strategies: [
          { id: 1n, cpEpoch: 3, hasProgram: true },
          { id: 2n, cpEpoch: 2, hasProgram: false, settleable: false },
        ],
      }),
    );
    expect(actions.some((a) => a.kind === 'rebalanceLeague')).toBe(false);
  });

  it('skips settle for a strategy marked unsettleable', () => {
    const actions = planKeeper(
      snap({
        now: 1_700_000_100,
        strategies: [
          { id: 1n, cpEpoch: 0, hasProgram: true, settleable: true },
          { id: 2n, cpEpoch: 0, hasProgram: false, settleable: false },
        ],
      }),
    );
    expect(actions.filter((a) => a.kind === 'settle')).toEqual([{ kind: 'settle', id: 1n }]);
  });

  it('backs off exponentially and caps at 30s', () => {
    expect(backoffMs(0)).toBe(250);
    expect(backoffMs(1)).toBe(500);
    expect(backoffMs(20)).toBe(30_000);
  });
});

describe('keeper gas', () => {
  it('pins settle and rebalance above the Sepolia applyLadder failure', () => {
    expect(LADDER_TX_GAS).toBe(2_000_000n);
    expect(transactionGas('settle')).toBe(LADDER_TX_GAS);
    expect(transactionGas('rebalanceLeague')).toBe(LADDER_TX_GAS);
    expect(transactionGas('roll')).toBeUndefined();
    expect(transactionGas('poke')).toBeUndefined();
    expect(transactionGas('claimBounty')).toBeUndefined();
  });
});

describe('keeper execute', () => {
  it('logs reverts and does not throw', async () => {
    const report = await executePlan(
      [{ kind: 'roll' }, { kind: 'settle', id: 1n }],
      {
        simulate: async (c) => {
          if (c.functionName === 'roll') throw new Error('NotImplemented()');
        },
        send: async () => '0xabc',
      },
      { poolId: `0x${'11'.repeat(32)}`, sleep: async () => {} },
    );
    expect(report).toEqual({ sent: 1, skipped: 1, failed: 0 });
  });

  it('retries transport errors then sends', async () => {
    let n = 0;
    const report = await executePlan(
      [{ kind: 'poke', id: 4n }],
      {
        simulate: async () => {
          n++;
          if (n < 2) throw new Error('socket hang up');
        },
        send: async () => '0xdef',
      },
      { poolId: `0x${'11'.repeat(32)}`, sleep: async () => {}, retries: 2 },
    );
    expect(report.sent).toBe(1);
    expect(n).toBe(2);
  });

  it('retries a reverted settle send once', async () => {
    let simulations = 0;
    let sends = 0;
    const logs: Record<string, unknown>[] = [];
    const report = await executePlan(
      [{ kind: 'settle', id: 1n }],
      {
        simulate: async () => {
          simulations += 1;
        },
        send: async () => {
          sends += 1;
          if (sends === 1) throw new Error('execution reverted: receipt status 0');
          return '0xabc';
        },
      },
      {
        poolId: `0x${'11'.repeat(32)}`,
        sleep: async () => {},
        log: (fields) => logs.push(fields),
      },
    );
    expect(simulations).toBe(2);
    expect(sends).toBe(2);
    expect(report).toEqual({ sent: 1, skipped: 0, failed: 0 });
    expect(logs).toContainEqual({
      action: 'settle',
      hash: '0xabc',
      args: ['1'],
      retry: true,
    });
    expect(logs.some((row) => 'err' in row)).toBe(false);
  });

  it('does not send when a second read still says AlreadyObserved', async () => {
    let sims = 0;
    let sends = 0;
    let waited = 0;
    const report = await executePlan(
      [{ kind: 'settle', id: 2n }],
      {
        simulate: async () => {
          sims += 1;
          throw new Error('The contract function "settle" reverted. Error: AlreadyObserved()');
        },
        send: async () => {
          sends += 1;
          return '0xabc';
        },
      },
      {
        poolId: `0x${'11'.repeat(32)}`,
        sleep: async (ms) => {
          waited += ms;
        },
      },
    );
    expect(sims).toBe(2);
    expect(sends).toBe(0);
    expect(waited).toBe(1_500);
    expect(report).toEqual({ sent: 0, skipped: 1, failed: 0 });
  });

  it('sends a settle when a later read clears AlreadyObserved', async () => {
    let sims = 0;
    const report = await executePlan(
      [{ kind: 'settle', id: 1n }],
      {
        simulate: async () => {
          sims += 1;
          if (sims === 1) throw new Error('execution reverted: AlreadyObserved()');
        },
        send: async () => '0xabc',
      },
      { poolId: `0x${'11'.repeat(32)}`, sleep: async () => {} },
    );
    expect(sims).toBe(2);
    expect(report).toEqual({ sent: 1, skipped: 0, failed: 0 });
  });

  it('skips a roll that is already not due', async () => {
    const msgs: string[] = [];
    const report = await executePlan(
      [{ kind: 'roll' }, { kind: 'settle', id: 2n }],
      {
        simulate: async (c) => {
          if (c.functionName === 'roll') throw new Error('execution reverted: EpochNotDue()');
        },
        send: async () => '0xabc',
      },
      {
        poolId: `0x${'11'.repeat(32)}`,
        sleep: async () => {},
        log: (_fields, msg) => msgs.push(msg),
      },
    );
    expect(report).toEqual({ sent: 1, skipped: 1, failed: 0 });
    expect(msgs).toEqual(['skipped', 'sent']);
  });

  it('does not retry LeagueNotReady', async () => {
    let sims = 0;
    let sends = 0;
    const report = await executePlan(
      [{ kind: 'rebalanceLeague' }],
      {
        simulate: async () => {
          sims += 1;
          throw new Error('execution reverted: LeagueNotReady()');
        },
        send: async () => {
          sends += 1;
          return '0xabc';
        },
      },
      { poolId: `0x${'11'.repeat(32)}`, sleep: async () => {} },
    );
    expect(sims).toBe(1);
    expect(sends).toBe(0);
    expect(report).toEqual({ sent: 0, skipped: 1, failed: 0 });
  });

  it('retries a reverted rebalance once before the next action', async () => {
    const order: string[] = [];
    let sends = 0;
    const report = await executePlan(
      [{ kind: 'rebalanceLeague' }, { kind: 'poke', id: 1n }],
      {
        simulate: async (c) => {
          order.push(`sim:${c.functionName}`);
        },
        send: async (c) => {
          sends += 1;
          order.push(`send:${c.functionName}`);
          if (c.functionName === 'rebalanceLeague' && sends === 1) {
            throw new Error('execution reverted: receipt status 0');
          }
          return '0xabc';
        },
      },
      { poolId: `0x${'11'.repeat(32)}`, sleep: async () => {} },
    );
    expect(report).toEqual({ sent: 2, skipped: 0, failed: 0 });
    expect(order).toEqual([
      'sim:rebalanceLeague',
      'send:rebalanceLeague',
      'sim:rebalanceLeague',
      'send:rebalanceLeague',
      'sim:poke',
      'send:poke',
    ]);
  });

  it('skips a separate bounty claim because this hook pays inside settle and roll', async () => {
    const msgs: string[] = [];
    const report = await executePlan(
      [{ kind: 'claimBounty' }],
      {
        simulate: async () => {
          throw new Error('should not be called');
        },
        send: async () => '0x0',
      },
      {
        poolId: `0x${'ab'.repeat(32)}`,
        supportsBounty: false,
        log: (_fields, msg) => msgs.push(msg),
      },
    );
    expect(report.skipped).toBe(1);
    expect(msgs[0]).toMatch(/no separate claim/);
    expect(actionToCall({ kind: 'roll' }, `0x${'ab'.repeat(32)}`).functionName).toBe('roll');
  });
});
