import { describe, expect, it } from 'vitest';
import { targetPolicyErrors } from '../src/policy';

const base = {
  tickLower: -200600,
  tickUpper: -199400,
  spacing: 10,
  valTick: -200000,
  minWidth: 20,
  maxWidth: 4000,
  maxOffset: 2000,
  minTargetInterval: 60,
  now: 1_000,
  lastTargetAt: 0,
};

describe('target policy (PRD §7.14)', () => {
  it('accepts an aligned in-range target', () => {
    expect(targetPolicyErrors(base)).toEqual([]);
  });

  it('rejects a narrow range, a far mid, an unaligned tick, and a cooldown', () => {
    expect(targetPolicyErrors({ ...base, tickUpper: base.tickLower + 10 }).join(' ')).toMatch(
      /below min/,
    );
    expect(targetPolicyErrors({ ...base, valTick: -190000 }).join(' ')).toMatch(/valuation/);
    expect(targetPolicyErrors({ ...base, tickLower: -200601 }).join(' ')).toMatch(/align/);
    expect(targetPolicyErrors({ ...base, lastTargetAt: 980, now: 1_000 }).join(' ')).toMatch(
      /Cooldown/,
    );
  });
});
