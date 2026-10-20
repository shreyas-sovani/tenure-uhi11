import type { Address, Hex } from 'viem';
import type { StageName } from '@agent/ux/reasons';

export interface LadderView {
  n1: number;
  n2: number;
  t1: number;
  t2: number;
  d1: number;
  d2: number;
  c1: number;
  dKill: number;
  wKill: number;
  tKill: number;
  dSlash: number;
  slashBps: number;
  mEarly: number;
  bMin: number;
  bondReg: number;
  maxShadows: number;
  kDeflateBps: number;
  nMax: number;
  bondCooldown: number;
}

export interface PolicyView {
  minWidth: number;
  maxWidth: number;
  maxOffset: number;
  minTargetInterval: number;
}

export interface ObsView {
  epoch: number;
  ts: number;
  valTick: number;
  lower: number;
  upper: number;
  nav: number;
  benchmark: number;
  hodl: number;
  alphaBps: number;
  t: number;
  ddBps: number;
  r: number;
  hwm: number;
  feeShares: number;
}

export interface StrategyView {
  id: string;
  poolId: Hex;
  name: string;
  stage: StageName;
  manager: Address;
  operator: Address;
  program: Address | null;
  n: number;
  nRequired: number;
  evidence: number;
  evidenceRequired: number;
  maxDdBps: number;
  ddLimitBps: number;
  killDdBps: number;
  consBps: number;
  consRequiredBps: number;
  aum: number;
  feeBps: number;
  hwm: number;
  r: number;
  gate: Address | null;
  lower: number;
  upper: number;
  coreWeightBps: number;
  claimedAlphaBps: number | null;
  claimedDdBps: number | null;
  leagueWeightBps: number;
  unbondAt: number;
  nonce: bigint;
  lastTargetAt: number;
  bondRequired: number;
  eligible: boolean;
  history: ObsView[];
}

export interface PoolView {
  id: Hex;
  label: string;
  curator: Address;
  baseFee: number;
  epoch: number;
  epochLength: number;
  tickSpacing: number;
  exclusive: boolean;
  depositsPaused: boolean;
  quoteIsToken0: boolean;
  dirFeeMaxBps: number;
  leagueCapBps: number;
  leagueTurnoverBps: number;
  perfFeeCapBps: number;
  curatorCutBps: number;
  benchmark: string;
  bandWidth: number;
  kTwap: number;
  valuationTick: number;
  /** Realized volatility, ticks (WAD σ from `getVolatility`, already scaled). */
  sigmaTicks: number;
  ladder: LadderView;
  policy: PolicyView;
  token0: { symbol: string; decimals: number; address: Address };
  token1: { symbol: string; decimals: number; address: Address };
}

export interface LeagueView {
  nav: number;
  totalShares: number;
  lastRebalanceEpoch: number;
  weights: Array<{ id: string; name: string; bps: number }>;
}

export const ZERO = '0x0000000000000000000000000000000000000000' as Address;
const A = (n: string) => `0x${n.padStart(40, n[0] ?? '1')}` as Address;

export const DEMO_POOL = `0x${'11'.repeat(32)}` as Hex;
export const ALT_POOL = `0x${'22'.repeat(32)}` as Hex;

const demoLadder: LadderView = {
  n1: 24,
  n2: 12,
  t1: 2,
  t2: 1.5,
  d1: 300,
  d2: 400,
  c1: 5500,
  dKill: 600,
  wKill: 24,
  tKill: 0,
  dSlash: 1000,
  slashBps: 5000,
  mEarly: 12,
  bMin: 1000,
  bondReg: 25,
  maxShadows: 8,
  kDeflateBps: 5000,
  nMax: 96,
  bondCooldown: 3600,
};

const altLadder: LadderView = { ...demoLadder, n1: 12, t1: 1.2, d1: 500, bondReg: 10 };

const demoPolicy: PolicyView = {
  minWidth: 20,
  maxWidth: 4000,
  maxOffset: 2000,
  minTargetInterval: 60,
};

export function buildHistory(n: number, driftBps: number, tick: number): ObsView[] {
  const out: ObsView[] = [];
  let nav = 10_000;
  let bench = 10_000;
  let hodl = 10_000;
  let hwm = 1;
  for (let i = 0; i < n; i++) {
    const shock = i % 23 === 0 ? -40 : driftBps;
    nav *= 1 + shock / 10_000;
    bench *= 1 + 2 / 10_000;
    hodl *= 1 + (i % 6 === 0 ? -1 : 1) / 10_000;
    const r = nav / bench;
    if (r > hwm) hwm = r;
    const ddBps = Math.max(0, Math.round(((hwm - r) / hwm) * 10_000));
    const fee = i === 90 && r > hwm * 0.99 ? 18.4 : 0;
    out.push({
      epoch: i + 1,
      ts: 1_700_000_000 + i * 600,
      valTick: tick + ((i % 9) - 4) * 10,
      lower: tick - 600,
      upper: tick + 400,
      nav,
      benchmark: bench,
      hodl,
      alphaBps: shock - 2,
      t: Math.min(2.4, i / 30),
      ddBps,
      r,
      hwm,
      feeShares: fee,
    });
  }
  return out;
}

