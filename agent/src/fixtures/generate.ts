/**
 * Deterministic math fixtures (S2). Every integer is written as a decimal string.
 * Regenerate with `pnpm --filter @tenure/agent fixtures`; schema in docs/fixtures.md.
 */
import {
  benchmarkFeeDelta,
  benchmarkNav,
  crystallize,
  deflatedT1,
  evaluateLadder,
  evidenceScore,
  getSqrtPriceAtTick,
  getTickAtSqrtPrice,
  hodlNav,
  initBenchmark,
  initStats,
  maxUsableTick,
  minUsableTick,
  observe,
  Q128,
  reshape,
  valuation,
  volSeries,
  WAD,
  type BenchmarkType,
  type LadderParams,
  type LadderStats,
  type Stage,
  type Stats,
} from '../math';
import { privateKeyToAccount } from 'viem/accounts';
import { intentDigest, intentDomain, signIntent, targetTypes, ANVIL_TEST_KEY_1, type TargetIntent } from '../eip712';
import { Rng } from './rng';

export interface FixtureFile {
  schema: string;
  description: string;
  generatedBy: string;
  cases: unknown[];
}

const GEN = 'pnpm --filter @tenure/agent fixtures';
const E18 = WAD;

/** bigint AND integer-number → decimal string (booleans and text stay as they are). */
function allIntsToStrings(v: unknown): unknown {
  if (typeof v === 'bigint') return v.toString();
  if (typeof v === 'number') {
    if (!Number.isInteger(v)) throw new Error(`non-integer in fixture: ${v}`);
    return String(v);
  }
  if (Array.isArray(v)) return v.map(allIntsToStrings);
  if (v !== null && typeof v === 'object') {
    return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, allIntsToStrings(x)]));
  }
  return v;
}

function file(schema: string, description: string, cases: unknown[]): FixtureFile {
  return { schema, description, generatedBy: GEN, cases: cases.map((c) => allIntsToStrings(c)) };
}

/** sqrt price strictly inside tick `t` (not exactly on the boundary) for variety. */
function sqrtInside(rng: Rng, t: number): bigint {
  const lo = getSqrtPriceAtTick(t);
  const hi = getSqrtPriceAtTick(t + 1);
  return lo + rng.big(0n, hi - lo - 1n);
}

