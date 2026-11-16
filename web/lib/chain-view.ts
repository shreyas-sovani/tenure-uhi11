import type { Address, Hex } from 'viem';
import {
  asBig,
  benchmarkLabel,
  consistencyBps,
  evidenceNumber,
  nextStageTargets,
  num,
  stageFromIndex,
  unitsToNumber,
  wadToNumber,
} from '@agent/chain/view';
import type { LadderView, ObsView, PoolView, StrategyView } from '@/lib/world';

const ZERO = '0x0000000000000000000000000000000000000000';

export interface ChainToken {
  symbol: string;
  decimals: number;
  address: Address;
}

export interface ChainLadder {
  n1: bigint | number;
  n2: bigint | number;
  t1: bigint | number;
  t2: bigint | number;
  d1: bigint | number;
  d2: bigint | number;
  c1: bigint | number;
  dKill: bigint | number;
  wKill: bigint | number;
  tKill: bigint | number;
  dSlash: bigint | number;
  slashBps: bigint | number;
  mEarly: bigint | number;
  bMin: bigint | number;
  bondReg: bigint | number;
  maxShadows: bigint | number;
  kDeflate: bigint | number;
  nMax: bigint | number;
  bondCooldown: bigint | number;
}

export interface ChainPolicy {
  minWidth: bigint | number;
  maxWidth: bigint | number;
  maxOffset: bigint | number;
  minTargetInterval: bigint | number;
}

/** Fields read off `getPool`. Extra ABI fields are ignored. */
export interface ChainPoolConfig {
  key: {
    currency0: Address;
    currency1: Address;
    tickSpacing: bigint | number;
  };
  curator: Address;
  exclusive: boolean;
  quoteIsCurrency0: boolean;
  depositsPaused: boolean;
  kTwap: bigint | number;
  dirFeeMaxBps: bigint | number;
  leagueCapBps: bigint | number;
  leagueTurnoverBps: bigint | number;
  perfFeeCapBps: bigint | number;
  curatorCutBps: bigint | number;
  baseFee: bigint | number;
  bandWidth: bigint | number;
  benchmark: bigint | number;
  epochLength: bigint | number;
  epoch: bigint | number;
  lastLeagueEpoch: bigint | number;
  ladder: ChainLadder;
  policy: ChainPolicy;
  defaultStrategyId: bigint | number;
}

export interface ChainStrategy {
  pool: Hex;
  manager: Address;
  operator: Address;
  program: Address;
  stage: bigint | number;
  lastTargetAt: bigint | number;
  nonce: bigint | number;
  gate: Address;
  target: { lower: bigint | number; upper: bigint | number; coreWeightBps: bigint | number };
  totalShares: bigint | number;
  unbondAt: bigint | number;
  cp: { epoch: bigint | number };
  stats: {
    n: bigint | number;
    nPos: bigint | number;
    sumA: bigint | number;
    sumA2: bigint | number;
    R: bigint | number;
    maxDDBps: bigint | number;
  };
  fee: { perfFeeBps: bigint | number; hwmR: bigint | number };
  backtestHash: Hex;
  claimedAlphaBps: bigint | number;
  claimedDDBps: bigint | number;
}

function ladderView(l: ChainLadder, quoteDecimals: number): LadderView {
  return {
    n1: num(l.n1),
    n2: num(l.n2),
    t1: wadToNumber(asBig(l.t1)),
    t2: wadToNumber(asBig(l.t2)),
    d1: num(l.d1),
    d2: num(l.d2),
    c1: num(l.c1),
    dKill: num(l.dKill),
    wKill: num(l.wKill),
    tKill: wadToNumber(asBig(l.tKill)),
    dSlash: num(l.dSlash),
    slashBps: num(l.slashBps),
    mEarly: num(l.mEarly),
    bMin: unitsToNumber(asBig(l.bMin), quoteDecimals),
    bondReg: unitsToNumber(asBig(l.bondReg), quoteDecimals),
    maxShadows: num(l.maxShadows),
    kDeflateBps: num(l.kDeflate),
    nMax: num(l.nMax),
    bondCooldown: num(l.bondCooldown),
  };
}

