/** Global pool-creation bounds from PRD §4.3. The contract enforces these; the form mirrors them. */

export interface Bound<T> {
  min: T;
  max: T;
}

export const POOL_BOUNDS = {
  epochLength: { min: 60, max: 7 * 24 * 3600 },
  kTwap: { min: 4, max: 64 },
  tickSpacing: [1, 10, 60] as const,
  baseFee: { min: 0, max: 1_000_000 },
  curatorCutBps: { min: 0, max: 2_000 },
  maxFundedStrategies: { min: 1, max: 16 },
  dirFeeMaxBpsOfBase: 5_000, // ≤ 50% of base
} as const;

export interface CreateDraft {
  tickSpacing: number;
  baseFee: number;
  epochLength: number;
  kTwap: number;
  curatorCutBps: number;
  maxFundedStrategies: number;
  dirFeeMaxBps: number;
  minWidth: number;
  maxWidth: number;
}

export function createPoolErrors(d: CreateDraft): string[] {
  const e: string[] = [];
  if (!POOL_BOUNDS.tickSpacing.includes(d.tickSpacing as 1 | 10 | 60)) {
    e.push('Tick spacing must be 1, 10, or 60');
  }
  if (d.epochLength < POOL_BOUNDS.epochLength.min || d.epochLength > POOL_BOUNDS.epochLength.max) {
    e.push(
      `Epoch length must be between ${POOL_BOUNDS.epochLength.min}s and ${POOL_BOUNDS.epochLength.max}s`,
    );
  }
  if (d.kTwap < POOL_BOUNDS.kTwap.min || d.kTwap > POOL_BOUNDS.kTwap.max) {
    e.push(`K_twap must be between ${POOL_BOUNDS.kTwap.min} and ${POOL_BOUNDS.kTwap.max}`);
  }
  if (d.baseFee < 0 || d.baseFee > POOL_BOUNDS.baseFee.max) e.push('Base fee must be ≤ 100%');
  if (d.curatorCutBps < 0 || d.curatorCutBps > POOL_BOUNDS.curatorCutBps.max) {
    e.push('Curator cut must be ≤ 20%');
  }
  if (
    d.maxFundedStrategies < POOL_BOUNDS.maxFundedStrategies.min ||
    d.maxFundedStrategies > POOL_BOUNDS.maxFundedStrategies.max
  ) {
    e.push('Funded strategies must be between 1 and 16');
  }
  const dirCap = Math.floor((d.baseFee * POOL_BOUNDS.dirFeeMaxBpsOfBase) / 10_000);
  if (d.dirFeeMaxBps < 0 || d.dirFeeMaxBps > dirCap) {
    e.push(`Directional fee max must be ≤ 50% of base (${dirCap})`);
  }
  if (d.minWidth <= 0 || d.maxWidth < d.minWidth) e.push('Width bounds must satisfy 0 < min ≤ max');
  if (d.tickSpacing > 0 && (d.minWidth % d.tickSpacing !== 0 || d.maxWidth % d.tickSpacing !== 0)) {
    e.push('Width bounds must align to tick spacing');
  }
  return e;
}

export const DEMO_CREATE: CreateDraft = {
  tickSpacing: 10,
  baseFee: 3000,
  epochLength: 600,
  kTwap: 16,
  curatorCutBps: 1000,
  maxFundedStrategies: 8,
  dirFeeMaxBps: 900,
  minWidth: 20,
  maxWidth: 4000,
};
