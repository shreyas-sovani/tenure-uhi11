// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {LiquidityAmounts} from "v4-periphery/src/libraries/LiquidityAmounts.sol";
import {BenchmarkType} from "../interfaces/ITenureTypes.sol";
import {ValueLib} from "./ValueLib.sol";
import {ReshapeLib} from "./ReshapeLib.sol";
import {Fixed} from "./Fixed.sol";

/// @title Passive benchmark (PRD §7.5): virtual full-range (or band) LP with the strategy's starting NAV
library BenchmarkLib {
    struct Init {
        uint256 xB;
        uint256 yB;
        uint128 liquidity;
        int24 lower;
        int24 upper;
    }

    function range(BenchmarkType typ, int24 bandWidth, int24 valTick, int24 spacing)
        internal
        pure
        returns (int24 lower, int24 upper)
    {
        int24 minU = TickMath.MIN_TICK / spacing * spacing;
        int24 maxU = TickMath.MAX_TICK / spacing * spacing;
        if (typ == BenchmarkType.FullRange) return (minU, maxU);
        int256 lo = int256(ReshapeLib.floorToSpacing(_clampTick(int256(valTick) - bandWidth), spacing));
        int256 hi = int256(ReshapeLib.ceilToSpacing(_clampTick(int256(valTick) + bandWidth), spacing));
        lower = int24(lo < int256(minU) ? int256(minU) : lo);
        upper = int24(hi > int256(maxU) ? int256(maxU) : hi);
    }

    function _clampTick(int256 t) private pure returns (int24) {
        if (t < TickMath.MIN_TICK) return TickMath.MIN_TICK;
        if (t > TickMath.MAX_TICK) return TickMath.MAX_TICK;
        return int24(t);
    }

    /// @dev Splits `navB0` 50/50 by value at `sqrtPriceVal` and derives the benchmark liquidity.
    function init(
        uint256 navB0,
        int24 valTick,
        uint160 sqrtPriceVal,
        int24 spacing,
        BenchmarkType typ,
        int24 bandWidth,
        bool quoteIs0
    ) internal pure returns (Init memory r) {
        uint256 half = navB0 / 2;
        if (quoteIs0) {
            r.xB = half;
            r.yB = ValueLib.token0ToToken1(half, sqrtPriceVal);
        } else {
            r.yB = half;
            r.xB = ValueLib.token1ToToken0(half, sqrtPriceVal);
        }
        (r.lower, r.upper) = range(typ, bandWidth, valTick, spacing);
        r.liquidity = LiquidityAmounts.getLiquidityForAmounts(
            sqrtPriceVal, TickMath.getSqrtPriceAtTick(r.lower), TickMath.getSqrtPriceAtTick(r.upper), r.xB, r.yB
        );
    }

    /// @dev navB = value(legs at sqrtPriceVal) + bFees_q + bFees_notq * P ; hodl = value(xB, yB).
    function nav(
        uint128 liquidity,
        int24 lower,
        int24 upper,
        uint256 bFees0,
        uint256 bFees1,
        uint160 sqrtPriceVal,
        uint256 xB,
        uint256 yB,
        bool quoteIs0
    ) internal pure returns (uint256 navB, uint256 hodl) {
        navB = ValueLib.legValue(lower, upper, liquidity, sqrtPriceVal, quoteIs0)
            + ValueLib.toQuote(bFees0, bFees1, sqrtPriceVal, quoteIs0);
        hodl = ValueLib.toQuote(xB, yB, sqrtPriceVal, quoteIs0);
    }

    /// @dev L * (fgNow - fgCp mod 2^256) / 2^128.
    function feeDelta(uint128 liquidity, uint256 fgNow, uint256 fgCp) internal pure returns (uint256) {
        uint256 d;
        unchecked {
            d = fgNow - fgCp;
        }
        return Fixed.mulDiv(liquidity, d, Fixed.Q128);
    }
}