// ───────────────────────────── reshape ─────────────────────────────
export function reshapeFixture(): FixtureFile {
  const rng = new Rng(1001);
  const cases: unknown[] = [];
  let id = 0;
  const add = (
    name: string,
    spacing: number,
    sqrtPriceX96: bigint,
    b0: bigint,
    b1: bigint,
    lower: number,
    upper: number,
    coreWeightBps: number,
  ) => {
    const tick = getTickAtSqrtPrice(sqrtPriceX96);
    const target = { lower, upper, coreWeightBps };
    const r = reshape({ b0, b1, target, sqrtPriceX96, tick, spacing });
    cases.push({
      name: `${String(++id).padStart(3, '0')}-${name}`,
      input: { spacing, sqrtPriceX96, tick, b0, b1, target },
      output: { legCount: r.legs.length, legs: r.legs, idle0: r.idle0, idle1: r.idle1 },
    });
  };

  // Hand-written edge cases.
  for (const spacing of [1, 10, 60]) {
    const mid = getSqrtPriceAtTick(0);
    const lo = minUsableTick(spacing);
    const hi = maxUsableTick(spacing);
    add(`full-range-s${spacing}`, spacing, mid, 10n * E18, 30_000n * E18, lo, hi, 10_000);
    add(`full-range-core50-s${spacing}`, spacing, mid, 10n * E18, 30_000n * E18, lo, hi, 5_000);
    add(
      `price-at-min-edge-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(lo),
      10n * E18,
      10n * E18,
      lo,
      hi,
      10_000,
    );
    add(
      `price-near-max-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(hi - 1),
      10n * E18,
      10n * E18,
      lo,
      hi,
      10_000,
    );
    add(
      `price-below-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(-5000),
      7n * E18,
      21_000n * E18,
      600 - (600 % spacing),
      2000 - (2000 % spacing),
      10_000,
    );
    add(
      `price-above-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(9000),
      7n * E18,
      21_000n * E18,
      600 - (600 % spacing),
      2000 - (2000 % spacing),
      10_000,
    );
    add(
      `min-width-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(spacing * 100 + 1),
      E18,
      3_000n * E18,
      spacing * 100,
      spacing * 101,
      10_000,
    );
    add(
      `price-on-lower-edge-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(spacing * 100),
      E18,
      3_000n * E18,
      spacing * 50,
      spacing * 150,
      10_000,
    );
    add(
      `a-equals-tf-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(spacing * 100 + 1),
      E18,
      3_000n * E18,
      spacing * 100,
      spacing * 150,
      10_000,
    );
    add(
      `tcu-equals-b-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(spacing * 149 + 1),
      E18,
      3_000n * E18,
      spacing * 50,
      spacing * 150,
      10_000,
    );
    add(
      `core-zero-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(spacing * 100 + 1),
      E18,
      3_000n * E18,
      spacing * 50,
      spacing * 150,
      0,
    );
    add(
      `zero-inventory-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(spacing * 100 + 1),
      0n,
      0n,
      spacing * 50,
      spacing * 150,
      10_000,
    );
    add(
      `only-token0-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(spacing * 100 + 1),
      5n * E18,
      0n,
      spacing * 50,
      spacing * 150,
      10_000,
    );
    add(
      `only-token1-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(spacing * 100 + 1),
      0n,
      9_000n * E18,
      spacing * 50,
      spacing * 150,
      10_000,
    );
    add(
      `dust-s${spacing}`,
      spacing,
      getSqrtPriceAtTick(spacing * 100 + 1),
      3n,
      7n,
      spacing * 50,
      spacing * 150,
      10_000,
    );
  }
  // Random cases across magnitudes, spacings, positions relative to range, core weights.
  while (cases.length < 150) {
    const spacing = rng.pick([1, 10, 60]);
    const tick = rng.int(-250_000, 250_000);
    const sqrtP = sqrtInside(rng, tick);
    const a = Math.floor((tick + rng.int(-6000, 3000)) / spacing) * spacing;
    const b = a + spacing * rng.int(1, 800);
    if (a < minUsableTick(spacing) || b > maxUsableTick(spacing)) continue;
    add(
      'random',
      spacing,
      sqrtP,
      rng.logBig(1n, 10n ** 27n),
      rng.logBig(1n, 10n ** 30n),
      a,
      b,
      rng.pick([0, 1, 2500, 5000, 7500, 9999, 10_000]),
    );
  }
  return file(
    'reshape/v1',
    'PRD §7.10 ReshapeLib.compute. Liquidity rounds down; amounts consumed round up and clamp to inventory. kind: 0 core, 1 lowerWing, 2 upperWing. Zero-liquidity legs omitted; legs ordered core, upper wing, lower wing (as emitted by compute).',
    cases,
  );
}

