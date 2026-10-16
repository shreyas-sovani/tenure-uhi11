import { describe, expect, it } from 'vitest';
import { crystallize, WAD } from '../src/math';
import { Rng } from '../src/fixtures/rng';

const base = { totalShares: 1_000_000n * WAD, perfFeeBps: 2000, curatorCutBps: 1000 };

describe('fee (PRD §7.8)', () => {
  it('no fee when R ≤ hwm', () => {
    for (const R of [WAD / 2n, WAD, (WAD * 11n) / 10n]) {
      const r = crystallize({ ...base, R, hwmR: (WAD * 11n) / 10n, peakR: (WAD * 12n) / 10n });
      expect(r.feeShares).toBe(0n);
      expect(r.crystallized).toBe(false);
      expect(r.R).toBe(R);
      expect(r.totalShares).toBe(base.totalShares);
    }
  });

  it('crystallizes on outperformance, splits curator cut, dilutes R, ratchets hwm', () => {
    const r = crystallize({ ...base, R: (WAD * 11n) / 10n, hwmR: WAD, peakR: (WAD * 11n) / 10n });
    expect(r.crystallized).toBe(true);
    // outperf = 0.1/1.1 ; fee = total · 0.0909.. · 0.2
    expect(r.feeShares).toBe(
      (((base.totalShares * (((WAD / 10n) * WAD) / ((WAD * 11n) / 10n))) / WAD) * 2000n) / 10_000n,
    );
    expect(r.curatorShares).toBe((r.feeShares * 1000n) / 10_000n);
    expect(r.managerShares + r.curatorShares).toBe(r.feeShares);
    expect(r.totalShares).toBe(base.totalShares + r.feeShares);
    expect(r.R < (WAD * 11n) / 10n).toBe(true);
    expect(r.R > WAD).toBe(true);
    expect(r.hwmR).toBe(r.R);
    expect(r.peakR).toBe((WAD * 11n) / 10n);
  });

  it('same outperformance is not charged twice', () => {
    const first = crystallize({
      ...base,
      R: (WAD * 12n) / 10n,
      hwmR: WAD,
      peakR: (WAD * 12n) / 10n,
    });
    const second = crystallize({
      ...base,
      totalShares: first.totalShares,
      R: first.R,
      hwmR: first.hwmR,
      peakR: first.peakR,
    });
    expect(second.feeShares).toBe(0n);
  });

  it('fuzz: fee ≤ perfFee × outperformance; hwm non-decreasing for perfFee ≤ cap', () => {
    const rng = new Rng(5);
    for (let i = 0; i < 3000; i++) {
      const hwm = rng.big(WAD / 2n, 2n * WAD);
      const R = rng.big(WAD / 2n, 3n * WAD);
      const perf = rng.int(0, 3000);
      const total = rng.logBig(10n ** 6n, 10n ** 30n);
      const r = crystallize({
        totalShares: total,
        R,
        hwmR: hwm,
        peakR: R > hwm ? R : hwm,
        perfFeeBps: perf,
        curatorCutBps: rng.int(0, 2000),
      });
      if (R <= hwm) {
        expect(r.feeShares).toBe(0n);
      } else {
        const bound = (total * (R - hwm) * BigInt(perf)) / (R * 10_000n);
        expect(r.feeShares <= bound + 1n).toBe(true);
        expect(r.hwmR >= hwm - 1n).toBe(true);
        expect(r.peakR >= r.R).toBe(true);
      }
    }
  });
});
