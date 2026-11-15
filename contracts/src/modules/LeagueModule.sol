// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {EngineClient} from "./EngineClient.sol";
import {Stage, Strategy, PoolConfig, LeagueView} from "../interfaces/ITenureTypes.sol";
import {LeagueLib} from "../libraries/LeagueLib.sol";
import {ScoringLib} from "../libraries/ScoringLib.sol";
import {ValueLib} from "../libraries/ValueLib.sol";
import {Fixed} from "../libraries/Fixed.sol";

/// @title League module: index shares, deposits, withdrawals, epoch rebalance, and switch (PRD §7.15)
/// @dev The League's strategy shares sit on `address(this)` (the hook, under delegatecall). `switchStrategy` and
///      rebalance move inventory with withdraw + deposit, never a swap.
contract LeagueModule is EngineClient {
    constructor(IPoolManager pm, address program, address engine) EngineClient(pm, program, engine) {}

    function _execute(Action a, address who, bytes calldata args) internal override returns (bytes memory) {
        if (a == Action.Switch) return _cbSwitch(who, args);
        if (a == Action.DepositLeague) return _cbDeposit(who, args);
        if (a == Action.WithdrawLeague) return _cbWithdraw(who, args);
        if (a == Action.RebalanceLeague) return _cbRebalance(args);
        revert UnknownAction();
    }

    function depositLeague(bytes32 poolId, uint256 amt0, uint256 amt1, uint256 minShares)
        external
        onlyDelegated
        returns (uint256 sharesOut)
    {
        PoolConfig storage p = _poolOf(poolId);
        if (p.depositsPaused) revert DepositsPausedError();
        if (amt0 == 0 && amt1 == 0) revert ZeroAmount();
        sharesOut =
            abi.decode(_unlockAction(Action.DepositLeague, abi.encode(poolId, amt0, amt1, minShares)), (uint256));
    }

    function withdrawLeague(bytes32 poolId, uint256 sh, uint256 min0, uint256 min1)
        external
        onlyDelegated
        returns (uint256 a0, uint256 a1)
    {
        _poolOf(poolId);
        (a0, a1) =
            abi.decode(_unlockAction(Action.WithdrawLeague, abi.encode(poolId, sh, min0, min1)), (uint256, uint256));
    }

    /// @dev Permissionless. At most once per pool epoch, and only once every Funded strategy is settled.
    function rebalanceLeague(bytes32 poolId) external onlyDelegated {
        _poolOf(poolId);
        _unlockAction(Action.RebalanceLeague, abi.encode(poolId));
    }

    function previewDepositLeague(bytes32 poolId, uint256 amt0, uint256 amt1)
        external
        view
        onlyDelegated
        returns (uint256)
    {
        PoolConfig storage p = _poolOf(poolId);
        uint256 nav = _sumNav(poolId, p);
        (uint160 sqrtP,) = _spot(poolId);
        (, uint160 sqrtVal) = _valWithCurrent(poolId);
        uint256 q = Fixed.min(
            ValueLib.toQuote(amt0, amt1, sqrtVal, p.quoteIsCurrency0),
            ValueLib.toQuote(amt0, amt1, sqrtP, p.quoteIsCurrency0)
        );
        League storage L = leagues[poolId];
        if (L.totalShares == 0) {
            uint256 boot = q * SHARE_SCALE;
            return boot > DEAD_SHARES ? boot - DEAD_SHARES : 0;
        }
        if (nav == 0) return 0;
        return Fixed.mulDiv(q, L.totalShares, nav);
    }

    function leagueSharesOf(bytes32 poolId, address holder) external view onlyDelegated returns (uint256) {
        _poolOf(poolId);
        return leagues[poolId].shares[holder];
    }

    function getLeague(bytes32 poolId) external view onlyDelegated returns (LeagueView memory v) {
        PoolConfig storage p = _poolOf(poolId);
        uint256[] memory ids = _leagueIds(poolId, p);
        uint256 n = ids.length;
        v.ids = ids;
        v.holdings = new uint256[](n);
        uint256[] memory navs = new uint256[](n);
        for (uint256 i; i < n; ++i) {
            v.holdings[i] = shares[ids[i]][address(this)];
            navs[i] = _component(ids[i], p);
            v.nav += navs[i];
        }
        v.weightsBps = n == 0 ? new uint256[](0) : LeagueLib.navWeights(navs, 0);
        v.totalShares = leagues[poolId].totalShares;
        if (leagues[poolId].rebalanced) v.lastRebalanceEpoch = leagues[poolId].lastEpoch;
    }

    /// @dev Pro-rata move inside one unlock. Tokens stay as a PoolManager delta plus idle bookkeeping; nothing is
    ///      pulled or taken, and nothing is swapped. The source may be Seeded, Funded, or Frozen. The destination
    ///      must be Funded, on the same pool, and must pass its gate.
    function switchStrategy(uint256 fromId, uint256 toId, uint256 shares, uint256 minSharesOut)
        external
        onlyDelegated
        returns (uint256 sharesOut)
    {
        sharesOut = abi.decode(_unlockAction(Action.Switch, abi.encode(fromId, toId, shares, minSharesOut)), (uint256));
    }

    /// @dev Quote only. Uses spot and the current valuation, the same inputs as `previewDeposit`. Does not check
    ///      the gate. An empty quote (no shares, no supply, or nothing out) returns 0.
    function previewSwitch(uint256 fromId, uint256 toId, uint256 shares) external view onlyDelegated returns (uint256) {
        if (shares == 0) return 0;
        Strategy storage src = strategies[fromId];
        Strategy storage dst = strategies[toId];
        if (src.totalShares == 0 || dst.totalShares == 0) return 0;
        (uint256 a0, uint256 a1) = _previewWithdraw(fromId, src, shares);
        if (a0 == 0 && a1 == 0) return 0;
        Px memory px;
        (px.sqrtP,) = _spot(dst.pool);
        (, px.sqrtVal) = _valWithCurrent(dst.pool);
        return _quoteShares(toId, dst, pools[dst.pool], a0, a1, px);
    }

    // ------------------------------------------------------------------ callbacks
    function _cbDeposit(address who, bytes calldata args) internal returns (bytes memory) {
        (bytes32 poolId, uint256 a0, uint256 a1, uint256 minShares) =
            abi.decode(args, (bytes32, uint256, uint256, uint256));
        PoolConfig storage p = pools[poolId];
        if (p.depositsPaused) revert DepositsPausedError();
        if (a0 == 0 && a1 == 0) revert ZeroAmount();
        _observe(poolId);
        uint256[] memory ids = _leagueIds(poolId, p);
        uint256 navBefore = _sumIds(ids, p);
        _pull(p.key.currency0, who, a0);
        _pull(p.key.currency1, who, a1);
        _allocate(ids, p, navBefore, a0, a1);
        uint256 sh = _mint(poolId, who, navBefore, _sumIds(ids, p));
        if (sh < minShares) revert SlippageShares(sh, minShares);
        _flush(p);
        emit LeagueDeposit(poolId, who, a0, a1, sh);
        return abi.encode(sh);
    }

    function _cbWithdraw(address who, bytes calldata args) internal returns (bytes memory) {
        (bytes32 poolId, uint256 sh, uint256 min0, uint256 min1) =
            abi.decode(args, (bytes32, uint256, uint256, uint256));
        PoolConfig storage p = pools[poolId];
        League storage L = leagues[poolId];
        if (sh == 0) revert ZeroShares();
        uint256 bal = L.shares[who];
        if (bal < sh) revert InsufficientShares();
        uint256 ts = L.totalShares;
        bool sweep = bal == sh && ts - sh == L.shares[address(0)];
        _observe(poolId);
        (uint256 o0, uint256 o1) = _redeem(poolId, p, sh, ts, sweep);
        if (sweep) {
            L.shares[address(0)] = 0;
            L.shares[who] = 0;
            L.totalShares = 0;
        } else {
            L.shares[who] = bal - sh;
            L.totalShares = ts - sh;
        }
        if (o0 < min0) revert SlippageOut(o0, min0);
        if (o1 < min1) revert SlippageOut(o1, min1);
        _take(p.key.currency0, who, o0);
        _take(p.key.currency1, who, o1);
        _flush(p);
        emit LeagueWithdraw(poolId, who, sh, o0, o1);
        return abi.encode(o0, o1);
    }

    function _cbRebalance(bytes calldata args) internal returns (bytes memory) {
        bytes32 poolId = abi.decode(args, (bytes32));
        PoolConfig storage p = pools[poolId];
        League storage L = leagues[poolId];
        if (L.rebalanced && L.lastEpoch == p.epoch) revert LeagueAlreadyRebalanced();
        _observe(poolId);
        uint256[] memory ids = _leagueIds(poolId, p);
        _requireSettled(p, ids);
        uint256[] memory navs = _navArray(ids, p);
        uint256[] memory target = LeagueLib.targetWeights(_scores(ids), 0, p.leagueCapBps);
        (uint256[] memory pay, uint256[] memory recv) = LeagueLib.turnover(navs, target, p.leagueTurnoverBps);
        _move(ids, pay, recv);
        L.rebalanced = true;
        L.lastEpoch = p.epoch;
        p.lastLeagueEpoch = p.epoch;
        _flush(p);
        emit LeagueRebalanced(poolId, ids, target);
        return "";
    }

    function _cbSwitch(address who, bytes calldata args) internal returns (bytes memory) {
        (uint256 fromId, uint256 toId, uint256 shares, uint256 minSharesOut) =
            abi.decode(args, (uint256, uint256, uint256, uint256));
        Strategy storage src = _strategy(fromId);
        Strategy storage dst = _strategy(toId);
        if (fromId == toId) revert WrongStage(src.stage);
        if (src.stage != Stage.Seeded && src.stage != Stage.Funded && src.stage != Stage.Frozen) {
            revert WrongStage(src.stage);
        }
        if (dst.stage != Stage.Funded) revert WrongStage(dst.stage);
        if (src.pool != dst.pool) revert UnknownPool();
        PoolConfig storage p = pools[src.pool];
        if (p.depositsPaused) revert DepositsPausedError();
        if (!_gateAllows(dst, who, toId)) revert GateDenied();
        if (shares == 0) revert ZeroShares();
        (uint256 o0, uint256 o1) = _engWithdraw(fromId, who, shares);
        uint256 sharesOut = _engDeposit(toId, who, o0, o1);
        if (sharesOut < minSharesOut) revert SlippageShares(sharesOut, minSharesOut);
        _flush(p);
        emit Switched(fromId, toId, who, shares, sharesOut);
        return abi.encode(sharesOut);
    }

    // ------------------------------------------------------------------ allocation
    function _allocate(uint256[] memory ids, PoolConfig storage p, uint256 navBefore, uint256 a0, uint256 a1) internal {
        uint256[] memory w = navBefore == 0
            ? LeagueLib.targetWeights(_scores(ids), 0, p.leagueCapBps)
            : LeagueLib.navWeights(_navArray(ids, p), 0);
        _foldUnfunded(ids, w);
        _splitDeposit(ids, w, a0, a1);
    }

    function _foldUnfunded(uint256[] memory ids, uint256[] memory w) internal view {
        for (uint256 i = 1; i < ids.length; ++i) {
            if (w[i] == 0) continue;
            if (strategies[ids[i]].stage != Stage.Funded) {
                w[0] += w[i];
                w[i] = 0;
            }
        }
    }

    function _splitDeposit(uint256[] memory ids, uint256[] memory w, uint256 a0, uint256 a1) internal {
        uint256 last;
        for (uint256 i; i < ids.length; ++i) {
            if (w[i] != 0) last = i;
        }
        uint256 used0;
        uint256 used1;
        uint256 dust0;
        uint256 dust1;
        for (uint256 i; i < ids.length; ++i) {
            if (w[i] == 0 || i == last) continue;
            uint256 s0 = a0 * w[i] / BPS;
            uint256 s1 = a1 * w[i] / BPS;
            used0 += s0;
            used1 += s1;
            if (!_tryDeposit(ids[i], s0, s1)) {
                dust0 += s0;
                dust1 += s1;
            }
        }
        uint256 r0 = a0 - used0 + dust0;
        uint256 r1 = a1 - used1 + dust1;
        if (r0 != 0 || r1 != 0) {
            if (!_tryDeposit(ids[last], r0, r1)) revert ZeroShares();
        }
    }

    function _mint(bytes32 poolId, address who, uint256 navBefore, uint256 navAfter) internal returns (uint256 sh) {
        if (navAfter <= navBefore) revert ZeroShares();
        uint256 added = navAfter - navBefore;
        League storage L = leagues[poolId];
        if (L.totalShares == 0) {
            uint256 boot = added * SHARE_SCALE;
            if (boot <= DEAD_SHARES) revert ZeroShares();
            L.totalShares = boot;
            L.shares[address(0)] = DEAD_SHARES;
            sh = boot - DEAD_SHARES;
        } else {
            sh = Fixed.mulDiv(added, L.totalShares, navBefore);
            if (sh == 0) revert ZeroShares();
            L.totalShares += sh;
        }
        L.shares[who] += sh;
    }

    function _redeem(bytes32 poolId, PoolConfig storage p, uint256 sh, uint256 ts, bool sweep)
        internal
        returns (uint256 o0, uint256 o1)
    {
        uint256[] memory ids = _leagueIds(poolId, p);
        for (uint256 i; i < ids.length; ++i) {
            uint256 held = shares[ids[i]][address(this)];
            if (held == 0) continue;
            uint256 burn = sweep ? held : Fixed.mulDiv(held, sh, ts);
            if (burn == 0) continue;
            (uint256 x, uint256 y) = _engWithdraw(ids[i], address(this), burn);
            o0 += x;
            o1 += y;
        }
    }

    function _move(uint256[] memory ids, uint256[] memory pay, uint256[] memory recv) internal {
        uint256 a0;
        uint256 a1;
        for (uint256 i; i < ids.length; ++i) {
            if (pay[i] == 0) continue;
            uint256 sh = _sharesFor(ids[i], pay[i]);
            if (sh == 0) continue;
            (uint256 x, uint256 y) = _engWithdraw(ids[i], address(this), sh);
            a0 += x;
            a1 += y;
        }
        if (a0 == 0 && a1 == 0) return;
        uint256 sum;
        uint256 sink;
        for (uint256 i; i < ids.length; ++i) {
            sum += recv[i];
            if (recv[i] > recv[sink]) sink = i;
        }
        if (sum == 0) {
            if (!_tryDeposit(ids[0], a0, a1)) revert ZeroShares();
            return;
        }
        uint256 used0;
        uint256 used1;
        uint256 dust0;
        uint256 dust1;
        for (uint256 i; i < ids.length; ++i) {
            if (i == sink || recv[i] == 0) continue;
            uint256 s0 = a0 * recv[i] / sum;
            uint256 s1 = a1 * recv[i] / sum;
            used0 += s0;
            used1 += s1;
            if (!_tryDeposit(ids[i], s0, s1)) {
                dust0 += s0;
                dust1 += s1;
            }
        }
        if (!_tryDeposit(ids[sink], a0 - used0 + dust0, a1 - used1 + dust1)) revert ZeroShares();
    }

    function _tryDeposit(uint256 id, uint256 a0, uint256 a1) internal returns (bool) {
        if (a0 == 0 && a1 == 0) return true;
        Strategy storage s = strategies[id];
        if (s.stage != Stage.Funded) return false;
        Px memory px = _prices(s.pool);
        if (_quoteShares(id, s, pools[s.pool], a0, a1, px) == 0) return false;
        _engDeposit(id, address(this), a0, a1);
        return true;
    }

    function _sharesFor(uint256 id, uint256 value) internal view returns (uint256 sh) {
        uint256 held = shares[id][address(this)];
        if (held == 0 || value == 0) return 0;
        Strategy storage s = strategies[id];
        if (s.totalShares == 0) return 0;
        (, uint160 sqrtVal) = _val(s.pool);
        uint256 nav = _nav(id, s, pools[s.pool], sqrtVal, true);
        if (nav == 0) return held;
        uint256 heldNav = Fixed.mulDiv(nav, held, s.totalShares);
        if (heldNav == 0 || value >= heldNav) return held;
        sh = Fixed.mulDiv(held, value, heldNav);
        if (sh == 0) sh = 1;
    }

    // ------------------------------------------------------------------ reads
    function _requireSettled(PoolConfig storage p, uint256[] memory ids) internal view {
        uint256 n = p.fundedIds.length;
        for (uint256 i; i < n; ++i) {
            Strategy storage s = strategies[p.fundedIds[i]];
            if (s.stage != Stage.Funded || s.cp.epoch != p.epoch) revert LeagueNotReady();
        }
        for (uint256 i; i < ids.length; ++i) {
            Strategy storage s = strategies[ids[i]];
            if (s.stage == Stage.Frozen) continue;
            if (s.cp.lB == 0 && s.totalShares == 0) continue;
            if (s.cp.epoch != p.epoch) revert LeagueNotReady();
        }
    }

    /// @dev Index 0 is always DEFAULT. Then every Funded strategy, plus a Frozen one the League still holds.
    function _leagueIds(bytes32 poolId, PoolConfig storage p) internal view returns (uint256[] memory ids) {
        uint256[] memory all = poolStrategyIds[poolId];
        uint256 c = 1;
        for (uint256 i; i < all.length; ++i) {
            if (all[i] != p.defaultStrategyId && _inLeague(all[i], p)) ++c;
        }
        ids = new uint256[](c);
        ids[0] = p.defaultStrategyId;
        uint256 w = 1;
        for (uint256 i; i < all.length; ++i) {
            if (all[i] == p.defaultStrategyId || !_inLeague(all[i], p)) continue;
            ids[w++] = all[i];
        }
    }

    function _inLeague(uint256 id, PoolConfig storage p) internal view returns (bool) {
        Strategy storage s = strategies[id];
        if (s.stage != Stage.Funded && s.stage != Stage.Frozen) return false;
        if (shares[id][address(this)] != 0) return true;
        uint256 n = p.fundedIds.length;
        for (uint256 i; i < n; ++i) {
            if (p.fundedIds[i] == id) return true;
        }
        return false;
    }

    function _scores(uint256[] memory ids) internal view returns (LeagueLib.Score[] memory s) {
        s = new LeagueLib.Score[](ids.length);
        for (uint256 i; i < ids.length; ++i) {
            Strategy storage st = strategies[ids[i]];
            if (st.stage != Stage.Funded) continue;
            s[i].tWad = ScoringLib.evidence(st.stats.sumA, st.stats.sumA2, st.stats.n);
            s[i].maxDDBps = st.stats.maxDDBps;
        }
    }

    function _navArray(uint256[] memory ids, PoolConfig storage p) internal view returns (uint256[] memory navs) {
        navs = new uint256[](ids.length);
        for (uint256 i; i < ids.length; ++i) {
            navs[i] = _component(ids[i], p);
        }
    }

    function _sumIds(uint256[] memory ids, PoolConfig storage p) internal view returns (uint256 nav) {
        for (uint256 i; i < ids.length; ++i) {
            nav += _component(ids[i], p);
        }
    }

    function _sumNav(bytes32 poolId, PoolConfig storage p) internal view returns (uint256) {
        return _sumIds(_leagueIds(poolId, p), p);
    }

    function _component(uint256 id, PoolConfig storage p) internal view returns (uint256) {
        uint256 held = shares[id][address(this)];
        Strategy storage s = strategies[id];
        if (held == 0 || s.totalShares == 0) return 0;
        (, uint160 sqrtVal) = _val(s.pool);
        return Fixed.mulDiv(_nav(id, s, p, sqrtVal, true), held, s.totalShares);
    }
}
