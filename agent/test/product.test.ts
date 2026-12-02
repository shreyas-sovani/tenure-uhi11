import { describe, expect, it } from 'vitest';
import { humanPriceToTick, pythIsStale } from '../src/brains/pyth';
import {
  decideChainSwitch,
  directionalFeeNote,
  shadowFeeNote,
  decideDeposit,
  decideLeagueDeposit,
  decideLeagueWithdraw,
  decideSwitch,
  decideUnbond,
  decideWithdraw,
  depositShortfall,
  slashOnKill,
  divergence,
  liveBacktest,
} from '../src/ux/reasons';
import { createPoolErrors, DEMO_CREATE } from '../src/ux/bounds';
import { reduceControl, initialControl } from '../src/control/state';
import { registerPlan } from '../src/erc8004';
import { lineChartPng, replayCharts } from '../src/charts/png';
import { refreshAfterSend } from '../src/ux/refresh';

describe('pyth price to tick', () => {
  it('maps $2500 ETH to a tick near −198k for 18/6 decimals', () => {
    const tick = humanPriceToTick({
      price: 250_000n,
      priceDecimals: 2,
      decimals0: 18,
      decimals1: 6,
    });
    expect(tick).toBeGreaterThan(-210_000);
    expect(tick).toBeLessThan(-190_000);
  });

  it('treats a publish time older than 60s as stale', () => {
    expect(pythIsStale(1_000, 1_061)).toBe(true);
    expect(pythIsStale(1_000, 1_060)).toBe(false);
  });
});

describe('deposit balance', () => {
  it('names a missing token and allows a one-sided deposit', () => {
    expect(
      depositShortfall({
        amount0: 1_000_000n,
        amount1: 10n ** 18n,
        balance0: 1_000_000_000n,
        balance1: 0n,
        symbol0: 'USDC',
        symbol1: 'WETH',
      }),
    ).toMatch(/Not enough WETH/);
    expect(
      depositShortfall({
        amount0: 1_000_000n,
        amount1: 0n,
        balance0: 1_000_000_000n,
        balance1: 0n,
        symbol0: 'USDC',
        symbol1: 'WETH',
      }),
    ).toBe('');
  });
});

describe('slash warning', () => {
  it('burns the bond only when a Funded strategy is past the slash line', () => {
    expect(slashOnKill('Funded', 1000, 1000)).toBe(true);
    expect(slashOnKill('Funded', 999, 1000)).toBe(false);
    expect(slashOnKill('Shadow', 9999, 1000)).toBe(false);
    expect(slashOnKill('Seeded', 9999, 1000)).toBe(false);
  });
});

