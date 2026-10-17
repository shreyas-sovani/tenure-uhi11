// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Stats} from "../interfaces/ITenureTypes.sol";
import {Fixed} from "./Fixed.sol";

/// @title Observation statistics (PRD §7.6): alpha, relative index, drawdown, evidence score, consistency
library ScoringLib {
    uint256 internal constant WAD = 1e18;
    uint256 internal constant EPS = 1e6; // 1e-12 * WAD

    /// @dev Resets stage statistics.
    function reset(Stats storage st, uint256 s0, uint256 b0) internal {
        st.n = 0;
        st.nPos = 0;
        st.sumA = 0;
        st.sumA2 = 0;
        st.R = WAD;
        st.peakR = WAD;
        st.maxDDBps = 0;
        st.s0 = s0;
        st.b0 = b0;
        st.windowStart = 0;
        st.winSumA = 0;
        st.winSumA2 = 0;
    }

    /// @dev Applies one observation. Returns (alpha, t, ddBps).
    function observe(Stats storage st, uint256 sPrev, uint256 sNow, uint256 bPrev, uint256 bNow)
        internal
        returns (int256 alpha, int256 t, uint32 ddBps)
    {
        uint256 ratioS = Fixed.mulDiv(sNow, WAD, sPrev);
        uint256 ratioB = Fixed.mulDiv(bNow, WAD, bPrev); // WAD + rB
        int256 rS = int256(ratioS) - int256(WAD);
        int256 rB = int256(ratioB) - int256(WAD);
        alpha = rS - rB;

        uint32 n = st.n + 1;
        st.n = n;
        st.sumA += alpha;
        st.sumA2 += (alpha * alpha) / int256(WAD);
        if (alpha > 0) st.nPos += 1;

        uint256 R = ratioB == 0 ? st.R : Fixed.mulDiv(st.R, ratioS, ratioB);
        st.R = R;
        uint256 peak = st.peakR;
        if (R > peak) {
            peak = R;
            st.peakR = R;
        }
        ddBps = uint32(((peak - R) * Fixed.BPS) / peak);
        if (ddBps > st.maxDDBps) st.maxDDBps = ddBps;

        t = evidence(st.sumA, st.sumA2, n);
    }

    /// @dev t = mean * sqrt(n) / std (WAD); 0 for n < 3.
    function evidence(int256 sumA, int256 sumA2, uint256 n) internal pure returns (int256) {
        if (n < 3) return 0;
        int256 mean = sumA / int256(n);
        int256 variance = sumA2 / int256(n) - (mean * mean) / int256(WAD);
        uint256 v = variance > int256(EPS) ? uint256(variance) : EPS;
        uint256 std = Fixed.sqrtWad(v);
        uint256 sqrtN = Fixed.sqrtWad(n * WAD); // sqrt(n) * WAD
        return (mean * int256(sqrtN)) / int256(std);
    }

    function consistencyBps(uint32 nPos, uint32 n) internal pure returns (uint16) {
        if (n == 0) return 0;
        return uint16((uint256(nPos) * Fixed.BPS) / n);
    }

    /// @dev Pushes `alpha` into the sliding window of size `w` (ring in `ring`), maintaining windowed sums.
    function pushWindow(Stats storage st, mapping(uint256 => int256) storage ring, uint32 w, int256 alpha) internal {
        if (w == 0) return;
        uint32 idx = (st.n - 1) % w; // st.n already incremented
        if (st.n > w) {
            int256 old = ring[idx];
            st.winSumA -= old;
            st.winSumA2 -= (old * old) / int256(WAD);
        }
        ring[idx] = alpha;
        st.winSumA += alpha;
        st.winSumA2 += (alpha * alpha) / int256(WAD);
    }

    function windowEvidence(Stats storage st, uint32 w) internal view returns (int256) {
        uint256 m = st.n < w ? st.n : w;
        return evidence(st.winSumA, st.winSumA2, m);
    }
}