function strategy(
  partial: Omit<StrategyView, 'history' | 'r' | 'hwm'> & { history?: ObsView[] },
): StrategyView {
  const history =
    partial.history ?? buildHistory(120, partial.stage === 'Frozen' ? -15 : 8, -200_000);
  const last = history[history.length - 1]!;
  return { ...partial, history, r: last.r, hwm: last.hwm };
}

export function mockPools(): PoolView[] {
  return [
    {
      id: DEMO_POOL,
      label: 'WETH / USDC',
      curator: A('a11ce'),
      baseFee: 3000,
      epoch: 48,
      epochLength: 600,
      tickSpacing: 10,
      exclusive: true,
      depositsPaused: false,
      quoteIsToken0: false,
      dirFeeMaxBps: 900,
      leagueCapBps: 4000,
      leagueTurnoverBps: 2500,
      perfFeeCapBps: 3000,
      curatorCutBps: 1000,
      benchmark: 'Full range',
      bandWidth: 0,
      kTwap: 16,
      valuationTick: -200_450,
      sigmaTicks: 18.4,
      ladder: demoLadder,
      policy: demoPolicy,
      token0: { symbol: 'WETH', decimals: 18, address: `0x${'e'.repeat(40)}` as Address },
      token1: { symbol: 'USDC', decimals: 6, address: `0x${'a'.repeat(39)}1` as Address },
    },
    {
      id: ALT_POOL,
      label: 'WETH / USDC · tight',
      curator: A('b0b'),
      baseFee: 500,
      epoch: 12,
      epochLength: 3600,
      tickSpacing: 10,
      exclusive: true,
      depositsPaused: false,
      quoteIsToken0: false,
      dirFeeMaxBps: 100,
      leagueCapBps: 4000,
      leagueTurnoverBps: 2500,
      perfFeeCapBps: 2000,
      curatorCutBps: 500,
      benchmark: 'Full range',
      bandWidth: 0,
      kTwap: 8,
      valuationTick: -199_800,
      sigmaTicks: 9.1,
      ladder: altLadder,
      policy: { ...demoPolicy, maxWidth: 2000, minTargetInterval: 120 },
      token0: { symbol: 'WETH', decimals: 18, address: `0x${'e'.repeat(40)}` as Address },
      token1: { symbol: 'USDC', decimals: 6, address: `0x${'a'.repeat(39)}1` as Address },
    },
  ];
}