export function poolFromChain(
  id: Hex,
  config: ChainPoolConfig,
  valuationTick: number,
  sigmaTicks: number,
  token0: ChainToken,
  token1: ChainToken,
): PoolView {
  const quoteDecimals = config.quoteIsCurrency0 ? token0.decimals : token1.decimals;
  return {
    id,
    label: `${token0.symbol} / ${token1.symbol}`,
    curator: config.curator,
    baseFee: num(config.baseFee),
    epoch: num(config.epoch),
    epochLength: num(config.epochLength),
    tickSpacing: num(config.key.tickSpacing),
    exclusive: config.exclusive,
    depositsPaused: config.depositsPaused,
    quoteIsToken0: config.quoteIsCurrency0,
    dirFeeMaxBps: num(config.dirFeeMaxBps),
    leagueCapBps: num(config.leagueCapBps),
    leagueTurnoverBps: num(config.leagueTurnoverBps),
    perfFeeCapBps: num(config.perfFeeCapBps),
    curatorCutBps: num(config.curatorCutBps),
    benchmark: benchmarkLabel(num(config.benchmark)),
    bandWidth: num(config.bandWidth),
    kTwap: num(config.kTwap),
    valuationTick,
    sigmaTicks,
    ladder: ladderView(config.ladder, quoteDecimals),
    policy: {
      minWidth: num(config.policy.minWidth),
      maxWidth: num(config.policy.maxWidth),
      maxOffset: num(config.policy.maxOffset),
      minTargetInterval: num(config.policy.minTargetInterval),
    },
    token0,
    token1,
  };
}

export function strategyFromChain(
  id: bigint,
  raw: ChainStrategy,
  navQuote: bigint,
  quoteDecimals: number,
  ladder: LadderView,
  defaultStrategyId: bigint,
): StrategyView {
  const stage = stageFromIndex(num(raw.stage));
  const n = num(raw.stats.n);
  const targets = nextStageTargets(stage, ladder);
  const declared = raw.backtestHash !== `0x${'00'.repeat(32)}`;
  const r = wadToNumber(asBig(raw.stats.R));
  const hwm = wadToNumber(asBig(raw.fee.hwmR));
  return {
    id: id.toString(),
    poolId: raw.pool,
    name: id === defaultStrategyId ? 'DEFAULT' : `Strategy ${id.toString()}`,
    stage,
    manager: raw.manager,
    operator: raw.operator,
    program: raw.program.toLowerCase() === ZERO ? null : raw.program,
    n,
    nRequired: targets.nRequired,
    evidence: evidenceNumber(n, asBig(raw.stats.sumA), asBig(raw.stats.sumA2)),
    evidenceRequired: targets.evidenceRequired,
    maxDdBps: num(raw.stats.maxDDBps),
    ddLimitBps: targets.ddLimitBps,
    killDdBps: ladder.dKill,
    consBps: consistencyBps(n, num(raw.stats.nPos)),
    consRequiredBps: ladder.c1,
    aum: unitsToNumber(navQuote, quoteDecimals),
    feeBps: num(raw.fee.perfFeeBps),
    hwm: hwm === 0 ? 1 : hwm,
    r: r === 0 ? 1 : r,
    gate: raw.gate.toLowerCase() === ZERO ? null : raw.gate,
    lower: num(raw.target.lower),
    upper: num(raw.target.upper),
    coreWeightBps: num(raw.target.coreWeightBps),
    claimedAlphaBps: declared ? num(raw.claimedAlphaBps) : null,
    claimedDdBps: declared ? num(raw.claimedDDBps) : null,
    leagueWeightBps: 0,
    unbondAt: num(raw.unbondAt),
    nonce: asBig(raw.nonce),
    lastTargetAt: num(raw.lastTargetAt),
    bondRequired: ladder.bMin,
    eligible: stage === 'Funded' || stage === 'Seeded',
    history: [],
  };
}

export interface ChainObservation {
  epoch: bigint | number;
  ts: bigint | number;
  valTick: bigint | number;
  lower: bigint | number;
  upper: bigint | number;
  ddBps: bigint | number;
  B: bigint | number;
  H: bigint | number;
  R: bigint | number;
  alpha: bigint | number;
  t: bigint | number;
  nav: bigint | number;
}

/** One `settle` row. Fee shares are the `FeeCrystallized` event, not a field on the observation. */
export function observationFromChain(o: ChainObservation, quoteDecimals: number): ObsView {
  const r = wadToNumber(asBig(o.R));
  const shown = r === 0 ? 1 : r;
  return {
    epoch: num(o.epoch),
    ts: num(o.ts),
    valTick: num(o.valTick),
    lower: num(o.lower),
    upper: num(o.upper),
    nav: unitsToNumber(asBig(o.nav), quoteDecimals),
    benchmark: unitsToNumber(asBig(o.B), quoteDecimals),
    hodl: unitsToNumber(asBig(o.H), quoteDecimals),
    alphaBps: wadToNumber(asBig(o.alpha)) * 10_000,
    t: wadToNumber(asBig(o.t)),
    ddBps: num(o.ddBps),
    r: shown,
    hwm: shown,
    feeShares: 0,
  };
}

export function quoteDecimalsOf(pool: PoolView): number {
  return pool.quoteIsToken0 ? pool.token0.decimals : pool.token1.decimals;
}
