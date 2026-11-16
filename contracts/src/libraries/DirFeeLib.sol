// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {ValueLib} from "./ValueLib.sol";

/// @title Inventory-aware directional LP fee (PRD §7.11)
/// @notice Quote conversion and the fee word. The pool scan that feeds `skew` lives on `TenureBase` and is not
///         called from `beforeSwap`. No function here is part of the external ABI.
library DirFeeLib {
    uint256 internal constant WAD = 1e18;
    uint256 internal constant BPS = 10_000;

    /// @dev Quote value of each leg at `sqrtP`. The quote currency is already in quote units.
    ///      `quoteIsCurrency0`: v0 = a0, v1 = token1 → token0. Otherwise v1 = a1, v0 = token0 → token1.
    function quoteHoldings(uint256 a0, uint256 a1, uint160 sqrtP, bool quoteIsCurrency0)
        internal
        pure
        returns (uint256 v0, uint256 v1)
    {
        if (quoteIsCurrency0) {
            v0 = a0;
            v1 = ValueLib.token1ToToken0(a1, sqrtP);
        } else {
            v1 = a1;
            v0 = ValueLib.token0ToToken1(a0, sqrtP);
        }
    }

    /// @dev `sum(v0 − v1) / sum(NAV)` in WAD. Empty NAV is 0. Clamped to [−1e18, 1e18].
    function skewWad(int256 sumDiff, uint256 sumNav) internal pure returns (int256 s) {
        if (sumNav == 0) return 0;
        s = sumDiff * int256(WAD) / int256(sumNav);
        if (s > int256(WAD)) return int256(WAD);
        if (s < -int256(WAD)) return -int256(WAD);
    }

    /// @dev LP fee word for `beforeSwap`. `dirFeeMaxBps == 0` returns 0 with no override flag, so the stored
    ///      dynamic fee is unchanged. Otherwise `OVERRIDE_FEE_FLAG | fee`, including when `skew` is 0 (fee = base).
    ///      `zeroForOne` (pool gains token0): factor = 1e18 + skew * dirFeeMaxBps / 10000. The other direction
    ///      subtracts that product. A negative factor is fee 0. The fee is clamped to [0, min(2 * base, MAX_LP_FEE)].
    function overrideFee(uint24 baseFee, uint16 dirFeeMaxBps, int256 skew, bool zeroForOne)
        internal
        pure
        returns (uint24)
    {
        if (dirFeeMaxBps == 0) return 0;
        int256 product = skew * int256(uint256(dirFeeMaxBps)) / int256(BPS);
        int256 factor = int256(WAD) + (zeroForOne ? product : -product);
        uint256 fee;
        if (factor > 0) {
            fee = uint256(factor) * baseFee / WAD;
            uint256 cap = uint256(baseFee) * 2;
            if (cap > LPFeeLibrary.MAX_LP_FEE) cap = LPFeeLibrary.MAX_LP_FEE;
            if (fee > cap) fee = cap;
        }
        return uint24(fee) | LPFeeLibrary.OVERRIDE_FEE_FLAG;
    }
}
