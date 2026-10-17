// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {Pool} from "@uniswap/v4-core/src/libraries/Pool.sol";
import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
import {Leg, Target} from "../interfaces/ITenureTypes.sol";
import {ValueLib} from "./ValueLib.sol";
import {Fixed} from "./Fixed.sol";

/// @title Swap-free reshape of an inventory into <= 3 legs (PRD §7.10)
/// @dev Liquidity is rounded down, consumed amounts are rounded up (what PoolManager charges) and clamped to the
///      inventory. Zero-liquidity legs are omitted. Leg order: core, upper wing (kind 2), lower wing (kind 1).
library ReshapeLib {
    uint8 internal constant CORE = 0;
    uint8 internal constant LOWER_WING = 1;
    uint8 internal constant UPPER_WING = 2;

    function floorToSpacing(int24 tick, int24 spacing) internal pure returns (int24) {
        int24 c = tick / spacing;
        if (tick < 0 && tick % spacing != 0) c--;
        return c * spacing;
    }

    function ceilToSpacing(int24 tick, int24 spacing) internal pure returns (int24) {
        int24 c = tick / spacing;
        if (tick > 0 && tick % spacing != 0) c++;
        return c * spacing;
    }

    /// @notice `compute` with the price derived from the tick (price exactly at the tick boundary).
    function compute(uint256 b0, uint256 b1, Target memory t, int24 tick, int24 spacing)
        internal
        pure
        returns (Leg[3] memory legs, uint8 n, uint256 idle0, uint256 idle1)
    {
        return computeAt(b0, b1, t, TickMath.getSqrtPriceAtTick(tick), tick, spacing);
    }

    function computeAt(uint256 b0, uint256 b1, Target memory t, uint160 sqrtP, int24 tick, int24 spacing)
        internal
        pure
        returns (Leg[3] memory legs, uint8 n, uint256 idle0, uint256 idle1)
    {
        uint160 sqA = TickMath.getSqrtPriceAtTick(t.lower);
        uint160 sqB = TickMath.getSqrtPriceAtTick(t.upper);
        uint128 maxL = Pool.tickSpacingToMaxLiquidityPerTick(spacing);

        if (tick < t.lower) {
            uint128 L = _liq0(sqA, sqB, b0, maxL);
            if (L > 0) {
                legs[0] = Leg(t.lower, t.upper, L, UPPER_WING);
                n = 1;
            }
            (uint256 u0,) = ValueLib.amountsUp(sqrtP, sqA, sqB, L);
            return (legs, n, b0 - Fixed.min(u0, b0), b1);
        }
        if (tick >= t.upper) {
            uint128 L = _liq1(sqA, sqB, b1, maxL);
            if (L > 0) {
                legs[0] = Leg(t.lower, t.upper, L, LOWER_WING);
                n = 1;
            }
            (, uint256 u1) = ValueLib.amountsUp(sqrtP, sqA, sqB, L);
            return (legs, n, b0, b1 - Fixed.min(u1, b1));
        }

        int24 tf = floorToSpacing(tick, spacing);
        int24 tcu = tf + spacing;
        uint160 sqTf = TickMath.getSqrtPriceAtTick(tf);
        uint160 sqTcu = TickMath.getSqrtPriceAtTick(tcu);

        uint128 lCore;
        {
            uint128 l0max = _liq0(sqrtP, sqTcu, b0, maxL);
            uint128 l1max = sqrtP > sqTf ? _liq1(sqTf, sqrtP, b1, maxL) : type(uint128).max;
            lCore = uint128((uint256(l0max < l1max ? l0max : l1max) * t.coreWeightBps) / Fixed.BPS);
        }
        {
            (uint256 c0, uint256 c1) = ValueLib.amountsUp(sqrtP, sqTf, sqTcu, lCore);
            idle0 = b0 - Fixed.min(c0, b0);
            idle1 = b1 - Fixed.min(c1, b1);
        }
        if (lCore > 0) legs[n++] = Leg(tf, tcu, lCore, CORE);

        if (tcu < t.upper && idle0 > 0) {
            uint128 L = _liq0(sqTcu, sqB, idle0, maxL);
            if (L > 0) {
                (uint256 u0,) = ValueLib.amountsUp(sqrtP, sqTcu, sqB, L);
                legs[n++] = Leg(tcu, t.upper, L, UPPER_WING);
                idle0 = idle0 > u0 ? idle0 - u0 : 0;
            }
        }
        if (t.lower < tf && idle1 > 0) {
            uint128 L = _liq1(sqA, sqTf, idle1, maxL);
            if (L > 0) {
                (, uint256 u1) = ValueLib.amountsUp(sqrtP, sqA, sqTf, L);
                legs[n++] = Leg(t.lower, tf, L, LOWER_WING);
                idle1 = idle1 > u1 ? idle1 - u1 : 0;
            }
        }
    }

    /// @dev LiquidityAmounts.getLiquidityForAmount0, saturating at `maxL` (the pool's max liquidity per tick) so an
    ///      oversized inventory leaves the remainder idle instead of reverting.
    function _liq0(uint160 a, uint160 b, uint256 amt, uint128 maxL) private pure returns (uint128) {
        if (amt == 0) return 0;
        if (a > b) (a, b) = (b, a);
        uint256 intermediate = FullMath.mulDiv(a, b, Fixed.Q96);
        uint256 L = FullMath.mulDiv(amt, intermediate, b - a);
        return L > maxL ? maxL : uint128(L);
    }

    /// @dev LiquidityAmounts.getLiquidityForAmount1 (saturating).
    function _liq1(uint160 a, uint160 b, uint256 amt, uint128 maxL) private pure returns (uint128) {
        if (amt == 0) return 0;
        if (a > b) (a, b) = (b, a);
        uint256 L = FullMath.mulDiv(amt, Fixed.Q96, b - a);
        return L > maxL ? maxL : uint128(L);
    }
}
