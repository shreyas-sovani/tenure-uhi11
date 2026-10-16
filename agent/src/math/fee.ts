/** Alpha-only HWM performance fee — PRD §7.8 (Funded strategies). */
import { BPS, max, WAD } from './wad';

export interface FeeInput {
  totalShares: bigint;
  R: bigint;
  hwmR: bigint;
  peakR: bigint;
  perfFeeBps: number;
  curatorCutBps: number;
}

export interface FeeResult {
  crystallized: boolean;
  feeShares: bigint;
  managerShares: bigint;
  curatorShares: bigint;
  totalShares: bigint;
  R: bigint;
  hwmR: bigint;
  peakR: bigint;
}

export function crystallize(i: FeeInput): FeeResult {
  if (i.R <= i.hwmR) {
    return {
      crystallized: false,
      feeShares: 0n,
      managerShares: 0n,
      curatorShares: 0n,
      totalShares: i.totalShares,
      R: i.R,
      hwmR: i.hwmR,
      peakR: i.peakR,
    };
  }
  const outperf = ((i.R - i.hwmR) * WAD) / i.R;
  const feeShares = (((i.totalShares * outperf) / WAD) * BigInt(i.perfFeeBps)) / BPS;
  const curatorShares = (feeShares * BigInt(i.curatorCutBps)) / BPS;
  const managerShares = feeShares - curatorShares;
  const totalShares = i.totalShares + feeShares;
  const R = (i.R * i.totalShares) / totalShares;
  return {
    crystallized: feeShares > 0n,
    feeShares,
    managerShares,
    curatorShares,
    totalShares,
    R,
    hwmR: R,
    peakR: max(i.peakR, R),
  };
}
