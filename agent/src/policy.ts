/** Target policy checks — PRD §7.14. Returns human-readable reasons; empty means the target is allowed. */
import { isAligned } from './math/tick';

export interface PolicyInput {
  tickLower: number;
  tickUpper: number;
  spacing: number;
  valTick: number;
  minWidth: number;
  maxWidth: number;
  maxOffset: number;
  minTargetInterval: number;
  now: number;
  lastTargetAt: number;
}

export function targetPolicyErrors(p: PolicyInput): string[] {
  const errors: string[] = [];
  const width = p.tickUpper - p.tickLower;
  if (!(p.tickLower < p.tickUpper)) errors.push('Lower tick must be below upper tick');
  if (!isAligned(p.tickLower, p.spacing) || !isAligned(p.tickUpper, p.spacing)) {
    errors.push(`Ticks must align to spacing ${p.spacing}`);
  }
  if (width < p.minWidth) errors.push(`Width ${width} is below min ${p.minWidth}`);
  if (width > p.maxWidth) errors.push(`Width ${width} is above max ${p.maxWidth}`);
  const mid = Math.floor((p.tickLower + p.tickUpper) / 2);
  const offset = Math.abs(mid - p.valTick);
  if (offset > p.maxOffset)
    errors.push(`Mid is ${offset} ticks from valuation (max ${p.maxOffset})`);
  if (p.lastTargetAt > 0 && p.now - p.lastTargetAt < p.minTargetInterval) {
    const wait = p.minTargetInterval - (p.now - p.lastTargetAt);
    errors.push(`Cooldown: wait ${wait}s`);
  }
  return errors;
}
