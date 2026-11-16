// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {TenureModule} from "./TenureModule.sol";
import {PoolConfig, Strategy, Observation, LadderProgress, Stage} from "../interfaces/ITenureTypes.sol";
import {PriceMemoryLib} from "../libraries/PriceMemoryLib.sol";
import {BenchmarkLib} from "../libraries/BenchmarkLib.sol";
import {ScoringLib} from "../libraries/ScoringLib.sol";
import {LadderLib} from "../libraries/LadderLib.sol";
import {Fixed} from "../libraries/Fixed.sol";

/// @title View module: read-only accessors (heavy ABI encoding kept out of the hook)
contract ViewModule is TenureModule {
    using StateLibrary for IPoolManager;

    constructor(IPoolManager pm, address program) TenureModule(pm, program) {}

    function _execute(Action, address, bytes calldata) internal pure override returns (bytes memory) {
        revert UnknownAction();
    }

    function nextStrategyId() external view onlyDelegated returns (uint256) {
        return _nextStrategyId;
    }

    function getPoolIds() external view onlyDelegated returns (bytes32[] memory) {
        return poolIdList;
    }

    function getPoolStrategies(bytes32 poolId) external view onlyDelegated returns (uint256[] memory) {
        return poolStrategyIds[poolId];
    }

    function getPool(bytes32 poolId) external view onlyDelegated returns (PoolConfig memory) {
        return _poolOf(poolId);
    }

    /// @return reserve quote-token units still available to pay keepers
    /// @return cap maximum quote-token units of one direct settle or roll
    function getBounty(bytes32 poolId) external view onlyDelegated returns (uint256 reserve, uint256 cap) {
        _poolOf(poolId);
        return (bountyReserve[poolId], bountyCap[poolId]);
    }

    function getStrategy(uint256 id) external view onlyDelegated returns (Strategy memory) {
        return _strategy(id);
    }

    function getValuation(bytes32 poolId) external view onlyDelegated returns (int24 valTick, uint160 sqrtPriceVal) {
        _poolOf(poolId);
        (valTick, sqrtPriceVal) = _valWithCurrent(poolId);
    }

    function getVolatility(bytes32 poolId) external view onlyDelegated returns (uint128) {
        _poolOf(poolId);
        return PriceMemoryLib.sigmaWad(headers[poolId]);
    }

    /// @return nav strategy NAV (quote units, incl. unaccrued fees) at the valuation price
    /// @return navPerShare per-share value S (WAD)
    /// @return benchNav benchmark NAV at the valuation price (0 before the first checkpoint)
    /// @return hodlNav HODL NAV of the benchmark's starting inventory
    function getStrategyNAV(uint256 id)
        external
        view
        onlyDelegated
        returns (uint256 nav, uint256 navPerShare, uint256 benchNav, uint256 hodlNav)
    {
        Strategy storage s = _strategy(id);
        (, uint160 sqrtVal) = _valWithCurrent(s.pool);
        (nav, navPerShare) = _navAndPerShare(id, s, sqrtVal);
        (benchNav, hodlNav) = _benchNavView(id, s, sqrtVal);
    }

    /// @dev Cumulative shadow fees stored at accrue. Raw is the unscaled delta; adjusted is what idle received.
    function getShadowFees(uint256 id)
        external
        view
        onlyDelegated
        returns (uint256 raw0, uint256 raw1, uint256 adj0, uint256 adj1)
    {
        _strategy(id);
        ShadowFeeTotals storage t = shadowFees[id];
        return (t.raw0, t.raw1, t.adj0, t.adj1);
    }

    function _navAndPerShare(uint256 id, Strategy storage s, uint160 sqrtVal)
        internal
        view
        returns (uint256 nav, uint256 navPerShare)
    {
        nav = _nav(id, s, pools[s.pool], sqrtVal, true);
        if (s.totalShares != 0 || s.stage == Stage.Shadow) navPerShare = _perShare(s, nav);
    }

    function _benchNavView(uint256 id, Strategy storage s, uint160 sqrtVal)
        internal
        view
        returns (uint256 benchNav, uint256 hodlNav)
    {
        uint128 lB = uint128(s.cp.lB);
        if (lB == 0) return (0, 0);
        BenchExt memory b = bench[id];
        (uint256 g0, uint256 g1) = manager.getFeeGrowthGlobals(PoolId.wrap(s.pool));
        uint256 f0 = s.cp.bFees0 + BenchmarkLib.feeDelta(lB, g0, s.cp.fgg0);
        uint256 f1 = s.cp.bFees1 + BenchmarkLib.feeDelta(lB, g1, s.cp.fgg1);
        return BenchmarkLib.nav(lB, b.lower, b.upper, f0, f1, sqrtVal, b.xB, b.yB, pools[s.pool].quoteIsCurrency0);
    }

    function sharesOf(uint256 id, address holder) external view onlyDelegated returns (uint256) {
        return shares[id][holder];
    }

    function isFastTracked(uint256 id) external view onlyDelegated returns (bool) {
        return fastTracked[id];
    }

    function historyLength(uint256 id) external view onlyDelegated returns (uint256) {
        return historyCount[id];
    }

    /// @dev Logical window [from, from+n) clamped to the retained ring (last HISTORY observations) and the length.
    function getHistory(uint256 id, uint256 from, uint256 n)
        external
        view
        onlyDelegated
        returns (Observation[] memory out)
    {
        uint256 len = historyCount[id];
        uint256 lo = len > HISTORY ? len - HISTORY : 0;
        if (from < lo) from = lo;
        if (from >= len) return new Observation[](0);
        uint256 end = from + n;
        if (end > len) end = len;
        out = new Observation[](end - from);
        for (uint256 i = from; i < end; ++i) {
            out[i - from] = history[id][i % HISTORY];
        }
    }

    /// @dev Ladder readout. `settle` applies the transitions; this reports the current numbers.
    function getLadderProgress(uint256 id) external view onlyDelegated returns (LadderProgress memory out) {
        out = _progress(id);
    }

    function _progress(uint256 id) private view returns (LadderProgress memory out) {
        if (id == type(uint256).max) return _progress(id);
        Strategy storage s = _strategy(id);
        out.stage = s.stage;
        out.n = s.stats.n;
        out.t = ScoringLib.evidence(s.stats.sumA, s.stats.sumA2, s.stats.n);
        out.maxDDBps = s.stats.maxDDBps;
        out.consBps = ScoringLib.consistencyBps(s.stats.nPos, s.stats.n);
        out.unbondAt = s.unbondAt;
        _progressLimits(out, s);
    }

    function _progressLimits(LadderProgress memory out, Strategy storage s) private view {
        if (s.cp.epoch == type(uint32).max && s.cp.ts == type(uint64).max) _progressLimits(out, s);
        PoolConfig storage p = pools[s.pool];
        out.nMax = p.ladder.nMax;
        out.tWindow = ScoringLib.windowEvidence(s.stats, p.ladder.wKill);
        out.killDDBps = p.ladder.dKill;
        out.slashDDBps = p.ladder.dSlash;
        out.bondRequired = p.ladder.bMin;
        if (s.stage == Stage.Shadow) {
            out.nRequired = p.ladder.n1;
            out.tRequired = LadderLib.deflatedT1(p.ladder.t1, p.ladder.kDeflate, shadowsByManager[s.pool][s.manager]);
            out.ddLimitBps = p.ladder.d1;
            out.consRequiredBps = p.ladder.c1;
            out.eligible = out.n >= p.ladder.n1 && out.t >= out.tRequired && out.maxDDBps <= p.ladder.d1
                && out.consBps >= p.ladder.c1;
        } else if (s.stage == Stage.Seeded) {
            out.nRequired = p.ladder.n2;
            out.tRequired = p.ladder.t2;
            out.ddLimitBps = p.ladder.d2;
            out.eligible = out.n >= p.ladder.n2 && out.t >= p.ladder.t2 && out.maxDDBps <= p.ladder.d2;
        } else if (s.stage == Stage.Funded) {
            out.nRequired = p.ladder.wKill;
            out.tRequired = p.ladder.tKill;
            out.ddLimitBps = p.ladder.dKill;
        }
    }
}
