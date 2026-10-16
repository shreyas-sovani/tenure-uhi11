import { describe, expect, it } from 'vitest';
import { deflatedT1, evaluateLadder, WAD, type LadderParams, type LadderStats } from '../src/math';

const params: LadderParams = {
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
const good: LadderStats = { n: 30, t: 3n * WAD, tWindow: WAD, maxDDBps: 100, consBps: 6000 };
const ev = (
  stage: Parameters<typeof evaluateLadder>[0]['stage'],
  stats: Partial<LadderStats>,
  extra: Partial<Parameters<typeof evaluateLadder>[0]> = {},
) =>
  evaluateLadder({
    stage,
    stats: { ...good, ...stats },
    params,
    shadowsByManager: 1,
    fundedCount: 0,
    ...extra,
  });

describe('ladder (PRD §7.7)', () => {
  it('deflation: t1 + k·floor(log2(shadows))', () => {
    expect(deflatedT1(2n * WAD, 5000, 0)).toBe(2n * WAD);
    expect(deflatedT1(2n * WAD, 5000, 1)).toBe(2n * WAD);
    expect(deflatedT1(2n * WAD, 5000, 2)).toBe(2n * WAD + WAD / 2n);
    expect(deflatedT1(2n * WAD, 5000, 6)).toBe(3n * WAD); // log2(6)=2 → +1.0
    expect(deflatedT1(2n * WAD, 5000, 8)).toBe(2n * WAD + (3n * WAD) / 2n);
    expect(deflatedT1(2n * WAD, 0, 8)).toBe(2n * WAD);
  });

  it('Shadow: each condition blocks eligibility', () => {
    expect(ev('Shadow', {}).eligibleSeeded).toBe(true);
    expect(ev('Shadow', { n: 23 }).eligibleSeeded).toBe(false);
    expect(ev('Shadow', { t: 2n * WAD - 1n }).eligibleSeeded).toBe(false);
    expect(ev('Shadow', { maxDDBps: 301 }).eligibleSeeded).toBe(false);
    expect(ev('Shadow', { consBps: 5499 }).eligibleSeeded).toBe(false);
    expect(ev('Shadow', {}).next).toBe('Shadow');
  });

  it('Shadow: Sybil deflation raises the bar', () => {
    const s = { t: 2n * WAD + WAD / 4n };
    expect(ev('Shadow', s, { shadowsByManager: 1 }).eligibleSeeded).toBe(true);
    expect(ev('Shadow', s, { shadowsByManager: 4 }).eligibleSeeded).toBe(false);
  });

  it('Shadow: nMax retires only if not eligible', () => {
    expect(ev('Shadow', { n: 96, t: 0n }).next).toBe('Retired');
    expect(ev('Shadow', { n: 96, t: 0n }).retired).toBe(true);
    expect(ev('Shadow', { n: 96 }).next).toBe('Shadow');
  });

  it('Seeded: freeze / promote / not yet / funded full', () => {
    expect(ev('Seeded', { maxDDBps: 600 }).next).toBe('Frozen');
    expect(ev('Seeded', { maxDDBps: 400, n: 12, t: params.t2, consBps: 0 }).next).toBe('Funded');
    expect(ev('Seeded', { n: 11 }).next).toBe('Seeded');
    expect(ev('Seeded', { t: params.t2 - 1n }).next).toBe('Seeded');
    expect(ev('Seeded', { maxDDBps: 401 }).next).toBe('Seeded');
    const full = ev('Seeded', {}, { fundedCount: 8 });
    expect(full.next).toBe('Seeded');
    expect(full.fundedBlocked).toBe(true);
    expect(ev('Seeded', {}, { fundedCount: 7 }).next).toBe('Funded');
    expect(ev('Seeded', { maxDDBps: 600 }).slash).toBe(false);
  });

  it('Funded: freeze via DD or window t; early kill slashes; DD ≥ dSlash slashes', () => {
    expect(ev('Funded', {}).next).toBe('Funded');
    const k = ev('Funded', { maxDDBps: 600, n: 13 });
    expect(k.next).toBe('Frozen');
    expect(k.slash).toBe(false);
    const early = ev('Funded', { maxDDBps: 600, n: 11 });
    expect(early.frozen && early.slash).toBe(true);
    const deep = ev('Funded', { maxDDBps: 1000, n: 40 });
    expect(deep.frozen && deep.slash).toBe(true);
    const win = ev('Funded', { n: 24, tWindow: -1n });
    expect(win.next).toBe('Frozen');
    expect(win.slash).toBe(false);
    expect(ev('Funded', { n: 23, tWindow: -1n }).next).toBe('Funded');
    expect(ev('Funded', { n: 24, tWindow: 0n }).next).toBe('Funded');
  });

  it('other stages are inert', () => {
    for (const st of ['None', 'Frozen', 'Retired'] as const) {
      const r = ev(st, { maxDDBps: 9999 });
      expect(r.next).toBe(st);
      expect(r.frozen || r.slash || r.retired).toBe(false);
    }
  });
});
