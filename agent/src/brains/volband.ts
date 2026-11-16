/** VolBand target — PRD §7.13. `half = clamp(k·σ·√horizon, minW, maxW)`, center = valTick. */
import { encodeAbiParameters, type Hex } from 'viem';
import { floorToSpacing, ceilToSpacing } from '../math/tick';
import { isqrt, WAD } from '../math/wad';

export interface VolBandParams {
  /** Multiplier on σ·√horizon (DEFAULT uses 3). */
  k: number;
  horizonBlocks: number;
  /** τ in WAD (0.5e18 = 50% of the current half-width). */
  tauWad: bigint;
  minW: number;
  maxW: number;
  coreWeightBps: number;
  spacing: number;
}

export interface VolBandState {
  tick: number;
  valTick: number;
  /** σ in ticks/block, WAD-scaled (same unit as `ProgramCtx.sigmaTicksWad`). */
  sigmaTicksWad: bigint;
  curLower: number;
  curUpper: number;
  /** True when the strategy has never applied a target. */
  first: boolean;
}

export interface VolBandTarget {
  tickLower: number;
  tickUpper: number;
  coreWeightBps: number;
  half: number;
  shouldUpdate: boolean;
}

/** Matches `VolBandProgram.encodeParams` / `LedgerModule.DEFAULT_PARAMS`. */
export function encodeVolbandParams(p: {
  kWad: bigint;
  horizonBlocks: bigint;
  tauWad: bigint;
  minHalf: number;
  maxHalf: number;
  coreWeightBps: number;
}): Hex {
  return encodeAbiParameters(
    [
      { type: 'uint256' },
      { type: 'uint256' },
      { type: 'uint256' },
      { type: 'int24' },
      { type: 'int24' },
      { type: 'uint16' },
    ],
    [p.kWad, p.horizonBlocks, p.tauWad, p.minHalf, p.maxHalf, p.coreWeightBps],
  );
}

export const DEFAULT_VOLBAND: VolBandParams = {
  k: 3,
  horizonBlocks: 3600,
  tauWad: 500_000_000_000_000_000n,
  minW: 600,
  maxW: 6000,
  coreWeightBps: 10_000,
  spacing: 10,
};

export function volbandTarget(params: VolBandParams, state: VolBandState): VolBandTarget {
  if (params.spacing <= 0) throw new Error('spacing must be > 0');
  if (params.k < 0) throw new Error('k must be ≥ 0');
  if (params.minW > params.maxW) throw new Error('minW > maxW');
  const sqrtH = isqrt(BigInt(Math.max(0, params.horizonBlocks)));
  let half = Number((BigInt(params.k) * state.sigmaTicksWad * sqrtH) / WAD);
  if (!Number.isFinite(half) || half < 0) half = 0;
  if (half < params.minW) half = params.minW;
  if (half > params.maxW) half = params.maxW;

  const lower = floorToSpacing(state.valTick - half, params.spacing);
  const upper = ceilToSpacing(state.valTick + half, params.spacing);
  const curHalf = Math.floor((state.curUpper - state.curLower) / 2);
  const curCenter = state.curLower + curHalf;
  const tauHalf = Number((params.tauWad * BigInt(Math.max(0, curHalf))) / WAD);
  const drifted = Math.abs(state.tick - curCenter) > tauHalf;
  return {
    tickLower: lower,
    tickUpper: upper,
    coreWeightBps: params.coreWeightBps,
    half,
    shouldUpdate: state.first || drifted,
  };
}