// ───────────────────────────── benchmark ─────────────────────────────
export function benchmarkFixture(): FixtureFile {
  const rng = new Rng(1002);
  const cases: unknown[] = [];
  let id = 0;
  const name = (n: string) => `${String(++id).padStart(3, '0')}-${n}`;

  const initCase = (
    n: string,
    navB0: bigint,
    valTick: number,
    spacing: number,
    type: BenchmarkType,
    bandWidth: number,
    q: 0 | 1,
  ) => {
    const sqrtPriceVal = getSqrtPriceAtTick(valTick);
    const st = initBenchmark({ navB0, sqrtPriceVal, valTick, spacing, type, bandWidth, q });
    cases.push({
      name: name(n),
      fn: 'init',
      input: { navB0, valTick, sqrtPriceVal, spacing, type, bandWidth, q },
      output: { xB: st.xB, yB: st.yB, liquidity: st.liquidity, lower: st.lower, upper: st.upper },
    });
    return st;
  };

  const navCase = (
    n: string,
    st: { xB: bigint; yB: bigint; liquidity: bigint; lower: number; upper: number },
    valTickNow: number,
    fg: { f0: bigint; f1: bigint },
    q: 0 | 1,
  ) => {
    const sqrtPriceVal = getSqrtPriceAtTick(valTickNow);
    const input = {
      liquidity: st.liquidity,
      lower: st.lower,
      upper: st.upper,
      bFees0: fg.f0,
      bFees1: fg.f1,
      sqrtPriceVal,
      xB: st.xB,
      yB: st.yB,
      q,
    };
    cases.push({
      name: name(n),
      fn: 'nav',
      input,
      output: {
        navB: benchmarkNav({ ...input }),
        hodl: hodlNav(st.xB, st.yB, sqrtPriceVal, q),
      },
    });
  };

  // fee-delta cases (incl. uint256 wraparound)
  const mod = 1n << 256n;
  for (const [liq, now, cp] of [
    [0n, 5n, 1n],
    [10n ** 18n, 0n, 0n],
    [10n ** 18n, Q128, 0n],
    [10n ** 24n, Q128 / 3n, Q128 / 7n],
    [123456789012345678901234567890n, mod - 5n, mod - 100n],
    [10n ** 20n, 3n, mod - 2n],
  ] as const) {
    cases.push({
      name: name('fee-delta'),
      fn: 'feeDelta',
      input: { liquidity: liq, fgNow: now, fgCp: cp },
      output: { fees: benchmarkFeeDelta(liq, now, cp) },
    });
  }
  for (let i = 0; i < 12; i++) {
    const liq = rng.logBig(10n ** 6n, 10n ** 30n);
    const cp = rng.big(0n, 1n << 200n);
    const now = (cp + rng.big(0n, Q128 * 4n)) % mod;
    cases.push({
      name: name('fee-delta-random'),
      fn: 'feeDelta',
      input: { liquidity: liq, fgNow: now, fgCp: cp },
      output: { fees: benchmarkFeeDelta(liq, now, cp) },
    });
  }

  // init + nav pairs
  for (let i = 0; i < 24; i++) {
    const spacing = rng.pick([1, 10, 60]);
    const valTick = rng.int(-200_000, 200_000);
    const type: BenchmarkType = i % 3 === 0 ? 'Band' : 'FullRange';
    const q = (i % 4 === 3 ? 0 : 1) as 0 | 1;
    const navB0 = rng.logBig(10n ** 6n, 10n ** 27n);
    const bandWidth = rng.pick([20, 100, 600, 3000]);
    const st = initCase(
      `init-${type.toLowerCase()}-q${q}`,
      navB0,
      valTick,
      spacing,
      type,
      bandWidth,
      q,
    );
    for (let j = 0; j < 2; j++) {
      const move = rng.int(-4000, 4000);
      const nowTick = Math.max(-880_000, Math.min(880_000, valTick + move));
      navCase(
        `nav-after-move-${move}`,
        st,
        nowTick,
        { f0: rng.big(0n, st.liquidity / 1000n + 1n), f1: rng.big(0n, st.liquidity / 1000n + 1n) },
        q,
      );
    }
  }
  // edge: explicit zero fees at inception equals ~NAV
  initCase('init-edge-tiny', 1000n, 0, 60, 'FullRange', 0, 1);
  initCase('init-edge-extreme-low', 10n ** 24n, -887_000, 60, 'FullRange', 0, 1);
  initCase('init-edge-extreme-high', 10n ** 24n, 887_000, 60, 'FullRange', 0, 0);
  return file(
    'benchmark/v1',
    'PRD §7.5 passive benchmark. fn=init (split 50/50 by value → liquidity, range), fn=nav (NAV_b + HODL), fn=feeDelta (L·Δfg/2^128 with mod-2^256 wraparound). q is the quote currency (1 = token1).',
    cases,
  );
}

