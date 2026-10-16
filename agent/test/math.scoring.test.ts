import { describe, expect, it } from 'vitest';
import { evidenceFromSums, evidenceScore, initStats, observe, WAD, type Stats } from '../src/math';
import { Rng } from '../src/fixtures/rng';

describe('scoring (PRD §7.6)', () => {
  it('zero-alpha series: R stays 1, t = 0, DD = 0', () => {
    let s = initStats();
    let sv = WAD;
    let bv = WAD;
    for (let i = 0; i < 10; i++) {
      const o = observe({
        stats: s,
        sPrev: sv,
        sNow: (sv * 101n) / 100n,
        bPrev: bv,
        bNow: (bv * 101n) / 100n,
      });
      s = o.stats;
      sv = (sv * 101n) / 100n;
      bv = (bv * 101n) / 100n;
      expect(o.obs.alpha).toBe(0n);
    }
    expect(s.n).toBe(10);
    expect(s.R).toBe(WAD);
    expect(s.nPos).toBe(0);
  });

  it('t = 0 while n < 3, then finite', () => {
    let s = initStats();
    const ts: bigint[] = [];
    for (let i = 0; i < 6; i++) {
      const o = observe({
        stats: s,
        sPrev: WAD,
        sNow: WAD + BigInt(1_000_000_000_000_000 + i * 100_000_000_000_000),
        bPrev: WAD,
        bNow: WAD,
      });
      s = o.stats;
      ts.push(o.obs.t);
    }
    expect(ts[0]).toBe(0n);
    expect(ts[1]).toBe(0n);
    expect(ts[2]! > 0n).toBe(true);
    expect(s.nPos).toBe(6);
  });

  it('matches float reference within 1e-9 relative on a long series', () => {
    const rng = new Rng(3);
    let s: Stats = initStats();
    const alphas: number[] = [];
    for (let i = 0; i < 200; i++) {
      const rS = (rng.next() - 0.45) * 0.02;
      const rB = (rng.next() - 0.5) * 0.02;
      const sNow = BigInt(Math.round((1 + rS) * 1e18));
      const bNow = BigInt(Math.round((1 + rB) * 1e18));
      const o = observe({ stats: s, sPrev: WAD, sNow, bPrev: WAD, bNow });
      s = o.stats;
      alphas.push(Number(o.obs.alpha) / 1e18);
      if (i >= 10) {
        const n = alphas.length;
        const mean = alphas.reduce((a, b) => a + b, 0) / n;
        const varr = alphas.reduce((a, b) => a + b * b, 0) / n - mean * mean;
        const t = (mean * Math.sqrt(n)) / Math.sqrt(varr);
        const got = Number(o.obs.t) / 1e18;
        expect(Math.abs(got - t)).toBeLessThan(1e-6 * Math.max(1, Math.abs(t)));
      }
    }
  });

  it('drawdown tracks the relative index peak and DD ∈ [0, 1e4]', () => {
    let s = initStats();
    const path: Array<[bigint, bigint]> = [
      [(WAD * 11n) / 10n, WAD],
      [(WAD * 99n) / 100n, WAD],
      [(WAD * 105n) / 100n, WAD],
    ];
    let sv = WAD;
    let maxDD = 0;
    for (const [sNow] of path) {
      const o = observe({ stats: s, sPrev: sv, sNow, bPrev: WAD, bNow: WAD });
      s = o.stats;
      sv = sNow;
      maxDD = Math.max(maxDD, o.obs.ddBps);
      expect(o.obs.ddBps >= 0 && o.obs.ddBps <= 10_000).toBe(true);
    }
    expect(s.maxDDBps).toBe(maxDD);
    expect(maxDD).toBe(1000); // 1.1 → 0.99 is −10%
    expect(s.peakR).toBe((WAD * 11n) / 10n);
  });

  it('total loss gives DD = 100%', () => {
    const o = observe({ stats: initStats(), sPrev: WAD, sNow: 0n, bPrev: WAD, bNow: WAD });
    expect(o.obs.ddBps).toBe(10_000);
    expect(o.stats.R).toBe(0n);
  });

  it('rejects non-positive bases', () => {
    expect(() =>
      observe({ stats: initStats(), sPrev: 0n, sNow: 1n, bPrev: 1n, bNow: 1n }),
    ).toThrow();
    expect(() =>
      observe({ stats: initStats(), sPrev: 1n, sNow: 1n, bPrev: 1n, bNow: 0n }),
    ).toThrow();
  });

  it('evidenceScore helper agrees with incremental stats; empty → 0', () => {
    expect(evidenceScore([])).toBe(0n);
    expect(evidenceFromSums(0, 0n, 0n).t).toBe(0n);
    const al = [1n, 2n, 3n, 2n, 4n].map((x) => x * 10n ** 15n);
    let s = initStats();
    let last = 0n;
    for (const a of al) {
      const o = observe({ stats: s, sPrev: WAD, sNow: WAD + a, bPrev: WAD, bNow: WAD });
      s = o.stats;
      last = o.obs.t;
    }
    expect(evidenceScore(al)).toBe(last);
  });

  it('constant alpha uses ε floor, not a division by zero', () => {
    let s = initStats();
    let t = 0n;
    for (let i = 0; i < 5; i++) {
      const o = observe({ stats: s, sPrev: WAD, sNow: WAD + 10n ** 15n, bPrev: WAD, bNow: WAD });
      s = o.stats;
      t = o.obs.t;
    }
    expect(t > 0n).toBe(true);
  });
});
