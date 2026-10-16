// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {FixedPointMathLib} from "solady/utils/FixedPointMathLib.sol";
import {IStrategyProgram} from "../interfaces/IStrategyProgram.sol";
import {ProgramCtx, Target} from "../interfaces/ITenureTypes.sol";

/// @title VolBandProgram: tau-reset volatility band (PRD §7.13)
/// @notice params = abi.encode(uint256 kWad, uint256 horizonBlocks, uint256 tauWad, int24 minHalf, int24 maxHalf, uint16 coreWeightBps)
///         half = clamp(k * sigma * sqrt(horizon), minHalf, maxHalf); center = valTick;
///         shouldUpdate = first || |tick - curCenter| > tau * curHalf. Output aligned to the pool tick spacing.
contract VolBandProgram is IStrategyProgram {
    uint256 internal constant WAD = 1e18;

    function encodeParams(
        uint256 kWad,
        uint256 horizonBlocks,
        uint256 tauWad,
        int24 minHalf,
        int24 maxHalf,
        uint16 coreWeightBps
    ) external pure returns (bytes memory) {
        return abi.encode(kWad, horizonBlocks, tauWad, minHalf, maxHalf, coreWeightBps);
    }

    function computeTarget(PoolId, ProgramCtx calldata ctx, bytes calldata params)
        external
        pure
        returns (Target memory t, bool shouldUpdate)
    {
        (uint256 k, uint256 horizon, uint256 tau, int24 minHalf, int24 maxHalf, uint16 core) =
            abi.decode(params, (uint256, uint256, uint256, int24, int24, uint16));

        // half (ticks) = k * sigma * sqrt(horizon); sigma is WAD ticks/block
        uint256 halfWad =
            FixedPointMathLib.mulDiv(k, ctx.sigmaTicksWad, WAD) * FixedPointMathLib.sqrt(horizon * WAD) / 1e9;
        uint256 halfTicks = halfWad / WAD;
        int256 half =
            int256(halfTicks > uint256(uint24(type(int24).max)) ? uint256(uint24(type(int24).max)) : halfTicks);
        if (half < int256(minHalf)) half = int256(minHalf);
        if (half > int256(maxHalf)) half = int256(maxHalf);

        int24 spacing = ctx.tickSpacing;
        int24 lo = _floorToSpacing(int24(int256(ctx.valTick) - half), spacing);
        int24 hi = _ceilToSpacing(int24(int256(ctx.valTick) + half), spacing);
        int24 minT = TickMath.MIN_TICK / spacing * spacing;
        int24 maxT = TickMath.MAX_TICK / spacing * spacing;
        if (lo < minT) lo = minT;
        if (hi > maxT) hi = maxT;
        if (hi <= lo) hi = lo + spacing;
        t = Target({lower: lo, upper: hi, coreWeightBps: core});

        if (ctx.curLower >= ctx.curUpper) return (t, true);
        int256 curCenter = (int256(ctx.curLower) + int256(ctx.curUpper)) / 2;
        int256 curHalf = (int256(ctx.curUpper) - int256(ctx.curLower)) / 2;
        int256 dev = int256(ctx.tick) - curCenter;
        if (dev < 0) dev = -dev;
        shouldUpdate = uint256(dev) * WAD > tau * uint256(curHalf);
    }

    function _floorToSpacing(int24 tick, int24 spacing) internal pure returns (int24) {
        int24 c = tick / spacing;
        if (tick < 0 && tick % spacing != 0) c--;
        return c * spacing;
    }

    function _ceilToSpacing(int24 tick, int24 spacing) internal pure returns (int24) {
        int24 c = tick / spacing;
        if (tick > 0 && tick % spacing != 0) c++;
        return c * spacing;
    }
}
