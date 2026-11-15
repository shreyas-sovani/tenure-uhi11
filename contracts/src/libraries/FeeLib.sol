// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Fixed} from "./Fixed.sol";

/// @title Alpha-only performance fee with a high-water mark on the relative index R (PRD §7.8)
library FeeLib {
    struct Result {
        bool crystallized;
        uint256 feeShares;
        uint256 managerShares;
        uint256 curatorShares;
        uint256 totalShares;
        uint256 R;
        uint256 hwmR;
        uint256 peakR;
    }

    function crystallize(
        uint256 totalShares,
        uint256 R,
        uint256 hwmR,
        uint256 peakR,
        uint16 perfFeeBps,
        uint16 curatorCutBps
    ) internal pure returns (Result memory r) {
        r.totalShares = totalShares;
        r.R = R;
        r.hwmR = hwmR;
        r.peakR = peakR;
        if (R <= hwmR) return r;
        uint256 outperf = Fixed.mulDiv(R - hwmR, Fixed.WAD, R);
        uint256 feeShares = Fixed.mulDiv(Fixed.mulDiv(totalShares, outperf, Fixed.WAD), perfFeeBps, Fixed.BPS);
        r.feeShares = feeShares;
        r.crystallized = feeShares > 0;
        r.curatorShares = (feeShares * curatorCutBps) / Fixed.BPS;
        r.managerShares = feeShares - r.curatorShares;
        r.totalShares = totalShares + feeShares;
        r.R = Fixed.mulDiv(R, totalShares, r.totalShares);
        r.hwmR = r.R;
        if (r.R > peakR) r.peakR = r.R;
    }
}
