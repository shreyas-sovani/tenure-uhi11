import { describe, expect, it } from 'vitest';
import type { Hex } from 'viem';
import { decodeSlot0 } from '../src/commands/ops';
import {
  benchmarkLabel,
  consistencyBps,
  evidenceNumber,
  nextStageTargets,
  stageFromIndex,
  unitsToNumber,
  wadToNumber,
} from '../src/chain/view';

describe('chain view', () => {
  it('maps stages and benchmarks', () => {
    expect(stageFromIndex(3)).toBe('Funded');
    expect(stageFromIndex(99)).toBe('None');
    expect(benchmarkLabel(0)).toBe('Full range');
    expect(benchmarkLabel(1)).toBe('Band');
  });

  it('converts WAD and token units without rounding the whole part', () => {
    expect(wadToNumber(2n * 10n ** 18n)).toBe(2);
    expect(wadToNumber(15n * 10n ** 17n)).toBeCloseTo(1.5);
    expect(unitsToNumber(1000n * 10n ** 6n, 6)).toBe(1000);
    expect(unitsToNumber(25n * 10n ** 6n, 6)).toBe(25);
  });

  it('evidence is 0 below three observations and consistency is nPos/n', () => {
    expect(evidenceNumber(0, 0n, 0n)).toBe(0);
    expect(evidenceNumber(2, 10n ** 18n, 10n ** 18n)).toBe(0);
    expect(consistencyBps(0, 0)).toBe(0);
    expect(consistencyBps(4, 3)).toBe(7500);
  });

  it('sign-extends a 24-bit tick out of a slot0 word', () => {
    const sqrt = 123n;
    const tick = -198165;
    const packed = sqrt | (BigInt(tick & 0xffffff) << 160n);
    const word = `0x${packed.toString(16).padStart(64, '0')}` as Hex;
    expect(decodeSlot0(word)).toEqual({ sqrt, tick });
  });

  it('picks the next ladder gate for the current stage', () => {
    const ladder = { n1: 24, n2: 12, nMax: 96, t1: 2, t2: 1.5, d1: 300, d2: 400 };
    expect(nextStageTargets('Shadow', ladder).nRequired).toBe(24);
    expect(nextStageTargets('Seeded', ladder).evidenceRequired).toBe(1.5);
    expect(nextStageTargets('Funded', ladder).nRequired).toBe(96);
  });
});