// ───────────────────────────── scoring ─────────────────────────────
export function scoringFixture(): FixtureFile {
  const rng = new Rng(1003);
  const cases: unknown[] = [];
  let id = 0;
  const name = (n: string) => `${String(++id).padStart(3, '0')}-${n}`;

  const series = (n: string, s0: bigint, b0: bigint, rSs: bigint[], rBs: bigint[]) => {
    const sSeries = [s0];
    const bSeries = [b0];
    for (let i = 0; i < rSs.length; i++) {
      sSeries.push((sSeries[i]! * (WAD + rSs[i]!)) / WAD);
      bSeries.push((bSeries[i]! * (WAD + rBs[i]!)) / WAD);
    }
    let stats: Stats = initStats();
    const steps: unknown[] = [];
    for (let i = 1; i < sSeries.length; i++) {
      const o = observe({
        stats,
        sPrev: sSeries[i - 1]!,
        sNow: sSeries[i]!,
        bPrev: bSeries[i - 1]!,
        bNow: bSeries[i]!,
      });
      stats = o.stats;
      steps.push({ ...o.obs, stats: o.stats });
    }
    cases.push({ name: name(n), fn: 'series', input: { sSeries, bSeries }, output: { steps } });
  };

  const bp = (x: number) => BigInt(Math.round(x * 1e14)) * 1n; // bps → WAD fraction (1 bp = 1e14)
  // Hand-written regimes.
  series('flat-equal', 10n ** 22n, 10n ** 22n, Array(8).fill(bp(10)), Array(8).fill(bp(10)));
  series('steady-alpha', 10n ** 22n, 10n ** 22n, Array(20).fill(bp(25)), Array(20).fill(bp(10)));
  series('steady-loss', 10n ** 22n, 10n ** 22n, Array(20).fill(bp(-5)), Array(20).fill(bp(10)));
  series(
    'crash-then-recover',
    10n ** 21n,
    10n ** 21n,
    [bp(50), bp(-800), bp(-400), bp(600), bp(500), bp(100)],
    Array(6).fill(0n),
  );
  series('total-loss', 10n ** 21n, 10n ** 21n, [bp(10), -WAD], [bp(5), bp(5)]);
  series(
    'alternating',
    10n ** 21n,
    10n ** 21n,
    Array.from({ length: 16 }, (_, i) => (i % 2 ? bp(-30) : bp(40))),
    Array(16).fill(bp(5)),
  );
  series('two-obs-only', WAD, WAD, [bp(20), bp(-10)], [bp(1), bp(1)]);
  series('single-obs', WAD, WAD, [bp(20)], [bp(1)]);
  // Random series.
  while (cases.length < 52) {
    const n = rng.int(3, 40);
    const drift = rng.int(-20, 30);
    const vol = rng.int(5, 200);
    const rS: bigint[] = [];
    const rB: bigint[] = [];
    for (let i = 0; i < n; i++) {
      rS.push(bp(drift + (rng.next() - 0.5) * 2 * vol));
      rB.push(bp((rng.next() - 0.5) * 2 * vol * 0.8));
    }
    series(
      `random-n${n}`,
      rng.logBig(10n ** 15n, 10n ** 26n),
      rng.logBig(10n ** 15n, 10n ** 26n),
      rS,
      rB,
    );
  }
  // Windowed evidence score (used for tWindow in the Funded freeze rule).
  for (let i = 0; i < 12; i++) {
    const n = rng.int(0, 30);
    const alphas = Array.from({ length: n }, () => bp((rng.next() - 0.55) * 100));
    cases.push({
      name: name('evidence'),
      fn: 'evidence',
      input: { alphas },
      output: { t: evidenceScore(alphas) },
    });
  }
  return file(
    'scoring/v1',
    'PRD §7.6 observation statistics. fn=series: sSeries[0]/bSeries[0] are the stage-start values, each next pair is one settle; output.steps[i] holds the observation and cumulative stats after settle i+1. fn=evidence: t over a plain alpha series (tWindow). All WAD-scaled integers; ddBps/consBps/n/nPos/maxDDBps are plain integers.',
    cases,
  );
}

