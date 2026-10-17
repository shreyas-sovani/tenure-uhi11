// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Fixed} from "./Fixed.sol";

/// @title Realized volatility (PRD §7.12)
/// @notice EWMA of squared changes between consecutive block-open ticks. `λ = 0.97` WAD.
///         `ewma' = λ·ewma/WAD + (WAD−λ)·d²`, with `d` an unscaled tick delta and `ewma` in ticks²·WAD.
///         `σ = floor(sqrt(ewma·WAD))` (ticks per observed block, WAD-scaled).
library VolLib {
    uint256 internal constant LAMBDA = 0.97e18;
    uint256 internal constant ONE_MINUS_LAMBDA = 0.03e18;

    function step(uint128 ewmaVar, int256 d) internal pure returns (uint128) {
        uint256 d2 = uint256(d * d);
        return uint128((LAMBDA * uint256(ewmaVar)) / Fixed.WAD + ONE_MINUS_LAMBDA * d2);
    }

    function sigma(uint128 ewmaVar) internal pure returns (uint128) {
        return uint128(Fixed.sqrtWad(uint256(ewmaVar)));
    }
}
