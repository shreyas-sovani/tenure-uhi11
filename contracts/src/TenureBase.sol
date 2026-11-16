// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency, CurrencyLibrary} from "@uniswap/v4-core/src/types/Currency.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {TransientStateLibrary} from "@uniswap/v4-core/src/libraries/TransientStateLibrary.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {SafeTransferLib} from "solady/utils/SafeTransferLib.sol";

import {IGate} from "./interfaces/IGate.sol";
import {IReputationSink} from "./interfaces/IReputationSink.sol";
import {IStrategyProgram} from "./interfaces/IStrategyProgram.sol";
import {ITenureEvents} from "./interfaces/ITenureEvents.sol";
import {ITenureErrors} from "./interfaces/ITenureErrors.sol";
import {
    Stage,
    PoolConfig,
    Strategy,
    Leg,
    Target,
    Observation,
    BenchmarkType,
    ProgramCtx,
    RepEvent
} from "./interfaces/ITenureTypes.sol";
import {ReshapeLib} from "./libraries/ReshapeLib.sol";
import {ValueLib} from "./libraries/ValueLib.sol";
import {BenchmarkLib} from "./libraries/BenchmarkLib.sol";
import {ScoringLib} from "./libraries/ScoringLib.sol";
import {PriceMemoryLib} from "./libraries/PriceMemoryLib.sol";
import {VolLib} from "./libraries/VolLib.sol";
import {Fixed} from "./libraries/Fixed.sol";
import {DirFeeLib} from "./libraries/DirFeeLib.sol";

