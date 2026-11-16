/** Target policy checks — PRD §7.14. Returns human-readable reasons; empty means the target is allowed. */
import { floorToSpacing, isAligned } from './math/tick';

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

/** Shrink or grow a band so it is aligned, centered on `valTick`, and inside the width bounds. */
export function fitTargetToPolicy(p: {
  tickLower: number;
  tickUpper: number;
  spacing: number;
  valTick: number;
  minWidth: number;
  maxWidth: number;
}): { tickLower: number; tickUpper: number } {
  if (p.spacing <= 0) throw new Error('spacing must be > 0');
  const minW = Math.ceil(p.minWidth / p.spacing) * p.spacing;
  const maxW = Math.floor(p.maxWidth / p.spacing) * p.spacing;
  let width = p.tickUpper - p.tickLower;
  if (!Number.isFinite(width) || width <= 0) width = minW;
  width = Math.floor(width / p.spacing) * p.spacing;
  if (width < minW) width = minW;
  if (maxW >= minW && width > maxW) width = maxW;
  const half = Math.floor(width / 2);
  const tickLower = floorToSpacing(p.valTick - half, p.spacing);
  return { tickLower, tickUpper: tickLower + width };
}

export function prepareTarget(p: PolicyInput & { coreWeightBps: number }): {
  tickLower: number;
  tickUpper: number;
  coreWeightBps: number;
  errors: string[];
} {
  const fitted = fitTargetToPolicy(p);
  const errors = targetPolicyErrors({ ...p, ...fitted });
  if (!Number.isInteger(p.coreWeightBps) || p.coreWeightBps < 0 || p.coreWeightBps > 10_000) {
    errors.push('Core weight must be an integer from 0 to 10000');
  }
  return { ...fitted, coreWeightBps: p.coreWeightBps, errors };
}
