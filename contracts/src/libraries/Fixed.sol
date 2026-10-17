// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {FixedPointMathLib} from "solady/utils/FixedPointMathLib.sol";

/// @title Fixed-point helpers (WAD / Q96 / Q128, sqrt, floor log2)
library Fixed {
    uint256 internal constant WAD = 1e18;
    uint256 internal constant BPS = 1e4;
    uint256 internal constant Q96 = 1 << 96;
    uint256 internal constant Q128 = 1 << 128;

    /// @dev floor(sqrt(x * WAD)); input and output WAD-scaled.
    function sqrtWad(uint256 x) internal pure returns (uint256) {
        return FixedPointMathLib.sqrt(x * WAD);
    }

    /// @dev floor(log2(n)) as an integer (bit length minus one); 0 for n <= 1.
    function floorLog2(uint256 n) internal pure returns (uint256) {
        if (n <= 1) return 0;
        return FixedPointMathLib.log2(n);
    }

    function mulDiv(uint256 a, uint256 b, uint256 c) internal pure returns (uint256) {
        return FixedPointMathLib.mulDiv(a, b, c);
    }

    function mulDivUp(uint256 a, uint256 b, uint256 c) internal pure returns (uint256) {
        return FixedPointMathLib.mulDivUp(a, b, c);
    }

    function min(uint256 a, uint256 b) internal pure returns (uint256) {
        return a < b ? a : b;
    }

    function max(uint256 a, uint256 b) internal pure returns (uint256) {
        return a > b ? a : b;
    }

    /// @dev Round-half-up division by a positive n for signed values: floor((2x + n) / (2n)).
    function divRoundHalfUp(int256 x, int256 n) internal pure returns (int256) {
        int256 num = 2 * x + n;
        int256 den = 2 * n;
        int256 q = num / den;
        if (num % den != 0 && num < 0) q -= 1;
        return q;
    }
}