/// @title Tenure storage + shared internals (claims plumbing, positions, NAV)
/// @dev All inventory lives in the hook's ERC-6909 claims at the PoolManager. Per-strategy `idle0/idle1` is pure
///      bookkeeping; `_flush` reconciles the transient deltas into claims at the end of every unlock.
abstract contract TenureBase is ITenureEvents, ITenureErrors {
    using StateLibrary for IPoolManager;
    using TransientStateLibrary for IPoolManager;
    using PoolIdLibrary for PoolKey;
    using CurrencyLibrary for Currency;

    // ------------------------------------------------------------------ constants
    uint256 internal constant WAD = 1e18;
    uint256 internal constant BPS = 1e4;
    /// @dev Shares per quote-wei at bootstrap: keeps share granularity far below 1 wei of any token so round trips
    ///      lose a couple of wei at most, whatever the token decimals. Per-share value S is normalized back to WAD.
    uint256 internal constant SHARE_SCALE = 1e12;
    uint256 internal constant DEAD_SHARES = 1000;
    uint256 internal constant HISTORY = 512;
    uint256 internal constant GATE_GAS = 100_000;
    /// @dev Stipend for one `IReputationSink.record`. A revert or an out-of-gas sink must not revert the ladder.
    ///      300_000 covers `ERC8004Sink.record` into the Base Sepolia reputation registry, which used 222_028 gas.
    ///      100_000 was short of that call, so the hook discarded it.
    uint256 internal constant SINK_GAS = 300_000;
    uint256 internal constant PROGRAM_GAS = 200_000;
    /// @dev Stipend for one `lazyApply` inside `beforeSwap`. A 3-leg Shadow or Funded reshape fits.
    uint256 internal constant LAZY_GAS = 800_000;
    uint256 internal constant REG_BURN_BPS = 1000; // 10% of the registration bond burned on retire
    bytes32 internal constant LOCK_SLOT = keccak256("tenure.lock");
    bytes32 internal constant CREATING_SLOT = keccak256("tenure.creating");
    /// @dev Set by `beforeSwap` when it pushed a block-open tick. `afterSwap` consumes it and writes the EWMA.
    bytes32 internal constant VOL_PENDING = keccak256("tenure.vol.pending");
    bytes32 internal constant VOL_PREV = keccak256("tenure.vol.prev");
    bytes32 internal constant HODL_SLOT = keccak256("tenure.hodl");

    enum Action {
        CreatePool,
        TopUp,
        Register,
        Deposit,
        Withdraw,
        Switch,
        SubmitTarget,
        Poke,
        Settle,
        PostBond,
        Retire,
        DepositLeague,
        WithdrawLeague,
        RebalanceLeague,
        Reapply,
        FundBounty,
        PayBounty
    }

    // ------------------------------------------------------------------ immutables
    IPoolManager public immutable manager;
    address public immutable defaultProgram;

    // ------------------------------------------------------------------ storage
    mapping(bytes32 => PoolConfig) internal pools;
    bytes32[] internal poolIdList;
    mapping(bytes32 => uint256[]) internal poolStrategyIds;

    uint256 internal _nextStrategyId = 1;
    mapping(uint256 => Strategy) internal strategies;
    /// @dev strategyId => holder => shares (ERC-6909 semantics). Holder `address(0)` carries the dead shares and
    ///      `address(this)` carries the League's holdings.
    mapping(uint256 => mapping(address => uint256)) internal shares;
    mapping(uint256 => bool) internal fastTracked;
    mapping(bytes32 => mapping(address => uint8)) internal shadowsByManager;
    mapping(uint256 => uint256) internal regBond; // registration bond held in claims (quote units)
    mapping(uint256 => bool) internal slashedOnce;

    mapping(uint256 => mapping(uint256 => Observation)) internal history;
    mapping(uint256 => uint256) internal historyCount;
    mapping(uint256 => mapping(uint256 => int256)) internal alphaRing;

    /// @dev Shadow legs: last feeGrowthInside snapshot per leg: [2i] token0, [2i+1] token1.
    mapping(uint256 => uint256[6]) internal fgiLast;

    /// @dev Cumulative shadow fees. Raw is the feeGrowthInside delta; adjusted is what `_accrue` credited to idle.
    struct ShadowFeeTotals {
        uint256 raw0;
        uint256 raw1;
        uint256 adj0;
        uint256 adj1;
    }

    mapping(uint256 => ShadowFeeTotals) internal shadowFees;

    struct BenchExt {
        int24 lower;
        int24 upper;
        uint128 xB;
        uint128 yB;
    }

    mapping(uint256 => BenchExt) internal bench;

    mapping(bytes32 => PriceMemoryLib.Header) internal headers;
    mapping(bytes32 => mapping(uint256 => uint256)) internal rings;

    struct League {
        uint256 totalShares;
        uint32 lastEpoch; // pool epoch of the last successful rebalance
        bool rebalanced;
        mapping(address => uint256) shares;
    }

    mapping(bytes32 => League) internal leagues;

    /// @dev Cached `skew_pool` in WAD. Not a `PoolConfig` field, so `getPool`'s word layout is unchanged.
    mapping(bytes32 => int256) internal poolSkew;

    /// @dev Signed target waiting for the next swap or for `reapply`. Not a `Strategy` field.
    struct PendingTarget {
        int24 lower;
        int24 upper;
        uint16 coreWeightBps;
        bool queued;
    }

    /// @dev Per-pool strategy ids. `head` makes removal of the front O(1); live ids are `ids[head .. length)`.
    struct LazyQueue {
        uint256[] ids;
        uint256 head;
    }

    mapping(uint256 => PendingTarget) internal pendingTargets;
    mapping(bytes32 => LazyQueue) internal lazyQueue;
    /// @dev Index of a queued id in `lazyQueue[pool].ids`. Meaningful only while `pendingTargets[id].queued`.
    mapping(uint256 => uint256) internal lazyPos;

    /// @dev ERC-8004 (or any other) reputation sink. Not a `Strategy` or `PoolConfig` field. Zero skips the call.
    address internal reputationSink;

    /// @dev Keeper tip, quote-token units. Not `PoolConfig` fields, so `getPool` words 20/21/22 stay
    ///      `epochLength`, `epoch`, `epochStart`. Claims come only from `fundBounty`, never from `sensorReserve`.
    mapping(bytes32 => uint256) internal bountyReserve;
    mapping(bytes32 => uint256) internal bountyCap;

    constructor(IPoolManager pm, address program) {
        manager = pm;
        defaultProgram = program;
    }

    // ------------------------------------------------------------------ transient helpers
    function _tload(bytes32 slot) internal view returns (uint256 v) {
        assembly {
            v := tload(slot)
        }
    }

    function _tstore(bytes32 slot, uint256 v) internal {
        assembly {
            tstore(slot, v)
        }
    }

    // ------------------------------------------------------------------ id helpers
    function _pid(PoolKey memory key) internal pure returns (bytes32) {
        return PoolId.unwrap(key.toId());
    }

    function _legSalt(uint256 id, uint256 i) internal pure returns (bytes32) {
        return bytes32((id << 8) | i);
    }

    function _strategy(uint256 id) internal view returns (Strategy storage s) {
        s = strategies[id];
        if (s.stage == Stage.None) revert UnknownStrategy();
    }

    function _poolOf(bytes32 pid) internal view returns (PoolConfig storage p) {
        p = pools[pid];
        if (p.key.tickSpacing == 0) revert UnknownPool();
    }

    // ------------------------------------------------------------------ price helpers
    function _spot(bytes32 pid) internal view returns (uint160 sqrtP, int24 tick) {
        (sqrtP, tick,,) = manager.getSlot0(PoolId.wrap(pid));
    }

    /// @dev Pushes the current block-open tick and folds it into realized vol. Used by ledger paths (deposit,
    ///      withdraw, checkpoint). Swaps defer the EWMA write to `afterSwap` so `beforeSwap` stays under its budget.
    function _observe(bytes32 pid) internal {
        (bool pushed, int24 prev, int24 tick) = _pushOpen(pid);
        if (pushed) _writeVol(pid, prev, tick);
    }

    /// @dev `beforeSwap`: record the block-open tick, leave the EWMA for `afterSwap`.
    function _observeSwap(bytes32 pid) internal {
        (bool pushed, int24 prev,) = _pushOpen(pid);
        if (!pushed) return;
        _tstore(VOL_PENDING, 1);
        _tstore(VOL_PREV, uint256(int256(prev)));
    }

    /// @dev `afterSwap`: one EWMA step for the tick `beforeSwap` just pushed.
    function _commitSwapVol(bytes32 pid) internal {
        if (_tload(VOL_PENDING) == 0) return;
        int24 prev = int24(int256(_tload(VOL_PREV)));
        _tstore(VOL_PENDING, 0);
        _writeVol(pid, prev, headers[pid].lastTick);
    }

    function _pushOpen(bytes32 pid) internal returns (bool pushed, int24 prev, int24 tick) {
        PriceMemoryLib.Header storage h = headers[pid];
        if (h.lastBlock == uint40(block.number)) return (false, 0, 0);
        prev = h.lastTick;
        (, tick) = _spot(pid);
        pushed = PriceMemoryLib.observe(h, rings[pid], tick);
    }

    function _writeVol(bytes32 pid, int24 prev, int24 tick) internal {
        PriceMemoryLib.Header storage h = headers[pid];
        h.ewmaVar = VolLib.step(h.ewmaVar, int256(tick) - int256(prev));
    }

    function _val(bytes32 pid) internal view returns (int24 valTick, uint160 sqrtVal) {
        valTick = PriceMemoryLib.valTick(headers[pid]);
        sqrtVal = TickMath.getSqrtPriceAtTick(valTick);
    }

    // ------------------------------------------------------------------ claims plumbing (inside unlock)
    function _pull(Currency c, address from, uint256 amt) internal {
        if (amt == 0) return;
        manager.sync(c);
        SafeTransferLib.safeTransferFrom(Currency.unwrap(c), from, address(manager), amt);
        if (manager.settle() != amt) revert TokenNotSupported();
    }

    function _take(Currency c, address to, uint256 amt) internal {
        if (amt != 0) manager.take(c, to, amt);
    }

    function _flushCurrency(Currency c) internal {
        int256 d = manager.currencyDelta(address(this), c);
        if (d > 0) manager.mint(address(this), c.toId(), uint256(d));
        else if (d < 0) manager.burn(address(this), c.toId(), uint256(-d));
    }

    /// @dev Reconciles both currency deltas of a pool into claims. Must end every unlock action.
    function _flush(PoolConfig storage p) internal {
        _flushCurrency(p.key.currency0);
        _flushCurrency(p.key.currency1);
    }

    function _modify(PoolKey memory key, int24 lo, int24 hi, int256 dl, bytes32 salt)
        internal
        returns (int256 a0, int256 a1, uint256 f0, uint256 f1)
    {
        // Recursive branch is unreachable; it stops the via-IR inliner from merging this into callers.
        if (dl == type(int256).min) return _modify(key, lo, hi, dl, salt);
        (BalanceDelta d, BalanceDelta f) = manager.modifyLiquidity(
            key, ModifyLiquidityParams({tickLower: lo, tickUpper: hi, liquidityDelta: dl, salt: salt}), ""
        );
        a0 = d.amount0();
        a1 = d.amount1();
        f0 = uint256(uint128(f.amount0()));
        f1 = uint256(uint128(f.amount1()));
    }

    // ------------------------------------------------------------------ fees / accrual
    /// @dev Pending (unrealized) fees of all legs. Shadow stays the raw feeGrowthInside delta — no capacity haircut —
    ///      so pre-settle `getStrategyNAV` matches a real twin. Real legs read the PoolManager position.
    function _pending(uint256 id, Strategy storage s) internal view returns (uint256 f0, uint256 f1) {
        // Recursive branch is unreachable (at most 3 legs); keeps this outlined under via-IR.
        if (s.legCount > 3) return _pending(id, s);
        PoolId poolId = PoolId.wrap(s.pool);
        bool isShadow = s.stage == Stage.Shadow;
        for (uint8 i; i < s.legCount; ++i) {
            Leg storage l = s.legs[i];
            if (l.liquidity == 0) continue;
            (uint256 g0, uint256 g1) = manager.getFeeGrowthInside(poolId, l.lower, l.upper);
            uint256 l0;
            uint256 l1;
            if (isShadow) {
                l0 = fgiLast[id][2 * i];
                l1 = fgiLast[id][2 * i + 1];
            } else {
                (, l0, l1) = manager.getPositionInfo(poolId, address(this), l.lower, l.upper, _legSalt(id, i));
            }
            f0 += BenchmarkLib.feeDelta(l.liquidity, g0, l0);
            f1 += BenchmarkLib.feeDelta(l.liquidity, g1, l1);
        }
    }

    /// @dev Per-share value. Real shares are `SHARE_SCALE` per quote-wei, so S comes back in WAD.
    ///      A Shadow has one virtual share, so S is the whole NAV scaled by WAD (PRD §7.6).
    function _perShare(Strategy storage s, uint256 nav) internal view returns (uint256) {
        if (s.stage == Stage.Shadow) return Fixed.mulDiv(nav, WAD, s.totalShares == 0 ? 1 : s.totalShares);
        if (s.totalShares == 0) return WAD;
        return Fixed.mulDiv(nav, WAD * SHARE_SCALE, s.totalShares);
    }

    /// @dev Realizes fees into `idle`. Real: zero-delta poke of every leg. Shadow: capacity-adjusted feeGrowthInside
    ///      delta (raw when `valTick` is outside the leg). Samples pool active liquidity into the checkpoint.
    function _accrue(uint256 id, Strategy storage s, PoolConfig storage p) internal {
        s.cp.lActive = manager.getLiquidity(PoolId.wrap(s.pool));
        if (s.legCount == 0) return;
        if (s.stage == Stage.Shadow) {
            _accrueShadow(id, s);
        } else {
            PoolKey memory key = p.key;
            for (uint8 i; i < s.legCount; ++i) {
                Leg storage l = s.legs[i];
                if (l.liquidity == 0) continue;
                (,, uint256 f0, uint256 f1) = _modify(key, l.lower, l.upper, 0, _legSalt(id, i));
                s.idle0 += f0;
                s.idle1 += f1;
            }
        }
    }

    /// @dev Shadow branch of `_accrue`. In-range legs are scaled by `L_active / (L_active + Lv)`.
    function _accrueShadow(uint256 id, Strategy storage s) internal {
        // Unreachable: keeps this outlined so via-IR does not copy the haircut into every caller.
        if (id == type(uint256).max) _accrueShadow(id, s);
        PoolId poolId = PoolId.wrap(s.pool);
        int24 valTick = PriceMemoryLib.valTick(headers[s.pool]);
        uint256 lActive = s.cp.lActive;
        for (uint8 i; i < s.legCount; ++i) {
            Leg storage l = s.legs[i];
            if (l.liquidity == 0) continue;
            (uint256 g0, uint256 g1) = manager.getFeeGrowthInside(poolId, l.lower, l.upper);
            bool inRange = valTick >= l.lower && valTick < l.upper;
            _creditShadow(id, s, i, l.liquidity, g0, g1, lActive, inRange);
        }
    }

    /// @dev `Lv` is the leg's virtual liquidity, not the 1-wei sensor. Outside the leg, adjusted equals raw.
    function _creditShadow(
        uint256 id,
        Strategy storage s,
        uint8 i,
        uint128 lv,
        uint256 g0,
        uint256 g1,
        uint256 lActive,
        bool inRange
    ) internal {
        uint256 raw0 = BenchmarkLib.feeDelta(lv, g0, fgiLast[id][2 * i]);
        uint256 raw1 = BenchmarkLib.feeDelta(lv, g1, fgiLast[id][2 * i + 1]);
        uint256 adj0 = inRange ? _capacity(raw0, lActive, lv) : raw0;
        uint256 adj1 = inRange ? _capacity(raw1, lActive, lv) : raw1;
        s.idle0 += adj0;
        s.idle1 += adj1;
        ShadowFeeTotals storage tot = shadowFees[id];
        tot.raw0 += raw0;
        tot.raw1 += raw1;
        tot.adj0 += adj0;
        tot.adj1 += adj1;
        fgiLast[id][2 * i] = g0;
        fgiLast[id][2 * i + 1] = g1;
    }

    /// @dev `raw * L_active / (L_active + Lv)`, or 0 when the denominator is 0.
    function _capacity(uint256 raw, uint256 lActive, uint128 lv) internal pure returns (uint256) {
        uint256 denom = lActive + uint256(lv);
        if (denom == 0) return 0;
        return Fixed.mulDiv(raw, lActive, denom);
    }

    // ------------------------------------------------------------------ NAV
    /// @dev Token holdings of a strategy at `sqrtP`: idle (+ unrealized fees) + legs.
    function _holdings(uint256 id, Strategy storage s, uint160 sqrtP, bool withPending)
        internal
        view
        returns (uint256 a0, uint256 a1)
    {
        a0 = s.idle0;
        a1 = s.idle1;
        if (withPending) {
            (uint256 f0, uint256 f1) = _pending(id, s);
            a0 += f0;
            a1 += f1;
        }
        (uint256 x, uint256 y) = _legAmounts(s, sqrtP);
        a0 += x;
        a1 += y;
    }

    function _legAmounts(Strategy storage s, uint160 sqrtP) internal view returns (uint256 x, uint256 y) {
        for (uint8 i; i < s.legCount; ++i) {
            Leg storage l = s.legs[i];
            if (l.liquidity == 0) continue;
            (uint256 a, uint256 b) = ValueLib.amountsDownTicks(sqrtP, l.lower, l.upper, l.liquidity);
            x += a;
            y += b;
        }
    }

    /// @dev Strategy NAV in quote units at `sqrtP`.
    function _nav(uint256 id, Strategy storage s, PoolConfig storage p, uint160 sqrtP, bool withPending)
        internal
        view
        returns (uint256)
    {
        (uint256 a0, uint256 a1) = _holdings(id, s, sqrtP, withPending);
        return ValueLib.toQuote(a0, a1, sqrtP, p.quoteIsCurrency0);
    }

    /// @dev `skew_pool = Σ(v0 − v1) / Σ NAV` over Funded inventory. `DEFAULT` counts when it is Funded, and so does
    ///      each Funded `fundedIds` entry, once. Empty NAV stores 0. Off the swap path.
    function _cacheSkew(bytes32 pid) internal {
        // Unreachable self-call: keeps this loop outlined so via-IR does not copy it into every caller.
        if (pid == bytes32(type(uint256).max)) _cacheSkew(pid);
        PoolConfig storage p = pools[pid];
        (uint160 sqrtP,) = _spot(pid);
        bool quoteIs0 = p.quoteIsCurrency0;
        uint256 def = p.defaultStrategyId;
        (uint256 nav, int256 diff) = _fundedSkew(def, sqrtP, quoteIs0);
        uint256 n = p.fundedIds.length;
        for (uint256 i; i < n; ++i) {
            uint256 id = p.fundedIds[i];
            if (id == def) continue;
            (uint256 navI, int256 diffI) = _fundedSkew(id, sqrtP, quoteIs0);
            nav += navI;
            diff += diffI;
        }
        poolSkew[pid] = DirFeeLib.skewWad(diff, nav);
    }

    /// @dev Quote-valued (v0 − v1, NAV) of one strategy. Anyone who is not Funded contributes nothing.
    function _fundedSkew(uint256 id, uint160 sqrtP, bool quoteIs0) internal view returns (uint256 nav, int256 diff) {
        if (id == 0) return (0, 0);
        Strategy storage s = strategies[id];
        if (s.stage != Stage.Funded) return (0, 0);
        (uint256 a0, uint256 a1) = _holdings(id, s, sqrtP, true);
        (uint256 v0, uint256 v1) = DirFeeLib.quoteHoldings(a0, a1, sqrtP, quoteIs0);
        nav = v0 + v1;
        diff = int256(v0) - int256(v1);
    }

    // ------------------------------------------------------------------ reshape (real legs)
    /// @dev Reduces `L` until the PoolManager's round-up requirement fits in (avail0, avail1).
    function _fit(int24 lo, int24 hi, uint128 L, uint160 sqrtP, uint256 avail0, uint256 avail1)
        internal
        pure
        returns (uint128)
    {
        for (uint256 k; k < 8 && L > 0; ++k) {
            (uint256 r0, uint256 r1) = ValueLib.amountsUpTicks(sqrtP, lo, hi, L);
            if (r0 <= avail0 && r1 <= avail1) return L;
            uint256 cut = 1 + uint256(L) / (1 << 20);
            L = cut >= L ? 0 : L - uint128(cut);
        }
        return 0;
    }

    /// @dev Burns every real leg into idle (fees included), recomputes legs from idle for the current target and
    ///      mints them back. Swap-free. Safe when there are no legs.
    function _reshapeReal(uint256 id, Strategy storage s, PoolConfig storage p, uint160 sqrtP, int24 tick) internal {
        PoolKey memory key = p.key;
        for (uint8 i; i < s.legCount; ++i) {
            Leg storage l = s.legs[i];
            if (l.liquidity == 0) continue;
            (int256 a0, int256 a1,,) = _modify(key, l.lower, l.upper, -int256(uint256(l.liquidity)), _legSalt(id, i));
            s.idle0 += uint256(a0);
            s.idle1 += uint256(a1);
            l.liquidity = 0;
        }
        s.legCount = 0;
        if (s.target.lower >= s.target.upper) return;

        (Leg[3] memory nl, uint8 n,,) = ReshapeLib.computeAt(s.idle0, s.idle1, s.target, sqrtP, tick, key.tickSpacing);
        uint8 w;
        for (uint8 i; i < n; ++i) {
            uint128 L = _fit(nl[i].lower, nl[i].upper, nl[i].liquidity, sqrtP, s.idle0, s.idle1);
            if (L == 0) continue;
            (int256 a0, int256 a1,,) = _modify(key, nl[i].lower, nl[i].upper, int256(uint256(L)), _legSalt(id, w));
            s.idle0 -= uint256(-a0);
            s.idle1 -= uint256(-a1);
            s.legs[w] = Leg(nl[i].lower, nl[i].upper, L, nl[i].kind);
            ++w;
        }
        s.legCount = w;
        for (uint8 i = w; i < 3; ++i) {
            delete s.legs[i];
        }
    }

    // ------------------------------------------------------------------ reshape (Shadow: virtual legs + sensors)
    function _sensorBurn(uint256 id, Strategy storage s, PoolConfig storage p, uint160 sqrtP) internal {
        PoolKey memory key = p.key;
        for (uint8 i; i < s.legCount; ++i) {
            Leg storage l = s.legs[i];
            if (l.liquidity == 0) continue;
            (int256 a0, int256 a1,,) = _modify(key, l.lower, l.upper, -1, _legSalt(id, i));
            p.sensorReserve0 += uint256(a0);
            p.sensorReserve1 += uint256(a1);
            // virtual burn at spot
            (uint256 v0, uint256 v1) = ValueLib.amountsDownTicks(sqrtP, l.lower, l.upper, l.liquidity);
            s.idle0 += v0;
            s.idle1 += v1;
            l.liquidity = 0;
        }
        s.legCount = 0;
    }

    /// @dev Shadow target application: accrue fees, burn sensors + virtual legs, recompute virtual legs from the
    ///      virtual inventory, mint one 1-wei sensor per leg (from the pool sensor reserve), snapshot feeGrowthInside.
    function _reshapeShadow(uint256 id, Strategy storage s, PoolConfig storage p, uint160 sqrtP, int24 tick) internal {
        _accrue(id, s, p);
        _sensorBurn(id, s, p, sqrtP);
        if (s.target.lower >= s.target.upper) return;

        PoolKey memory key = p.key;
        (Leg[3] memory nl, uint8 n, uint256 i0, uint256 i1) =
            ReshapeLib.computeAt(s.idle0, s.idle1, s.target, sqrtP, tick, key.tickSpacing);
        s.idle0 = i0;
        s.idle1 = i1;
        PoolId poolId = PoolId.wrap(s.pool);
        for (uint8 i; i < n; ++i) {
            (int256 a0, int256 a1,,) = _modify(key, nl[i].lower, nl[i].upper, 1, _legSalt(id, i));
            uint256 r0 = uint256(-a0);
            uint256 r1 = uint256(-a1);
            if (r0 > p.sensorReserve0 || r1 > p.sensorReserve1) revert InsufficientSensorReserve();
            p.sensorReserve0 -= r0;
            p.sensorReserve1 -= r1;
            s.legs[i] = nl[i];
            (uint256 g0, uint256 g1) = manager.getFeeGrowthInside(poolId, nl[i].lower, nl[i].upper);
            fgiLast[id][2 * i] = g0;
            fgiLast[id][2 * i + 1] = g1;
            emit SensorMoved(id, i, nl[i].lower, nl[i].upper);
        }
        s.legCount = n;
        for (uint8 i = n; i < 3; ++i) {
            delete s.legs[i];
        }
    }

    // ------------------------------------------------------------------ checkpoint / benchmark init
    /// @dev Starts (or restarts) the evaluation window of a strategy: per-share value S, benchmark, stats.
    function _initCheckpoint(uint256 id, Strategy storage s, PoolConfig storage p, int24 valTick, uint160 sqrtVal)
        internal
    {
        uint256 nav = _nav(id, s, p, sqrtVal, false);
        uint256 S = _perShare(s, nav);
        BenchmarkLib.Init memory b =
            BenchmarkLib.init(nav, valTick, sqrtVal, p.key.tickSpacing, p.benchmark, p.bandWidth, p.quoteIsCurrency0);
        bench[id] = BenchExt(b.lower, b.upper, uint128(b.xB), uint128(b.yB));
        PoolId poolId = PoolId.wrap(s.pool);
        (uint256 g0, uint256 g1) = manager.getFeeGrowthGlobals(poolId);
        (uint256 navB,) = BenchmarkLib.nav(b.liquidity, b.lower, b.upper, 0, 0, sqrtVal, b.xB, b.yB, p.quoteIsCurrency0);
        s.cp.ts = uint64(block.timestamp);
        s.cp.epoch = p.epoch;
        s.cp.sqrtPriceVal = sqrtVal;
        s.cp.fgg0 = g0;
        s.cp.fgg1 = g1;
        s.cp.navS = S;
        s.cp.navB = navB;
        s.cp.lB = b.liquidity;
        s.cp.bFees0 = 0;
        s.cp.bFees1 = 0;
        s.cp.lActive = manager.getLiquidity(poolId);
        ScoringLib.reset(s.stats, S, navB);
        s.fee.hwmR = WAD;
    }

    /// @dev Funded performance fee, after `R` is updated and before the observation is stored.
    ///      `S` for that observation stays the pre-fee per-share value. Empty here; the hook delegatecalls out.
    function _crystallize(uint256) internal virtual {}

    /// @dev Ladder transitions. Empty here; the hook delegatecalls the strategy module.
    function _afterObservation(uint256) internal virtual {}

    /// @dev One observation for a Seeded or Funded strategy once the pool epoch has moved past the checkpoint.
    ///      A gap of several epochs is still a single observation.
    function _settle(uint256 id) internal {
        if (id == type(uint256).max) _settle(id); // keep this frame outlined under via-IR
        Strategy storage s = _strategy(id);
        if (s.stage != Stage.Shadow && s.stage != Stage.Seeded && s.stage != Stage.Funded) {
            revert WrongStage(s.stage);
        }
        PoolConfig storage p = _poolOf(s.pool);
        if (p.epoch <= s.cp.epoch) revert AlreadyObserved();
        _accrue(id, s, p);
        _recordSettlement(id, s, p);
        _flush(p);
    }

    function _recordSettlement(uint256 id, Strategy storage s, PoolConfig storage p) internal {
        if (id == type(uint256).max) _recordSettlement(id, s, p);
        _observe(s.pool);
        (int24 valTick, uint160 sqrtVal) = _val(s.pool);
        uint256 navNow = _nav(id, s, p, sqrtVal, false);
        uint256 S = _perShare(s, navNow);
        uint256 navB = _applyBench(id, s, p, sqrtVal);
        (int256 alpha, int256 t, uint32 dd) = ScoringLib.observe(s.stats, s.cp.navS, S, s.cp.navB, navB);
        _crystallize(id);
        _finishSettlement(id, s, p, valTick, sqrtVal, S, navB, alpha, t, dd, navNow);
    }

    /// @dev Fees since the last checkpoint, benchmark NAV, and the new fee snapshot. Returns navB.
    function _applyBench(uint256 id, Strategy storage s, PoolConfig storage p, uint160 sqrtVal)
        internal
        returns (uint256 navB)
    {
        if (id == type(uint256).max) return _applyBench(id, s, p, sqrtVal);
        BenchExt storage b = bench[id];
        (uint256 g0, uint256 g1) = manager.getFeeGrowthGlobals(PoolId.wrap(s.pool));
        uint256 f0 = s.cp.bFees0 + BenchmarkLib.feeDelta(s.cp.lB, g0, s.cp.fgg0);
        uint256 f1 = s.cp.bFees1 + BenchmarkLib.feeDelta(s.cp.lB, g1, s.cp.fgg1);
        uint256 hodl;
        (navB, hodl) = BenchmarkLib.nav(s.cp.lB, b.lower, b.upper, f0, f1, sqrtVal, b.xB, b.yB, p.quoteIsCurrency0);
        s.cp.fgg0 = g0;
        s.cp.fgg1 = g1;
        s.cp.bFees0 = f0;
        s.cp.bFees1 = f1;
        _tstore(HODL_SLOT, hodl);
    }

    function _finishSettlement(
        uint256 id,
        Strategy storage s,
        PoolConfig storage p,
        int24 valTick,
        uint160 sqrtVal,
        uint256 S,
        uint256 navB,
        int256 alpha,
        int256 t,
        uint32 dd,
        uint256 navNow
    ) internal {
        if (id == type(uint256).max) {
            _finishSettlement(id, s, p, valTick, sqrtVal, S, navB, alpha, t, dd, navNow);
            return;
        }
        ScoringLib.pushWindow(s.stats, alphaRing[id], p.ladder.wKill, alpha);
        s.cp.ts = uint64(block.timestamp);
        s.cp.epoch = p.epoch;
        s.cp.sqrtPriceVal = sqrtVal;
        s.cp.navS = S;
        s.cp.navB = navB;
        s.cp.lActive = manager.getLiquidity(PoolId.wrap(s.pool));
        uint256 hodl = _tload(HODL_SLOT);
        _tstore(HODL_SLOT, 0);
        _pushHistory(id, s, p, valTick, dd, S, navB, hodl, alpha, t, navNow);
        emit Settled(id, p.epoch, S, navB, alpha, t, dd, navNow, navB);
        _afterObservation(id);
    }

    function _pushHistory(
        uint256 id,
        Strategy storage s,
        PoolConfig storage p,
        int24 valTick,
        uint32 dd,
        uint256 S,
        uint256 navB,
        uint256 hodl,
        int256 alpha,
        int256 t,
        uint256 navNow
    ) internal {
        if (id == type(uint256).max) {
            _pushHistory(id, s, p, valTick, dd, S, navB, hodl, alpha, t, navNow);
            return;
        }
        uint256 n = historyCount[id];
        history[id][n % HISTORY] = Observation({
            epoch: p.epoch,
            ts: uint64(block.timestamp),
            valTick: valTick,
            lower: s.target.lower,
            upper: s.target.upper,
            ddBps: dd,
            S: uint128(S),
            B: uint128(navB),
            H: uint128(hodl),
            R: uint128(s.stats.R),
            alpha: int128(alpha),
            t: int128(t),
            nav: uint128(navNow),
            aum: uint128(s.stage == Stage.Shadow ? 0 : navNow)
        });
        historyCount[id] = n + 1;
    }

    // ------------------------------------------------------------------ epoch roll
    /// @dev O(1): advances `epoch` by one and snaps `epochStart` to the epoch grid.
    ///      No keeper payment. `roll` pays after this returns; `afterSwap` calls this and does not pay.
    function _roll(bytes32 pid, PoolConfig storage p) internal {
        uint256 el = p.epochLength;
        uint256 es = p.epochStart;
        uint256 k = (block.timestamp - es) / el;
        p.epochStart = uint64(es + k * el);
        uint32 e = p.epoch + 1;
        p.epoch = e;
        emit EpochRolled(pid, e, PriceMemoryLib.valTick(headers[pid]));
    }

    /// @dev Rolls if due; returns whether it rolled.
    function _rollIfDue(bytes32 pid, PoolConfig storage p) internal returns (bool) {
        if (block.timestamp < uint256(p.epochStart) + p.epochLength) return false;
        _roll(pid, p);
        return true;
    }

    // ------------------------------------------------------------------ unlock
    function _unlockAction(Action a, bytes memory args) internal returns (bytes memory ret) {
        if (_tload(LOCK_SLOT) != 0) revert Reentrancy();
        _tstore(LOCK_SLOT, 1);
        ret = manager.unlock(abi.encode(a, msg.sender, args));
        _tstore(LOCK_SLOT, 0);
    }

    // ------------------------------------------------------------------ programs (view-only, gas-capped)
    function _callProgram(Strategy storage s, bytes32 pid, PoolConfig storage p, int24 tick, int24 valTick)
        internal
        view
        returns (Target memory t, bool ok, bool should)
    {
        address program = s.program;
        if (program == address(0)) return (t, false, false);
        ProgramCtx memory ctx = ProgramCtx({
            tick: tick,
            valTick: valTick,
            sigmaTicksWad: PriceMemoryLib.sigmaWad(headers[pid]),
            curLower: s.target.lower,
            curUpper: s.target.upper,
            lastTargetAt: s.lastTargetAt,
            epochLength: p.epochLength,
            tickSpacing: p.key.tickSpacing
        });
        bytes memory data = abi.encodeCall(IStrategyProgram.computeTarget, (PoolId.wrap(pid), ctx, s.programParams));
        uint256 w0;
        uint256 w1;
        uint256 w2;
        uint256 w3;
        bool success;
        uint256 gasCap = PROGRAM_GAS;
        assembly ("memory-safe") {
            let ptr := mload(0x40)
            success := staticcall(gasCap, program, add(data, 0x20), mload(data), 0, 0)
            if lt(returndatasize(), 128) { success := 0 }
            if success {
                returndatacopy(ptr, 0, 128)
                w0 := mload(ptr)
                w1 := mload(add(ptr, 0x20))
                w2 := mload(add(ptr, 0x40))
                w3 := mload(add(ptr, 0x60))
            }
        }
        if (!success) return (t, false, false);
        bool valid;
        assembly ("memory-safe") {
            valid := and(and(eq(signextend(2, w0), w0), eq(signextend(2, w1), w1)), and(lt(w2, 0x10000), lt(w3, 2)))
        }
        if (!valid) return (t, false, false);
        int24 lo = int24(int256(w0));
        int24 hi = int24(int256(w1));
        if (lo >= hi || w2 > 10_000) return (t, false, false);
        int24 sp = p.key.tickSpacing;
        if (lo % sp != 0 || hi % sp != 0) return (t, false, false);
        if (lo < TickMath.minUsableTick(sp) || hi > TickMath.maxUsableTick(sp)) return (t, false, false);
        return (Target({lower: lo, upper: hi, coreWeightBps: uint16(w2)}), true, w3 == 1);
    }

    // ------------------------------------------------------------------ ledger core
    struct Px {
        uint160 sqrtP;
        int24 tick;
        uint160 sqrtVal;
        int24 valTick;
    }

    function _prices(bytes32 pid) internal returns (Px memory px) {
        _observe(pid);
        (px.sqrtP, px.tick) = _spot(pid);
        (px.valTick, px.sqrtVal) = _val(pid);
    }

    /// @dev Prices a deposit conservatively (min of spot / valuation for the deposit, max for the NAV) and mints
    ///      shares to `to`. Caller must already have accrued fees and must reshape afterwards. Tokens must already
    ///      be credited (pulled).
    function _depositCore(
        uint256 id,
        Strategy storage s,
        PoolConfig storage p,
        bytes32 pid,
        address to,
        uint256 a0,
        uint256 a1
    ) internal returns (uint256 sh) {
        Px memory px = _prices(pid);
        uint256 ts = s.totalShares;
        sh = _quoteShares(id, s, p, a0, a1, px);
        if (sh == 0) revert ZeroShares();
        if (ts == 0) {
            s.totalShares = sh + DEAD_SHARES;
            shares[id][address(0)] += DEAD_SHARES;
        } else {
            s.totalShares = ts + sh;
        }
        shares[id][to] += sh;
        s.idle0 += a0;
        s.idle1 += a1;
    }

    function _quoteShares(uint256 id, Strategy storage s, PoolConfig storage p, uint256 a0, uint256 a1, Px memory px)
        internal
        view
        returns (uint256)
    {
        bool q0 = p.quoteIsCurrency0;
        uint256 depMin = Fixed.min(ValueLib.toQuote(a0, a1, px.sqrtVal, q0), ValueLib.toQuote(a0, a1, px.sqrtP, q0));
        uint256 ts = s.totalShares;
        if (ts == 0) {
            uint256 boot = depMin * SHARE_SCALE;
            return boot > DEAD_SHARES ? boot - DEAD_SHARES : 0;
        }
        uint256 navMax = Fixed.max(_nav(id, s, p, px.sqrtVal, true), _nav(id, s, p, px.sqrtP, true));
        return Fixed.mulDiv(depMin, ts + 1, navMax + 1);
    }

    /// @dev Pro-rata exit: burns floor(L * sh / total) of every leg (all accrued fees are realized into idle), then
    ///      pays `sh / total` of idle. Tokens stay as transient credit; the caller takes or redeploys them.
    function _withdrawCore(uint256 id, Strategy storage s, PoolConfig storage p, address holder, uint256 sh)
        internal
        returns (uint256 o0, uint256 o1)
    {
        if (sh == 0) revert ZeroShares();
        uint256 bal = shares[id][holder];
        if (bal < sh) revert InsufficientShares();
        // Bonded shares stay locked through Seeded and Funded, and after Freeze or Retire until `unbond`.
        if (holder == s.manager && bal - sh < s.bondedShares) revert BondLocked();
        uint256 ts = s.totalShares;
        // The last real holder would otherwise leave 1 liquidity unit behind for the dead shares, and that unit
        // is worth more than a wei. Sweep it so a round trip loses only AMM rounding.
        bool sweep = bal == sh && ts - sh == shares[id][address(0)];
        uint256[2] memory out = _burnProRata(id, s, p.key, sh, ts, sweep);
        o0 = out[0];
        o1 = out[1];
        uint256 i0 = sweep ? s.idle0 : Fixed.mulDiv(s.idle0, sh, ts);
        uint256 i1 = sweep ? s.idle1 : Fixed.mulDiv(s.idle1, sh, ts);
        s.idle0 -= i0;
        s.idle1 -= i1;
        o0 += i0;
        o1 += i1;
        shares[id][holder] = bal - sh;
        s.totalShares = ts - sh;
    }

    function _burnProRata(uint256 id, Strategy storage s, PoolKey memory key, uint256 sh, uint256 ts, bool sweep)
        internal
        returns (uint256[2] memory out)
    {
        for (uint8 i; i < s.legCount; ++i) {
            Leg storage l = s.legs[i];
            uint128 L = l.liquidity;
            if (L == 0) continue;
            uint128 dL = sweep ? L : uint128(Fixed.mulDiv(L, sh, ts));
            (int256 a0, int256 a1, uint256 f0, uint256 f1) =
                _modify(key, l.lower, l.upper, -int256(uint256(dL)), _legSalt(id, i));
            out[0] += uint256(a0) - f0;
            out[1] += uint256(a1) - f1;
            s.idle0 += f0;
            s.idle1 += f1;
            l.liquidity = L - dL;
        }
        if (sweep) {
            s.legCount = 0;
            delete s.legs;
        }
    }

    // ------------------------------------------------------------------ valuation / gate / preview helpers
    function _valWithCurrent(bytes32 pid) internal view returns (int24 valTick, uint160 sqrtVal) {
        (, int24 tick) = _spot(pid);
        valTick = PriceMemoryLib.valTickWithCurrent(headers[pid], rings[pid], tick);
        sqrtVal = TickMath.getSqrtPriceAtTick(valTick);
    }

    /// @dev Gas-capped, failure-tolerant gate check: any revert / malformed return => deny.
    function _gateAllows(Strategy storage s, address who, uint256 id) internal view returns (bool allowed) {
        address gate = s.gate;
        if (gate == address(0)) return true;
        bytes memory data = abi.encodeCall(IGate.canDeposit, (who, id));
        uint256 gasCap = GATE_GAS;
        bool ok;
        uint256 r;
        assembly ("memory-safe") {
            let ptr := mload(0x40)
            ok := staticcall(gasCap, gate, add(data, 0x20), mload(data), 0, 0)
            if iszero(eq(returndatasize(), 32)) { ok := 0 }
            if ok {
                returndatacopy(ptr, 0, 32)
                r := mload(ptr)
            }
        }
        return ok && r == 1;
    }

    function _previewWithdraw(uint256 id, Strategy storage s, uint256 sh)
        internal
        view
        returns (uint256 a0, uint256 a1)
    {
        uint256 ts = s.totalShares;
        if (ts == 0 || sh == 0) return (0, 0);
        bool sweep = sh + shares[id][address(0)] == ts;
        (uint160 sqrtP,) = _spot(s.pool);
        (uint256 f0, uint256 f1) = _pending(id, s);
        for (uint8 i; i < s.legCount; ++i) {
            Leg storage l = s.legs[i];
            if (l.liquidity == 0) continue;
            uint128 L = sweep ? l.liquidity : uint128(Fixed.mulDiv(l.liquidity, sh, ts));
            (uint256 x, uint256 y) = ValueLib.amountsDownTicks(sqrtP, l.lower, l.upper, L);
            a0 += x;
            a1 += y;
        }
        if (sweep) {
            a0 += s.idle0 + f0;
            a1 += s.idle1 + f1;
        } else {
            a0 += Fixed.mulDiv(s.idle0 + f0, sh, ts);
            a1 += Fixed.mulDiv(s.idle1 + f1, sh, ts);
        }
    }

    bytes32 internal constant REP_N = keccak256("tenure.rep.n");
    bytes32 internal constant REP_BASE = keccak256("tenure.rep.item");

    /// @dev Queue one report. The external call happens in `_flushRep`, after the PoolManager unlock returns,
    ///      so the sink cannot `take` tokens inside this unlock.
    function _recordRep(uint256 id, Strategy storage s, RepEvent kind) internal {
        if (id == type(uint256).max) _recordRep(id, s, kind);
        if (reputationSink == address(0) || s.agentId == 0) return;
        uint256 n = _tload(REP_N);
        if (n >= 4) return;
        int256 score = ScoringLib.evidence(s.stats.sumA, s.stats.sumA2, s.stats.n);
        bytes32 base = keccak256(abi.encode(REP_BASE, n));
        _tstore(base, id);
        _tstore(bytes32(uint256(base) + 1), s.agentId);
        _tstore(bytes32(uint256(base) + 2), uint256(kind));
        _tstore(bytes32(uint256(base) + 3), uint256(score));
        _tstore(REP_N, n + 1);
    }

    /// @dev Deliver queued reports. A reverting or out-of-gas sink is discarded.
    function _flushRep() internal {
        uint256 n = _tload(REP_N);
        if (n == 0) return;
        _tstore(REP_N, 0);
        address sink = reputationSink;
        if (sink == address(0)) return;
        for (uint256 i; i < n; ++i) {
            bytes32 base = keccak256(abi.encode(REP_BASE, i));
            uint256 id = _tload(base);
            uint256 agent = _tload(bytes32(uint256(base) + 1));
            RepEvent kind = RepEvent(_tload(bytes32(uint256(base) + 2)));
            int256 score = int256(_tload(bytes32(uint256(base) + 3)));
            bytes memory data = abi.encodeCall(IReputationSink.record, (id, agent, kind, score));
            uint256 cap = SINK_GAS;
            if (gasleft() < cap + cap / 63 + 2000) return;
            assembly ("memory-safe") {
                pop(call(cap, sink, 0, add(data, 0x20), mload(data), 0, 0))
            }
        }
    }
}
