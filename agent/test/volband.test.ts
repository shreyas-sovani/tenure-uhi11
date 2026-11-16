import { describe, expect, it } from 'vitest';
import { decodeAbiParameters, type Hex } from 'viem';
import { DEFAULT_VOLBAND, encodeVolbandParams, volbandTarget } from '../src/brains/volband';
import { WAD } from '../src/math/wad';

describe('volband target (PRD §7.13)', () => {
  it('clamps a 1-tick σ over 3600 blocks up to minW and aligns to spacing', () => {
    // half = 3 * 1 * sqrt(3600) = 180, then clamp to minW 600
    const t = volbandTarget(DEFAULT_VOLBAND, {
      tick: -200000,
      valTick: -200000,
      sigmaTicksWad: WAD,
      curLower: -201000,
      curUpper: -199000,
      first: true,
    });
    expect(t.half).toBe(600);
    expect(t.tickLower).toBe(-200600);
    expect(t.tickUpper).toBe(-199400);
    expect(t.tickLower / 10).toBe(-20060);
    expect(t.tickUpper / 10).toBe(-19940);
    expect(t.coreWeightBps).toBe(10_000);
    expect(t.shouldUpdate).toBe(true);
  });

  it('clamps a huge σ down to maxW', () => {
    const t = volbandTarget(DEFAULT_VOLBAND, {
      tick: 0,
      valTick: 0,
      sigmaTicksWad: 100n * WAD,
      curLower: -100,
      curUpper: 100,
      first: false,
    });
    expect(t.half).toBe(6000);
    expect(t.tickLower).toBe(-6000);
    expect(t.tickUpper).toBe(6000);
  });

  it('does not update when the tick is inside the τ band', () => {
    const t = volbandTarget(
      { ...DEFAULT_VOLBAND, minW: 10, maxW: 6000 },
      {
        tick: -200000,
        valTick: -200000,
        sigmaTicksWad: WAD,
        curLower: -200600,
        curUpper: -199400,
        first: false,
      },
    );
    // curHalf = 600, τ = 0.5 → band 300. tick is at the center.
    expect(t.shouldUpdate).toBe(false);
  });

  it('updates when the tick leaves the τ band', () => {
    const t = volbandTarget(
      { ...DEFAULT_VOLBAND, minW: 10, maxW: 6000 },
      {
        tick: -200000 + 400,
        valTick: -200000,
        sigmaTicksWad: WAD,
        curLower: -200600,
        curUpper: -199400,
        first: false,
      },
    );
    expect(t.shouldUpdate).toBe(true);
  });

  it('encodes params the way VolBandProgram.encodeParams does', () => {
    const encoded = encodeVolbandParams({
      kWad: 3n * 10n ** 18n,
      horizonBlocks: 3600n,
      tauWad: 5n * 10n ** 17n,
      minHalf: 600,
      maxHalf: 6000,
      coreWeightBps: 10_000,
    });
    const decoded = decodeAbiParameters(
      [
        { type: 'uint256' },
        { type: 'uint256' },
        { type: 'uint256' },
        { type: 'int24' },
        { type: 'int24' },
        { type: 'uint16' },
      ],
      encoded as Hex,
    );
    expect(decoded).toEqual([3n * 10n ** 18n, 3600n, 5n * 10n ** 17n, 600, 6000, 10_000]);
  });
});