// ───────────────────────────── fee ─────────────────────────────
export function feeFixture(): FixtureFile {
  const rng = new Rng(1004);
  const cases: unknown[] = [];
  let id = 0;
  const add = (n: string, i: Parameters<typeof crystallize>[0]) => {
    cases.push({
      name: `${String(++id).padStart(3, '0')}-${n}`,
      input: i,
      output: crystallize(i),
    });
  };
  const T = 1_000_000n * E18;
  const pk = (x: bigint) => x;
  add('below-hwm', {
    totalShares: T,
    R: (WAD * 9n) / 10n,
    hwmR: WAD,
    peakR: WAD,
    perfFeeBps: 2000,
    curatorCutBps: 1000,
  });
  add('equal-hwm', {
    totalShares: T,
    R: WAD,
    hwmR: WAD,
    peakR: WAD,
    perfFeeBps: 2000,
    curatorCutBps: 1000,
  });
  add('above-hwm', {
    totalShares: T,
    R: (WAD * 11n) / 10n,
    hwmR: WAD,
    peakR: (WAD * 11n) / 10n,
    perfFeeBps: 2000,
    curatorCutBps: 1000,
  });
  add('above-hwm-below-peak', {
    totalShares: T,
    R: (WAD * 11n) / 10n,
    hwmR: WAD,
    peakR: (WAD * 15n) / 10n,
    perfFeeBps: 2000,
    curatorCutBps: 1000,
  });
  add('zero-perf-fee', {
    totalShares: T,
    R: (WAD * 12n) / 10n,
    hwmR: WAD,
    peakR: (WAD * 12n) / 10n,
    perfFeeBps: 0,
    curatorCutBps: 1000,
  });
  add('cap-perf-fee', {
    totalShares: T,
    R: (WAD * 12n) / 10n,
    hwmR: WAD,
    peakR: (WAD * 12n) / 10n,
    perfFeeBps: 3000,
    curatorCutBps: 2000,
  });
  add('no-curator-cut', {
    totalShares: T,
    R: (WAD * 12n) / 10n,
    hwmR: WAD,
    peakR: (WAD * 12n) / 10n,
    perfFeeBps: 2000,
    curatorCutBps: 0,
  });
  add('tiny-total', {
    totalShares: 7n,
    R: (WAD * 12n) / 10n,
    hwmR: WAD,
    peakR: (WAD * 12n) / 10n,
    perfFeeBps: 2000,
    curatorCutBps: 1000,
  });
  add('huge-total', {
    totalShares: 10n ** 36n,
    R: pk(3n * WAD),
    hwmR: WAD,
    peakR: 3n * WAD,
    perfFeeBps: 3000,
    curatorCutBps: 2000,
  });
  add('one-wei-above', {
    totalShares: T,
    R: WAD + 1n,
    hwmR: WAD,
    peakR: WAD + 1n,
    perfFeeBps: 3000,
    curatorCutBps: 1000,
  });
  while (cases.length < 70) {
    const hwm = rng.big(WAD / 2n, 2n * WAD);
    const above = rng.next() < 0.7;
    const R = above ? hwm + rng.big(1n, 2n * WAD) : rng.big(1n, hwm);
    const peak = (R > hwm ? R : hwm) + rng.big(0n, WAD / 2n);
    add('random', {
      totalShares: rng.logBig(10n ** 6n, 10n ** 32n),
      R,
      hwmR: hwm,
      peakR: peak,
      perfFeeBps: rng.int(0, 3000),
      curatorCutBps: rng.int(0, 2000),
    });
  }
  return file(
    'fee/v1',
    'PRD §7.8 FeeLib.crystallize (post-fee R/hwmR/peakR update). curatorCutBps ≤ 2000, perfFeeBps ≤ 3000 in fixtures.',
    cases,
  );
}

// ───────────────────────────── ladder ─────────────────────────────
export const DEMO_LADDER: LadderParams = {
  n1: 24,
  n2: 12,
  t1: 2n * WAD,
  t2: (3n * WAD) / 2n,
  d1: 300,
  d2: 400,
  c1: 5500,
  dKill: 600,
  wKill: 24,
  tKill: 0n,
  dSlash: 1000,
  slashBps: 5000,
  mEarly: 12,
  kDeflate: 5000,
  nMax: 96,
  maxFundedStrategies: 8,
};