export function mockStrategies(poolId: Hex = DEMO_POOL): StrategyView[] {
  if (poolId === ALT_POOL) {
    return [
      strategy({
        id: '11',
        poolId,
        name: 'DEFAULT',
        stage: 'Funded',
        manager: ZERO,
        operator: ZERO,
        program: A('aaa'),
        n: 12,
        nRequired: 12,
        evidence: 1.4,
        evidenceRequired: 1.2,
        maxDdBps: 80,
        ddLimitBps: 500,
        killDdBps: 600,
        consBps: 6000,
        consRequiredBps: 5500,
        aum: 25_000,
        feeBps: 0,
        gate: null,
        lower: -202_000,
        upper: -197_000,
        coreWeightBps: 10_000,
        claimedAlphaBps: null,
        claimedDdBps: null,
        leagueWeightBps: 10_000,
        unbondAt: 0,
        nonce: 3n,
        lastTargetAt: 1_700_000_000,
        bondRequired: 1000,
        eligible: true,
      }),
    ];
  }
  const common = { poolId: DEMO_POOL, killDdBps: 600, consRequiredBps: 5500, bondRequired: 1000 };
  return [
    strategy({
      ...common,
      id: '1',
      name: 'DEFAULT',
      stage: 'Funded',
      manager: ZERO,
      operator: ZERO,
      program: A('aaa'),
      n: 48,
      nRequired: 12,
      evidence: 1.8,
      evidenceRequired: 1.5,
      maxDdBps: 120,
      ddLimitBps: 400,
      consBps: 6100,
      aum: 80_000,
      feeBps: 0,
      gate: null,
      lower: -206_000,
      upper: -194_000,
      coreWeightBps: 10_000,
      claimedAlphaBps: null,
      claimedDdBps: null,
      leagueWeightBps: 4000,
      unbondAt: 0,
      nonce: 12n,
      lastTargetAt: 1_700_028_000,
      eligible: true,
    }),
    strategy({
      ...common,
      id: '2',
      name: 'VolBand · k=3',
      stage: 'Funded',
      manager: A('2222'),
      operator: A('3333'),
      program: null,
      n: 30,
      nRequired: 12,
      evidence: 2.1,
      evidenceRequired: 1.5,
      maxDdBps: 180,
      ddLimitBps: 400,
      consBps: 6400,
      aum: 42_000,
      feeBps: 2000,
      gate: null,
      lower: -201_000,
      upper: -199_800,
      coreWeightBps: 10_000,
      claimedAlphaBps: 150,
      claimedDdBps: 250,
      leagueWeightBps: 3500,
      unbondAt: 0,
      nonce: 20n,
      lastTargetAt: 1_700_028_400,
      eligible: true,
    }),
    strategy({
      ...common,
      id: '3',
      name: 'VolBand · wide',
      stage: 'Funded',
      manager: A('4444'),
      operator: A('5555'),
      program: null,
      n: 20,
      nRequired: 12,
      evidence: 1.6,
      evidenceRequired: 1.5,
      maxDdBps: 90,
      ddLimitBps: 400,
      consBps: 5800,
      aum: 21_000,
      feeBps: 1500,
      gate: null,
      lower: -203_000,
      upper: -198_000,
      coreWeightBps: 8000,
      claimedAlphaBps: 40,
      claimedDdBps: 400,
      leagueWeightBps: 2500,
      unbondAt: 0,
      nonce: 8n,
      lastTargetAt: 1_700_027_000,
      eligible: true,
    }),
    strategy({
      ...common,
      id: '4',
      name: 'Shadow · tight',
      stage: 'Shadow',
      manager: A('6666'),
      operator: A('6666'),
      program: null,
      n: 16,
      nRequired: 24,
      evidence: 1.1,
      evidenceRequired: 2,
      maxDdBps: 200,
      ddLimitBps: 300,
      consBps: 5200,
      aum: 10_000,
      feeBps: 2000,
      gate: null,
      lower: -200_800,
      upper: -200_200,
      coreWeightBps: 10_000,
      claimedAlphaBps: 400,
      claimedDdBps: 100,
      leagueWeightBps: 0,
      unbondAt: 0,
      nonce: 4n,
      lastTargetAt: 1_700_020_000,
      eligible: false,
    }),
    strategy({
      ...common,
      id: '5',
      name: 'Seeded · patient',
      stage: 'Seeded',
      manager: A('7777'),
      operator: A('7777'),
      program: null,
      n: 8,
      nRequired: 12,
      evidence: 1.7,
      evidenceRequired: 1.5,
      maxDdBps: 140,
      ddLimitBps: 400,
      consBps: 7000,
      aum: 4_200,
      feeBps: 2500,
      gate: null,
      lower: -201_200,
      upper: -199_600,
      coreWeightBps: 10_000,
      claimedAlphaBps: null,
      claimedDdBps: null,
      leagueWeightBps: 0,
      unbondAt: 0,
      nonce: 2n,
      lastTargetAt: 1_700_010_000,
      eligible: false,
    }),
    strategy({
      ...common,
      id: '6',
      name: 'Far range',
      stage: 'Frozen',
      manager: A('8888'),
      operator: ZERO,
      program: null,
      n: 14,
      nRequired: 12,
      evidence: -0.4,
      evidenceRequired: 0,
      maxDdBps: 720,
      ddLimitBps: 600,
      consBps: 3000,
      aum: 1_100,
      feeBps: 3000,
      gate: null,
      lower: -206_000,
      upper: -194_000,
      coreWeightBps: 10_000,
      claimedAlphaBps: 800,
      claimedDdBps: 50,
      leagueWeightBps: 0,
      unbondAt: 1_700_040_000,
      nonce: 6n,
      lastTargetAt: 1_699_000_000,
      eligible: false,
      history: buildHistory(40, -30, -200_000),
    }),
  ];
}

export function mockLeague(poolId: Hex): LeagueView {
  const rows = mockStrategies(poolId).filter((s) => s.leagueWeightBps > 0);
  const nav = rows.reduce((sum, s) => sum + (s.aum * s.leagueWeightBps) / 10_000, 0);
  return {
    nav,
    totalShares: nav,
    lastRebalanceEpoch: 48,
    weights: rows.map((s) => ({ id: s.id, name: s.name, bps: s.leagueWeightBps })),
  };
}

export function weightSum(league: LeagueView): number {
  return league.weights.reduce((s, w) => s + w.bps, 0);
}

export function stageCounts(strategies: StrategyView[]): Record<string, number> {
  const counts: Record<string, number> = { Shadow: 0, Seeded: 0, Funded: 0, Frozen: 0, Retired: 0 };
  for (const s of strategies) counts[s.stage] = (counts[s.stage] ?? 0) + 1;
  return counts;
}

export function findPool(id: string): PoolView | undefined {
  return mockPools().find((p) => p.id.toLowerCase() === id.toLowerCase());
}

export function findStrategy(id: string): StrategyView | undefined {
  return [...mockStrategies(DEMO_POOL), ...mockStrategies(ALT_POOL)].find((s) => s.id === id);
}
