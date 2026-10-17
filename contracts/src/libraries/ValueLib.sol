// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {SqrtPriceMath} from "@uniswap/v4-core/src/libraries/SqrtPriceMath.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {Fixed} from "./Fixed.sol";

/// @title Position amounts and quote valuation (PRD §7.2)
library ValueLib {
    /// @dev Token amounts of liquidity `L` in [lower, upper) at `sqrtP`; rounds down (what removal returns).
    function amountsDown(uint160 sqrtP, uint160 sqA, uint160 sqB, uint128 L)
        internal
        pure
        returns (uint256 a0, uint256 a1)
    {
        return _amounts(sqrtP, sqA, sqB, L, false);
    }

    /// @dev Same, rounded up (what minting charges).
    function amountsUp(uint160 sqrtP, uint160 sqA, uint160 sqB, uint128 L)
        internal
        pure
        returns (uint256 a0, uint256 a1)
    {
        return _amounts(sqrtP, sqA, sqB, L, true);
    }

    function _amounts(uint160 sqrtP, uint160 sqA, uint160 sqB, uint128 L, bool up)
        private
        pure
        returns (uint256 a0, uint256 a1)
    {
        if (L == 0) return (0, 0);
        if (sqrtP <= sqA) {
            a0 = SqrtPriceMath.getAmount0Delta(sqA, sqB, L, up);
        } else if (sqrtP < sqB) {
            a0 = SqrtPriceMath.getAmount0Delta(sqrtP, sqB, L, up);
            a1 = SqrtPriceMath.getAmount1Delta(sqA, sqrtP, L, up);
        } else {
            a1 = SqrtPriceMath.getAmount1Delta(sqA, sqB, L, up);
        }
    }

    function amountsDownTicks(uint160 sqrtP, int24 lower, int24 upper, uint128 L)
        internal
        pure
        returns (uint256 a0, uint256 a1)
    {
        return _amounts(sqrtP, TickMath.getSqrtPriceAtTick(lower), TickMath.getSqrtPriceAtTick(upper), L, false);
    }

    function amountsUpTicks(uint160 sqrtP, int24 lower, int24 upper, uint128 L)
        internal
        pure
        returns (uint256 a0, uint256 a1)
    {
        return _amounts(sqrtP, TickMath.getSqrtPriceAtTick(lower), TickMath.getSqrtPriceAtTick(upper), L, true);
    }

    /// @dev token0 -> token1 at price P = sqrtP^2 / 2^192.
    function token0ToToken1(uint256 x, uint160 sqrtP) internal pure returns (uint256) {
        return Fixed.mulDiv(Fixed.mulDiv(x, sqrtP, Fixed.Q96), sqrtP, Fixed.Q96);
    }

    /// @dev token1 -> token0.
    function token1ToToken0(uint256 y, uint160 sqrtP) internal pure returns (uint256) {
        return Fixed.mulDiv(Fixed.mulDiv(y, Fixed.Q96, sqrtP), Fixed.Q96, sqrtP);
    }

    /// @dev Value of (a0, a1) in quote units. quoteIs0 ? a0 + a1 / P : a1 + a0 * P.
    function toQuote(uint256 a0, uint256 a1, uint160 sqrtP, bool quoteIs0) internal pure returns (uint256) {
        return quoteIs0 ? a0 + token1ToToken0(a1, sqrtP) : a1 + token0ToToken1(a0, sqrtP);
    }

    /// @dev Value of liquidity `L` over [lower, upper) at `sqrtP`, in quote units.
    function legValue(int24 lower, int24 upper, uint128 L, uint160 sqrtP, bool quoteIs0)
        internal
        pure
        returns (uint256)
    {
        (uint256 a0, uint256 a1) = amountsDownTicks(sqrtP, lower, upper, L);
        return toQuote(a0, a1, sqrtP, quoteIs0);
    }
}