export function ladderFixture(): FixtureFile {
  const rng = new Rng(1005);
  const cases: unknown[] = [];
  let id = 0;
  const name = (n: string) => `${String(++id).padStart(3, '0')}-${n}`;
  const p = DEMO_LADDER;

  for (const [shadows, kd] of [
    [0, 5000],
    [1, 5000],
    [2, 5000],
    [3, 5000],
    [4, 5000],
    [6, 5000],
    [8, 5000],
    [16, 5000],
    [255, 5000],
    [8, 0],
    [8, 20000],
  ] as const) {
    cases.push({
      name: name('deflate'),
      fn: 'deflatedT1',
      input: { t1: p.t1, kDeflate: kd, shadowsByManager: shadows },
      output: { deflatedT1: deflatedT1(p.t1, kd, shadows) },
    });
  }

  const evalCase = (
    n: string,
    stage: Stage,
    stats: LadderStats,
    shadowsByManager: number,
    fundedCount: number,
    params: LadderParams = p,
  ) => {
    const input = { stage, stats, params, shadowsByManager, fundedCount };
    cases.push({ name: name(n), fn: 'evaluate', input, output: evaluateLadder(input) });
  };
  const good: LadderStats = { n: 30, t: 3n * WAD, tWindow: WAD, maxDDBps: 100, consBps: 6000 };
  // Boundary cases for every branch.
  evalCase('shadow-eligible', 'Shadow', good, 1, 0);
  evalCase('shadow-n-short', 'Shadow', { ...good, n: 23 }, 1, 0);
  evalCase('shadow-n-exact', 'Shadow', { ...good, n: 24 }, 1, 0);
  evalCase('shadow-t-short', 'Shadow', { ...good, t: 2n * WAD - 1n }, 1, 0);
  evalCase('shadow-t-exact', 'Shadow', { ...good, t: 2n * WAD }, 1, 0);
  evalCase('shadow-dd-over', 'Shadow', { ...good, maxDDBps: 301 }, 1, 0);
  evalCase('shadow-dd-exact', 'Shadow', { ...good, maxDDBps: 300 }, 1, 0);
  evalCase('shadow-cons-short', 'Shadow', { ...good, consBps: 5499 }, 1, 0);
  evalCase('shadow-cons-exact', 'Shadow', { ...good, consBps: 5500 }, 1, 0);
  evalCase('shadow-sybil-6', 'Shadow', { ...good, t: 2n * WAD + WAD / 2n }, 6, 0);
  evalCase('shadow-sybil-8', 'Shadow', { ...good, t: 2n * WAD + WAD / 2n }, 8, 0);
  evalCase('shadow-retire', 'Shadow', { ...good, n: 96, t: 0n }, 1, 0);
  evalCase('shadow-nmax-but-eligible', 'Shadow', { ...good, n: 96 }, 1, 0);
  evalCase('seeded-freeze', 'Seeded', { ...good, maxDDBps: 600 }, 1, 0);
  evalCase('seeded-freeze-just-under', 'Seeded', { ...good, maxDDBps: 599, n: 5 }, 1, 0);
  evalCase('seeded-promote', 'Seeded', { ...good, maxDDBps: 400, n: 12, t: p.t2 }, 1, 0);
  evalCase('seeded-n-short', 'Seeded', { ...good, n: 11 }, 1, 0);
  evalCase('seeded-t-short', 'Seeded', { ...good, t: p.t2 - 1n }, 1, 0);
  evalCase('seeded-dd-over', 'Seeded', { ...good, maxDDBps: 401 }, 1, 0);
  evalCase('seeded-funded-full', 'Seeded', good, 1, 8);
  evalCase('seeded-funded-7', 'Seeded', good, 1, 7);
  evalCase('funded-ok', 'Funded', good, 1, 3);
  evalCase('funded-freeze-dd', 'Funded', { ...good, maxDDBps: 600 }, 1, 3);
  evalCase('funded-freeze-early-slash', 'Funded', { ...good, maxDDBps: 600, n: 11 }, 1, 3);
  evalCase('funded-freeze-n12', 'Funded', { ...good, maxDDBps: 600, n: 12 }, 1, 3);
  evalCase('funded-slash-dd', 'Funded', { ...good, maxDDBps: 1000 }, 1, 3);
  evalCase('funded-slash-dd-under', 'Funded', { ...good, maxDDBps: 999 }, 1, 3);
  evalCase('funded-window-freeze', 'Funded', { ...good, n: 24, tWindow: -1n }, 1, 3);
  evalCase('funded-window-zero', 'Funded', { ...good, n: 24, tWindow: 0n }, 1, 3);
  evalCase('funded-window-short-n', 'Funded', { ...good, n: 23, tWindow: -5n * WAD }, 1, 3);
  for (const st of ['None', 'Frozen', 'Retired'] as const)
    evalCase(`inert-${st.toLowerCase()}`, st, { ...good, maxDDBps: 9000 }, 1, 0);
  // Random.
  const stages: Stage[] = ['Shadow', 'Seeded', 'Funded'];
  while (cases.length < 80) {
    const stage = rng.pick(stages);
    evalCase(
      `random-${stage.toLowerCase()}`,
      stage,
      {
        n: rng.int(0, 120),
        t: rng.big(-2n * WAD, 5n * WAD),
        tWindow: rng.big(-3n * WAD, 3n * WAD),
        maxDDBps: rng.int(0, 1500),
        consBps: rng.int(0, 10_000),
      },
      rng.int(1, 8),
      rng.int(0, 8),
    );
  }
  return file(
    'ladder/v1',
    'PRD §7.7. fn=deflatedT1: t1 + kDeflate(bps)·floor(log2(shadows))·WAD/1e4. fn=evaluate: stage transition inputs/outputs for `settle` (Shadow→Seeded is completed by postBond; `eligibleSeeded` only flags eligibility). Stats are current-stage stats; tWindow is t over the last wKill alphas. t/tKill/t1/t2 WAD-scaled; drawdown and consistency in bps.',
    cases,
  );
}

