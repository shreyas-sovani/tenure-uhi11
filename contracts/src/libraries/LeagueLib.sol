// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Fixed} from "./Fixed.sol";

/// @title League weights and turnover (PRD §7.15)
/// @dev `score = max(0, t) · (1 − maxDD)`. Non-default weights are capped, then the unfilled remainder
///      (including rounding) goes to DEFAULT, which may sit above the cap. A rebalance moves at most
///      `turnoverBps` of League NAV from overweight strategies to underweight ones.
library LeagueLib {
    struct Score {
        int256 tWad;
        uint32 maxDDBps;
    }

    /// @dev Weights in bps. Sum is 10_000. `defaultIndex` is the residual strategy.
    function targetWeights(Score[] memory scores, uint256 defaultIndex, uint16 capBps)
        internal
        pure
        returns (uint256[] memory w)
    {
        uint256 n = scores.length;
        w = new uint256[](n);
        if (n == 0) return w;
        if (defaultIndex >= n) defaultIndex = 0;
        if (capBps == 0) {
            w[defaultIndex] = Fixed.BPS;
            return w;
        }
        uint256 cap = capBps > Fixed.BPS ? Fixed.BPS : capBps;

        uint256[] memory score = new uint256[](n);
        uint256 sum;
        for (uint256 i; i < n; ++i) {
            if (scores[i].tWad <= 0) continue;
            uint256 dd = scores[i].maxDDBps >= Fixed.BPS ? Fixed.BPS : scores[i].maxDDBps;
            score[i] = Fixed.mulDiv(uint256(scores[i].tWad), Fixed.BPS - dd, Fixed.BPS);
            sum += score[i];
        }
        if (sum == 0) {
            w[defaultIndex] = Fixed.BPS;
            return w;
        }

        bool[] memory frozen = new bool[](n);
        uint256 remaining = Fixed.BPS;
        for (uint256 guard; guard < n; ++guard) {
            uint256 active = _active(score, frozen, defaultIndex);
            if (active == 0) break;
            uint256 hottest = type(uint256).max;
            uint256 hottestW;
            for (uint256 i; i < n; ++i) {
                if (frozen[i] || i == defaultIndex || score[i] == 0) continue;
                uint256 wi = Fixed.mulDiv(remaining, score[i], active);
                if (wi > cap && (hottest == type(uint256).max || wi > hottestW)) {
                    hottest = i;
                    hottestW = wi;
                }
            }
            if (hottest == type(uint256).max) break;
            w[hottest] = cap;
            frozen[hottest] = true;
            remaining -= cap;
        }

        uint256 last = defaultIndex;
        uint256 activeLeft;
        for (uint256 i; i < n; ++i) {
            if (frozen[i] || i == defaultIndex || score[i] == 0) continue;
            activeLeft += score[i];
            last = i;
        }
        uint256 spent;
        if (activeLeft > 0) {
            for (uint256 i; i < n; ++i) {
                if (frozen[i] || i == defaultIndex || score[i] == 0 || i == last) continue;
                uint256 wi = Fixed.mulDiv(remaining, score[i], activeLeft);
                if (wi > cap) wi = cap;
                w[i] = wi;
                spent += wi;
            }
            uint256 tail = remaining - spent;
            if (tail > cap) tail = cap;
            w[last] = tail;
            spent += tail;
        }
        if (spent > remaining) spent = remaining;
        w[defaultIndex] += remaining - spent;
    }

    /// @dev Current book, in bps. Dust sits on DEFAULT so the weights sum to 10_000. Empty book is 100% DEFAULT.
    function navWeights(uint256[] memory navs, uint256 defaultIndex) internal pure returns (uint256[] memory w) {
        uint256 n = navs.length;
        w = new uint256[](n);
        if (n == 0) return w;
        if (defaultIndex >= n) defaultIndex = 0;
        uint256 total;
        for (uint256 i; i < n; ++i) {
            total += navs[i];
        }
        if (total == 0) {
            w[defaultIndex] = Fixed.BPS;
            return w;
        }
        uint256 spent;
        for (uint256 i; i < n; ++i) {
            if (i == defaultIndex) continue;
            w[i] = Fixed.mulDiv(navs[i], Fixed.BPS, total);
            spent += w[i];
        }
        w[defaultIndex] = Fixed.BPS - spent;
    }

    /// @dev Quote NAV to take (`pay`) and to give (`recv`). Sums match, and the gross move is at most
    ///      `turnoverBps` of total NAV (or the whole gap, when that is smaller).
    function turnover(uint256[] memory navs, uint256[] memory targetBps, uint16 turnoverBps)
        internal
        pure
        returns (uint256[] memory pay, uint256[] memory recv)
    {
        uint256 n = navs.length;
        pay = new uint256[](n);
        recv = new uint256[](n);
        if (n == 0 || targetBps.length != n || turnoverBps == 0) return (pay, recv);

        uint256 total;
        for (uint256 i; i < n; ++i) {
            total += navs[i];
        }
        if (total == 0) return (pay, recv);

        uint256[] memory goal = new uint256[](n);
        uint256 assigned;
        uint256 dustAt;
        for (uint256 i; i < n; ++i) {
            goal[i] = Fixed.mulDiv(total, targetBps[i], Fixed.BPS);
            assigned += goal[i];
            if (targetBps[i] > targetBps[dustAt]) dustAt = i;
        }
        if (assigned < total) goal[dustAt] += total - assigned;

        uint256 gross;
        for (uint256 i; i < n; ++i) {
            if (navs[i] > goal[i]) {
                pay[i] = navs[i] - goal[i];
                gross += pay[i];
            } else if (goal[i] > navs[i]) {
                recv[i] = goal[i] - navs[i];
            }
        }
        uint256 budget = Fixed.mulDiv(total, turnoverBps, Fixed.BPS);
        if (gross == 0 || budget >= gross) return (pay, recv);

        uint256 paid;
        uint256 got;
        for (uint256 i; i < n; ++i) {
            pay[i] = Fixed.mulDiv(pay[i], budget, gross);
            recv[i] = Fixed.mulDiv(recv[i], budget, gross);
            paid += pay[i];
            got += recv[i];
        }
        _balance(pay, recv, paid, got);
    }

    function _active(uint256[] memory score, bool[] memory frozen, uint256 defaultIndex)
        private
        pure
        returns (uint256 s)
    {
        for (uint256 i; i < score.length; ++i) {
            if (frozen[i] || i == defaultIndex) continue;
            s += score[i];
        }
    }

    /// @dev Rounding can leave `pay` and `recv` a wei apart. Fold the difference into the largest leg, then net.
    function _balance(uint256[] memory pay, uint256[] memory recv, uint256 paid, uint256 got) private pure {
        uint256 sink;
        for (uint256 i = 1; i < recv.length; ++i) {
            if (recv[i] > recv[sink]) sink = i;
        }
        if (paid > got) recv[sink] += paid - got;
        else if (got > paid && recv[sink] >= got - paid) recv[sink] -= got - paid;
        for (uint256 i; i < pay.length; ++i) {
            if (pay[i] == 0 || recv[i] == 0) continue;
            if (pay[i] >= recv[i]) {
                pay[i] -= recv[i];
                recv[i] = 0;
            } else {
                recv[i] -= pay[i];
                pay[i] = 0;
            }
        }
    }
}