describe('depositor button reasons', () => {
  it('blocks deposits that are not Funded and asks for approvals first', () => {
    expect(
      decideDeposit({
        connected: true,
        mock: false,
        stage: 'Shadow',
        depositsPaused: false,
        gateDenied: false,
        amount0: 1n,
        amount1: 1n,
        allowance0: 0n,
        allowance1: 0n,
      }).reason,
    ).toMatch(/Funded/);
    expect(
      decideDeposit({
        connected: true,
        mock: false,
        stage: 'Frozen',
        depositsPaused: false,
        gateDenied: false,
        amount0: 1n,
        amount1: 0n,
        allowance0: 0n,
        allowance1: 0n,
      }).reason,
    ).toMatch(/Frozen/);
    const step = decideDeposit({
      connected: true,
      mock: false,
      stage: 'Funded',
      depositsPaused: false,
      gateDenied: false,
      amount0: 5n,
      amount1: 5n,
      allowance0: 1n,
      allowance1: 9n,
    });
    expect(step.action).toBe('approve0');
    expect(step.disabled).toBe(false);
  });

  it('allows withdraw while frozen and blocks a switch into a gated strategy', () => {
    expect(
      decideWithdraw({ connected: true, mock: false, shares: 10n, balance: 10n }).disabled,
    ).toBe(false);
    expect(
      decideSwitch({
        connected: true,
        mock: false,
        fromId: '1',
        toId: '2',
        shares: 1n,
        balance: 5n,
        destStage: 'Funded',
        destGateDenied: true,
        destPaused: false,
      }).reason,
    ).toMatch(/gate/i);
  });

  it('describes the directional fee for the deployed Sepolia hook and for later hooks', () => {
    expect(directionalFeeNote(11155111)).toMatch(/still charges that stored fee/);
    expect(directionalFeeNote(31337)).toMatch(/applies the directional override/);
    expect(shadowFeeNote(11155111)).toMatch(/reverts/);
    expect(shadowFeeNote(31337)).toMatch(/capacity-adjusted/);
  });

  it('asks a connected wallet on another chain to switch', () => {
    expect(decideChainSwitch(false, 1, 11155111).show).toBe(false);
    expect(decideChainSwitch(true, 11155111, 11155111).show).toBe(false);
    expect(decideChainSwitch(true, 84532, 11155111)).toEqual({
      show: true,
      label: 'Switch to Ethereum Sepolia',
    });
  });

  it('opens unbond for a frozen manager after the cooldown', () => {
    expect(
      decideUnbond({
        connected: true,
        mock: false,
        isManager: true,
        stage: 'Frozen',
        now: 1_700,
        unbondAt: 1_700,
        bondedShares: 4n,
      }).disabled,
    ).toBe(false);
    expect(
      decideUnbond({
        connected: true,
        mock: false,
        isManager: true,
        stage: 'Funded',
        now: 1_700,
        unbondAt: 1_700,
        bondedShares: 4n,
      }).reason,
    ).toMatch(/Frozen or Retired/);
    expect(
      decideUnbond({
        connected: true,
        mock: false,
        isManager: true,
        stage: 'Frozen',
        now: 1_699,
        unbondAt: 1_700,
        bondedShares: 4n,
      }).reason,
    ).toMatch(/Cooldown/);
  });

  it('locks a manager withdraw under the bond and still lets other holders out', () => {
    const locked = decideWithdraw({
      connected: true,
      mock: false,
      shares: 6n,
      balance: 10n,
      bondedShares: 5n,
      isManager: true,
    });
    expect(locked.disabled).toBe(true);
    expect(locked.reason).toMatch(/locked/i);
    expect(
      decideWithdraw({
        connected: true,
        mock: false,
        shares: 10n,
        balance: 10n,
        bondedShares: 5n,
        isManager: false,
      }).disabled,
    ).toBe(false);
  });

  it('keeps league deposit closed until the module is linked, then asks for approval', () => {
    expect(
      decideLeagueDeposit({
        connected: true,
        mock: false,
        linked: false,
        depositsPaused: false,
        amount0: 1n,
        amount1: 1n,
        allowance0: 1n,
        allowance1: 1n,
      }).reason,
    ).toMatch(/linked/);
    const step = decideLeagueDeposit({
      connected: true,
      mock: false,
      linked: true,
      depositsPaused: false,
      amount0: 5n,
      amount1: 1n,
      allowance0: 1n,
      allowance1: 1n,
    });
    expect(step.action).toBe('approve0');
    expect(step.disabled).toBe(false);
    expect(
      decideLeagueWithdraw({
        connected: true,
        mock: false,
        linked: true,
        shares: 2n,
        balance: 1n,
      }).reason,
    ).toMatch(/League shares/);
  });

  it('flags a live track record that misses the declared backtest', () => {
    expect(divergence({ alphaBps: 100, ddBps: 500 }, { alphaBps: 200, ddBps: 300 }).worse).toBe(
      true,
    );
    expect(divergence({ alphaBps: 300, ddBps: 100 }, { alphaBps: 200, ddBps: 300 }).worse).toBe(
      false,
    );
    expect(
      liveBacktest({
        claimedAlphaBps: 200,
        claimedDdBps: 300,
        latestAlphaBps: null,
        maxDdBps: 100,
      }),
    ).toBeNull();
    expect(
      liveBacktest({
        claimedAlphaBps: 200,
        claimedDdBps: 300,
        latestAlphaBps: 100,
        maxDdBps: 100,
      })?.worse,
    ).toBe(true);
  });
});

describe('create-pool bounds', () => {
  it('accepts the demo draft and rejects an epoch that is too short', () => {
    expect(createPoolErrors(DEMO_CREATE)).toEqual([]);
    expect(createPoolErrors({ ...DEMO_CREATE, epochLength: 10 }).join(' ')).toMatch(/Epoch/);
  });
});

describe('flow control', () => {
  it('starts a preset and stops', () => {
    const started = reduceControl(initialControl(), { op: 'start', preset: 'fast' });
    expect(started.running).toBe(true);
    expect(started.speed).toBe(200);
    expect(reduceControl(started, { op: 'stop' }).running).toBe(false);
  });
});

describe('erc-8004 register helper', () => {
  it('accepts an https uri and rejects a bare path', () => {
    expect(registerPlan('https://tenure.example/agent.json').uri).toMatch(/^https:/);
    expect(() => registerPlan('agent.json')).toThrow(/https/);
  });
});

describe('replay charts', () => {
  it('writes a PNG signature', () => {
    const png = lineChartPng([
      {
        name: 'nav',
        points: [
          { x: 0, y: 1 },
          { x: 1, y: 3 },
          { x: 2, y: 2 },
        ],
        rgb: [245, 185, 74],
      },
    ]);
    expect(png.subarray(0, 8)).toEqual(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]));
    const files = replayCharts({
      strategies: [
        {
          name: 'VolBand',
          history: [{ epoch: 1, nav: '10', benchmark: '9', hodl: '8' }],
          promotions: [4],
        },
      ],
      sybil: { withDeflation: 1, withoutDeflation: 3 },
    });
    expect(Object.keys(files)).toContain('volband-nav.png');
    expect(Object.keys(files)).toContain('sybil.png');
  });
});

describe('refresh after a send', () => {
  it('rereads views after a successful receipt and not after a revert', async () => {
    const reads: string[] = [];
    await refreshAfterSend('0xabc', async () => 'success', [async () => reads.push('allowance')]);
    expect(reads).toEqual(['allowance']);
    await expect(
      refreshAfterSend('0xdef', async () => 'reverted', [async () => reads.push('again')]),
    ).rejects.toThrow(/reverted/);
    expect(reads).toEqual(['allowance']);
  });
});