// ───────────────────────────── valuation (B1.4) ─────────────────────────────
export function valuationFixture(): FixtureFile {
  const rng = new Rng(1006);
  const cases: unknown[] = [];
  let id = 0;
  const add = (n: string, ring: number[]) => {
    const v = valuation(ring);
    cases.push({
      name: `${String(++id).padStart(3, '0')}-${n}`,
      input: { ring },
      output: v,
    });
  };
  add('single', [100]);
  add('two-half-up', [0, 1]);
  add('neg-half-up', [-1, 0]);
  add('neg-third', [-3, -2, -2]);
  add('neg-two-thirds', [-3, -3, -2]);
  add('all-equal-16', Array(16).fill(-12345));
  add('spike-16', [...Array(15).fill(1000), 1800]);
  add('spike-down-16', [...Array(15).fill(1000), 200]);
  add('extreme-low', Array(8).fill(-887272));
  add('extreme-high', Array(8).fill(887271));
  add('mixed-sign', [-100, 100, -100, 100]);
  while (cases.length < 60) {
    const k = rng.pick([4, 8, 16, 32, 64]);
    const fill = rng.int(1, k);
    const base = rng.int(-300_000, 300_000);
    add(
      `random-K${k}-filled${fill}`,
      Array.from({ length: fill }, () => base + rng.int(-500, 500)),
    );
  }
  return file(
    'valuation/v1',
    'PRD §7.1 valuation tick: mean of the ring (most recent ≤ K block-open ticks), rounded half up (floor((2Σ+K)/(2K)) with K = ring length). Partial rings average over the filled slots.',
    cases,
  );
}

// ───────────────────────────── vol (B1.4) ─────────────────────────────
export function volFixture(): FixtureFile {
  const rng = new Rng(1007);
  const cases: unknown[] = [];
  let id = 0;
  const add = (n: string, ticks: number[]) => {
    cases.push({
      name: `${String(++id).padStart(3, '0')}-${n}`,
      input: { blockOpenTicks: ticks },
      output: { steps: volSeries(ticks) },
    });
  };
  add('constant', Array(10).fill(500));
  add('one-jump', [0, 0, 0, 40, 40, 40]);
  add('zigzag', [0, 10, 0, 10, 0, 10, 0, 10]);
  add(
    'trend',
    Array.from({ length: 30 }, (_, i) => i * 3),
  );
  add(
    'neg-trend',
    Array.from({ length: 30 }, (_, i) => -i * 3),
  );
  add('single-block', [100]);
  add('two-blocks', [100, 107]);
  add('big-move', [0, 5000, -5000]);
  while (cases.length < 55) {
    const n = rng.int(2, 60);
    let t = rng.int(-100_000, 100_000);
    const vol = rng.pick([1, 3, 10, 40, 200]);
    const ticks = [t];
    for (let i = 1; i < n; i++) {
      t += rng.int(-vol, vol);
      ticks.push(t);
    }
    add(`random-n${n}-vol${vol}`, ticks);
  }
  return file(
    'vol/v1',
    'PRD §7.12 VolLib. For each new block-open tick: d = tick − prev; ewma′ = λ·ewma/WAD + (WAD−λ)·d² with λ = 0.97e18, ewma starts at 0; σ = floor(sqrt(ewma·WAD)) (ticks per block, WAD-scaled). The on-chain field is uint128 (ITenureTypes.ProgramCtx); this file keeps full-precision sigmaWad.',
    cases,
  );
}

