// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
import {Pool} from "@uniswap/v4-core/src/libraries/Pool.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {ReshapeLib} from "../../src/libraries/ReshapeLib.sol";
import {ValueLib} from "../../src/libraries/ValueLib.sol";
import {Leg, Target} from "../../src/interfaces/ITenureTypes.sol";
import {Fx} from "../utils/Fx.sol";

contract ReshapeLibTest is Test {
    function _compute(uint256 b0, uint256 b1, Target memory t, uint160 sqrtP, int24 tick, int24 spacing)
        internal
        pure
        returns (Leg[3] memory legs, uint8 n, uint256 i0, uint256 i1)
    {
        return ReshapeLib.computeAt(b0, b1, t, sqrtP, tick, spacing);
    }

    /// @dev Exact match against B's TypeScript reference (fixtures/reshape.json).
    function test_Reshape_Fixtures() public {
        if (!Fx.exists("reshape.json")) vm.skip(true);
        string memory json = Fx.load("reshape.json");
        uint256 n = Fx.count(json);
        assertGe(n, 50);
        uint256 skipped;
        for (uint256 c; c < n; ++c) {
            if (_infeasible(json, c)) {
                ++skipped; // reference output exceeds the PoolManager's per-tick liquidity cap: cannot exist on-chain
                continue;
            }
            _checkCase(json, c);
        }
        assertLe(skipped, 5, "too many infeasible fixture cases");
        emit log_named_uint("fixture cases checked", n - skipped);
        emit log_named_uint("fixture cases skipped (L > maxLiquidityPerTick)", skipped);
    }

    function _infeasible(string memory json, uint256 c) internal view returns (bool) {
        int24 spacing = int24(Fx.i(json, Fx.p(c, ".input.spacing")));
        uint256 maxL = Pool.tickSpacingToMaxLiquidityPerTick(spacing);
        uint256 cnt = Fx.u(json, Fx.p(c, ".output.legCount"));
        for (uint256 j; j < cnt; ++j) {
            if (Fx.u(json, Fx.p2(c, ".output.legs", j, ".liquidity")) > maxL) return true;
        }
        return false;
    }

    function _checkCase(string memory json, uint256 c) internal view {
        (uint256 b0, uint256 b1, Target memory t, uint160 sqrtP, int24 tick, int24 spacing) = _input(json, c);
        (Leg[3] memory legs, uint8 cnt, uint256 i0, uint256 i1) = _compute(b0, b1, t, sqrtP, tick, spacing);
        string memory nm = Fx.s(json, Fx.p(c, ".name"));
        assertEq(uint256(cnt), Fx.u(json, Fx.p(c, ".output.legCount")), string.concat("legCount ", nm));
        for (uint256 j; j < cnt; ++j) {
            assertEq(
                int256(legs[j].lower), Fx.i(json, Fx.p2(c, ".output.legs", j, ".lower")), string.concat("lower ", nm)
            );
            assertEq(
                int256(legs[j].upper), Fx.i(json, Fx.p2(c, ".output.legs", j, ".upper")), string.concat("upper ", nm)
            );
            assertEq(
                uint256(legs[j].liquidity),
                Fx.u(json, Fx.p2(c, ".output.legs", j, ".liquidity")),
                string.concat("liq ", nm)
            );
            assertEq(
                uint256(legs[j].kind), Fx.u(json, Fx.p2(c, ".output.legs", j, ".kind")), string.concat("kind ", nm)
            );
        }
        assertEq(i0, Fx.u(json, Fx.p(c, ".output.idle0")), string.concat("idle0 ", nm));
        assertEq(i1, Fx.u(json, Fx.p(c, ".output.idle1")), string.concat("idle1 ", nm));
    }

    function _input(string memory json, uint256 c)
        internal
        view
        returns (uint256 b0, uint256 b1, Target memory t, uint160 sqrtP, int24 tick, int24 spacing)
    {
        b0 = Fx.u(json, Fx.p(c, ".input.b0"));
        b1 = Fx.u(json, Fx.p(c, ".input.b1"));
        t = Target({
            lower: int24(Fx.i(json, Fx.p(c, ".input.target.lower"))),
            upper: int24(Fx.i(json, Fx.p(c, ".input.target.upper"))),
            coreWeightBps: uint16(Fx.u(json, Fx.p(c, ".input.target.coreWeightBps")))
        });
        sqrtP = uint160(Fx.u(json, Fx.p(c, ".input.sqrtPriceX96")));
        tick = int24(Fx.i(json, Fx.p(c, ".input.tick")));
        spacing = int24(Fx.i(json, Fx.p(c, ".input.spacing")));
    }

    // ------------------------------------------------------------------ properties
    struct FuzzIn {
        uint256 b0;
        uint256 b1;
        int24 tick;
        uint16 core;
        int24 lowerOff;
        int24 width;
        uint8 spacingSel;
        uint32 frac;
    }

    function _spacing(uint8 sel) internal pure returns (int24) {
        uint8 m = sel % 3;
        return m == 0 ? int24(1) : (m == 1 ? int24(10) : int24(60));
    }

    function _bound(FuzzIn memory f) internal pure returns (Target memory t, int24 spacing, uint160 sqrtP, int24 tick) {
        spacing = _spacing(f.spacingSel);
        int24 minU = TickMath.minUsableTick(spacing);
        int24 maxU = TickMath.maxUsableTick(spacing);
        // tick anywhere in the usable range
        tick = int24(bound(int256(f.tick), int256(minU), int256(maxU - 1)));
        // target around the tick, widths in [2 spacings, ~6000 ticks], aligned
        int256 w = bound(int256(f.width), int256(2) * spacing, 6000) / spacing * spacing;
        int256 lo =
            ReshapeLib.floorToSpacing(int24(bound(int256(tick) + f.lowerOff, int256(minU), int256(maxU) - w)), spacing);
        int256 hi = lo + w;
        if (hi > maxU) {
            hi = maxU;
            lo = hi - w;
            lo = lo < minU ? minU : lo;
        }
        t = Target({lower: int24(lo), upper: int24(hi), coreWeightBps: uint16(bound(f.core, 0, 10_000))});
        // exact price: tick boundary plus a fraction of the tick
        uint160 sqLo = TickMath.getSqrtPriceAtTick(tick);
        uint160 sqHi = TickMath.getSqrtPriceAtTick(tick + 1);
        sqrtP = uint160(uint256(sqLo) + (uint256(sqHi - sqLo) * (f.frac % 1000)) / 1000);
    }

    function _totalUp(Leg[3] memory legs, uint8 n, uint160 sqrtP) internal pure returns (uint256 t0, uint256 t1) {
        for (uint8 j; j < n; ++j) {
            (uint256 a, uint256 b) = ValueLib.amountsUpTicks(sqrtP, legs[j].lower, legs[j].upper, legs[j].liquidity);
            t0 += a;
            t1 += b;
        }
    }

    function testFuzz_Reshape_NeverExceedsInventory(FuzzIn memory f) public pure {
        f.b0 = bound(f.b0, 0, 1e30);
        f.b1 = bound(f.b1, 0, 1e30);
        (Target memory t, int24 spacing, uint160 sqrtP, int24 tick) = _bound(f);
        // `bound` of sqrtP may round into the next tick; keep tick consistent with the price
        tick = TickMath.getTickAtSqrtPrice(sqrtP);
        (Leg[3] memory legs, uint8 n, uint256 i0, uint256 i1) = _compute(f.b0, f.b1, t, sqrtP, tick, spacing);
        (uint256 t0, uint256 t1) = _totalUp(legs, n, sqrtP);
        // the PoolManager charges the round-up amounts: they must fit (<= inventory + few wei safety margin)
        assertLe(t0, f.b0 + 3, "token0 overshoot");
        assertLe(t1, f.b1 + 3, "token1 overshoot");
        assertLe(i0, f.b0);
        assertLe(i1, f.b1);
    }

    function testFuzz_Reshape_NoHoleAtCurrentTick(FuzzIn memory f) public pure {
        f.b0 = bound(f.b0, 1e9, 1e30);
        f.b1 = bound(f.b1, 1e9, 1e30);
        f.core = uint16(bound(f.core, 1, 10_000));
        (Target memory t, int24 spacing, uint160 sqrtP, int24 tick) = _bound(f);
        tick = TickMath.getTickAtSqrtPrice(sqrtP);
        // only meaningful when the price is inside the target range
        vm.assume(tick >= t.lower && tick < t.upper);
        (Leg[3] memory legs, uint8 n,,) = _compute(f.b0, f.b1, t, sqrtP, tick, spacing);
        int24 tf = ReshapeLib.floorToSpacing(tick, spacing);
        bool covered;
        for (uint8 j; j < n; ++j) {
            if (legs[j].kind == ReshapeLib.CORE && legs[j].lower == tf && legs[j].upper == tf + spacing) {
                covered = true;
            }
        }
        if (covered) return;
        // No core bucket is only acceptable when its liquidity rounds to zero, computed independently via
        // the periphery LiquidityAmounts math: min(L0max, L1max) * core / 1e4 == 0.
        uint160 sqTf = TickMath.getSqrtPriceAtTick(tf);
        uint160 sqTcu = TickMath.getSqrtPriceAtTick(tf + spacing);
        uint256 l0 = uint256(_refLiq0(sqrtP, sqTcu, f.b0, spacing));
        uint256 l1 = sqrtP > sqTf ? uint256(_refLiq1(sqTf, sqrtP, f.b1, spacing)) : type(uint128).max;
        uint256 m = l0 < l1 ? l0 : l1;
        assertEq((m * t.coreWeightBps) / 10_000, 0, "core leg missing although its liquidity is non-zero");
    }

    function _refLiq0(uint160 a, uint160 b, uint256 amt, int24 sp) internal pure returns (uint256) {
        uint256 inter = FullMath.mulDiv(a, b, 1 << 96);
        uint256 L = FullMath.mulDiv(amt, inter, b - a);
        uint256 cap = Pool.tickSpacingToMaxLiquidityPerTick(sp);
        return L > cap ? cap : L;
    }

    function _refLiq1(uint160 a, uint160 b, uint256 amt, int24 sp) internal pure returns (uint256) {
        uint256 L = FullMath.mulDiv(amt, 1 << 96, b - a);
        uint256 cap = Pool.tickSpacingToMaxLiquidityPerTick(sp);
        return L > cap ? cap : L;
    }

    function testFuzz_Reshape_AlignedLegs(FuzzIn memory f) public pure {
        f.b0 = bound(f.b0, 0, 1e30);
        f.b1 = bound(f.b1, 0, 1e30);
        (Target memory t, int24 spacing, uint160 sqrtP, int24 tick) = _bound(f);
        tick = TickMath.getTickAtSqrtPrice(sqrtP);
        (Leg[3] memory legs, uint8 n,,) = _compute(f.b0, f.b1, t, sqrtP, tick, spacing);
        assertLe(n, 3);
        for (uint8 j; j < n; ++j) {
            assertEq(legs[j].lower % spacing, 0, "lower aligned");
            assertEq(legs[j].upper % spacing, 0, "upper aligned");
            assertLt(legs[j].lower, legs[j].upper);
            assertGe(legs[j].lower, t.lower);
            assertLe(legs[j].upper, t.upper);
            assertGt(legs[j].liquidity, 0);
        }
    }

    // ------------------------------------------------------------------ targeted cases
    function test_Reshape_PriceBelowRange_OnlyToken0() public pure {
        int24 spacing = 10;
        Target memory t = Target({lower: 1000, upper: 2000, coreWeightBps: 10_000});
        int24 tick = 0;
        (Leg[3] memory legs, uint8 n, uint256 i0, uint256 i1) =
            _compute(5e18, 7e18, t, TickMath.getSqrtPriceAtTick(tick), tick, spacing);
        assertEq(n, 1);
        assertEq(legs[0].kind, ReshapeLib.UPPER_WING);
        assertEq(i1, 7e18);
        assertLe(i0, 5);
    }

    function test_Reshape_PriceAboveRange_OnlyToken1() public pure {
        int24 spacing = 10;
        Target memory t = Target({lower: -2000, upper: -1000, coreWeightBps: 10_000});
        int24 tick = 0;
        (Leg[3] memory legs, uint8 n, uint256 i0, uint256 i1) =
            _compute(5e18, 7e18, t, TickMath.getSqrtPriceAtTick(tick), tick, spacing);
        assertEq(n, 1);
        assertEq(legs[0].kind, ReshapeLib.LOWER_WING);
        assertEq(i0, 5e18);
        assertLe(i1, 5);
    }

    function test_Reshape_ZeroCoreWeight_NoCoreLeg() public pure {
        int24 spacing = 10;
        Target memory t = Target({lower: -1000, upper: 1000, coreWeightBps: 0});
        (Leg[3] memory legs, uint8 n,,) = _compute(5e18, 5e18, t, TickMath.getSqrtPriceAtTick(0), 0, spacing);
        assertEq(n, 2);
        for (uint8 j; j < n; ++j) {
            assertTrue(legs[j].kind != ReshapeLib.CORE);
        }
    }

    function test_Reshape_ZeroInventory() public pure {
        Target memory t = Target({lower: -1000, upper: 1000, coreWeightBps: 5000});
        (, uint8 n, uint256 i0, uint256 i1) = _compute(0, 0, t, TickMath.getSqrtPriceAtTick(0), 0, 10);
        assertEq(n, 0);
        assertEq(i0, 0);
        assertEq(i1, 0);
    }

    function test_Reshape_ExtremeTicks() public pure {
        int24 spacing = 60;
        int24 minU = TickMath.minUsableTick(spacing);
        int24 maxU = TickMath.maxUsableTick(spacing);
        Target memory t = Target({lower: minU, upper: maxU, coreWeightBps: 10_000});
        (, uint8 n,,) = _compute(1e30, 1e30, t, TickMath.getSqrtPriceAtTick(minU), minU, spacing);
        assertGt(n, 0);
        (, n,,) = _compute(1e30, 1e30, t, TickMath.getSqrtPriceAtTick(maxU - 1), maxU - 1, spacing);
        assertGt(n, 0);
    }

    function test_Reshape_PriceOnBucketLowerEdge() public pure {
        // sqrtP == sqrt(tf): token1 bound is unbounded, core holds token0 only
        int24 spacing = 10;
        Target memory t = Target({lower: -100, upper: 100, coreWeightBps: 10_000});
        (Leg[3] memory legs, uint8 n,,) = _compute(1e18, 1e18, t, TickMath.getSqrtPriceAtTick(0), 0, spacing);
        assertGt(n, 0);
        assertEq(legs[0].kind, ReshapeLib.CORE);
    }
}