export function allMathFixtures(): Record<string, FixtureFile> {
  return {
    'reshape.json': reshapeFixture(),
    'benchmark.json': benchmarkFixture(),
    'scoring.json': scoringFixture(),
    'fee.json': feeFixture(),
    'ladder.json': ladderFixture(),
    'valuation.json': valuationFixture(),
    'vol.json': volFixture(),
  };
}

// ───────────────────────────── eip712 (B1.4 / S4) ─────────────────────────────
export async function eip712Fixture(): Promise<FixtureFile> {
  const rng = new Rng(1008);
  const signer = privateKeyToAccount(ANVIL_TEST_KEY_1).address;
  const hook = '0x7e4f0000000000000000000000000000000000a1' as const;
  const cases: unknown[] = [];
  const add = async (name: string, chainId: number, message: TargetIntent) => {
    cases.push({
      name,
      input: {
        domain: intentDomain(chainId, hook),
        primaryType: 'Target',
        types: targetTypes,
        message,
        signerPrivateKey: ANVIL_TEST_KEY_1,
        signer,
      },
      output: {
        digest: intentDigest(chainId, hook, message),
        signature: await signIntent(ANVIL_TEST_KEY_1, chainId, hook, message),
      },
    });
  };
  const m = (strategyId: bigint, lo: number, hi: number, core: number, nonce: bigint, deadline: bigint): TargetIntent => ({
    strategyId, tickLower: lo, tickUpper: hi, coreWeightBps: core, nonce, deadline,
  });
  await add('001-basic', 31337, m(1n, -200_000, -190_000, 10_000, 1n, 1_900_000_000n));
  await add('002-chain-1301', 1301, m(1n, -200_000, -190_000, 10_000, 1n, 1_900_000_000n));
  await add('003-positive-ticks', 31337, m(2n, 100, 4000, 5000, 7n, 1_900_000_000n));
  await add('004-negative-lower-only', 31337, m(3n, -887_220, 60, 0, 2n, 1_800_000_000n));
  await add('005-extremes', 31337, m(2n ** 255n, -887_272, 887_272, 65_535, 2n ** 64n - 1n, 2n ** 64n - 1n));
  await add('006-zero-values', 31337, m(0n, 0, 10, 0, 0n, 0n));
  for (let i = 0; i < 6; i++) {
    const lo = Math.floor(rng.int(-300_000, 200_000) / 10) * 10;
    await add(`${String(7 + i).padStart(3, '0')}-random`, rng.pick([31337, 1301, 84532]), m(
      BigInt(rng.int(1, 5000)), lo, lo + 10 * rng.int(1, 4000), rng.int(0, 10_000), BigInt(rng.int(1, 1000)), BigInt(rng.int(1_700_000_000, 2_100_000_000)),
    ));
  }
  return file(
    'eip712/v1',
    'PRD §7.14 submitTarget intent. Domain {name:"Tenure", version:"1", chainId, verifyingContract}; type Target(uint256 strategyId,int24 tickLower,int24 tickUpper,uint16 coreWeightBps,uint64 nonce,uint64 deadline). output.digest = viem hashTypedData (= keccak256(0x1901 ‖ domainSeparator ‖ structHash)); output.signature = 65-byte secp256k1 signature (r‖s‖v) by signerPrivateKey (anvil test key #1, public, test only). verifyingContract here is a fixed placeholder address: the Solidity test must build the digest for that address/chainId (not for the deployed hook).',
    cases,
  );
}
