// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {PythBandProgram} from "../../src/programs/PythBandProgram.sol";
import {MockPyth} from "../../src/mocks/MockPyth.sol";
import {ProgramCtx, Target, Strategy, RegisterParams} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A6.5 — band centered on a Pyth ETH/USD price. The oracle is a mock. No Hermes payload.
contract PythBandTest is TenureFixture {
    bytes32 internal constant ETH_USD = 0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace;
    address internal constant SEPOLIA_PYTH = 0xDd24F84d36BF92C65F92307595335bdFab5Bbd21;
    address internal constant UNICHAIN_PYTH = 0x2880aB155794e7179c9eE2e38200202908C17B43;
    int64 internal constant PX_2500 = 250_000_000_000;
    int32 internal constant EXPO = -8;
    int64 internal constant PX_10000 = 1_000_000_000_000;

    MockPyth internal pyth;
    PythBandProgram internal program;

    function setUp() public override {
        super.setUp();
        createDefaultPool();
        vm.warp(1_000_000);
        pyth = new MockPyth();
        program = new PythBandProgram(address(pyth), ETH_USD);
    }

    function test_WorkedExample_2500Usd() public {
        assertEq(program.ETH_USD(), ETH_USD);
        assertEq(program.SEPOLIA_PYTH(), SEPOLIA_PYTH);
        assertTrue(program.SEPOLIA_PYTH() != UNICHAIN_PYTH);
        assertEq(program.MAX_STALENESS(), 60);
        assertEq(uint256(1e18) / (2500 * 1e6), 400_000_000);

        pyth.setPrice(ETH_USD, PX_2500, EXPO, block.timestamp);
        bytes memory params = program.encodeParams(600, 10_000, 6, 18, true);

        uint256 gasBefore = gasleft();
        (Target memory t, bool upd) = program.computeTarget(PoolId.wrap(0), _ctx(0, 0), params);
        assertLt(gasBefore - gasleft(), 200_000);
        assertTrue(upd);
        assertEq(t.coreWeightBps, 10_000);

        // raw 400_000_000, sqrt price 20_000 * 2^96. Center may be 1 tick off before alignment.
        int24 center = TickMath.getTickAtSqrtPrice(uint160(uint256(20_000) << 96));
        assertEq(int256(center), 198_079);
        assertTrue(_withinOne(t, center), "band is not the 2500 USD tick");
        assertEq(int256(t.lower), 197_470);
        assertEq(int256(t.upper), 198_680);
        assertEq(t.lower % 10, 0);
        assertEq(t.upper % 10, 0);
        assertGt(t.upper, t.lower);
        int256 width = int256(t.upper) - int256(t.lower);
        assertGe(width, 1200);
        assertLe(width, 1218);

        (, bool stay) = program.computeTarget(PoolId.wrap(0), _ctx(t.lower, t.upper), params);
        assertFalse(stay);

        pyth.setPrice(ETH_USD, PX_2500, EXPO, block.timestamp - 60);
        (, bool boundary) = program.computeTarget(PoolId.wrap(0), _ctx(0, 0), params);
        assertTrue(boundary);
    }

    function test_StalePrice_PokeDoesNotMoveTarget() public {
        bytes memory params = program.encodeParams(600, 10_000, 6, 18, true);
        pyth.setPrice(ETH_USD, PX_2500, EXPO, block.timestamp - 61);

        (, bool upd) = program.computeTarget(PoolId.wrap(0), _ctx(0, 0), params);
        assertFalse(upd);

        uint256 id = _register(params);
        Strategy memory beforeS = h.getStrategy(id);
        h.poke(id);
        Strategy memory afterS = h.getStrategy(id);
        assertEq(afterS.target.lower, beforeS.target.lower);
        assertEq(afterS.target.upper, beforeS.target.upper);
        assertEq(afterS.target.coreWeightBps, beforeS.target.coreWeightBps);
        assertEq(afterS.lastTargetAt, beforeS.lastTargetAt);
    }

    function test_FarPrice_UpdatesWhenBandDiffers() public {
        bytes memory params = program.encodeParams(600, 10_000, 6, 18, true);
        pyth.setPrice(ETH_USD, PX_2500, EXPO, block.timestamp);
        (Target memory first, bool firstUpd) = program.computeTarget(PoolId.wrap(0), _ctx(0, 0), params);
        assertTrue(firstUpd);

        pyth.setPrice(ETH_USD, PX_10000, EXPO, block.timestamp);
        (Target memory second, bool upd) = program.computeTarget(PoolId.wrap(0), _ctx(first.lower, first.upper), params);
        assertTrue(upd);
        assertTrue(second.lower != first.lower || second.upper != first.upper);

        int24 center2500 = TickMath.getTickAtSqrtPrice(uint160(uint256(20_000) << 96));
        int24 center10000 = TickMath.getTickAtSqrtPrice(uint160(uint256(10_000) << 96));
        assertTrue(center10000 != center2500);
        assertTrue(_withinOne(second, center10000), "10_000 USD center");
        int256 mid0 = (int256(first.lower) + int256(first.upper)) / 2;
        int256 mid1 = (int256(second.lower) + int256(second.upper)) / 2;
        assertTrue(mid1 != mid0);
    }

    function test_EthIsToken0_InvertsTick() public {
        pyth.setPrice(ETH_USD, PX_2500, EXPO, block.timestamp);
        bytes memory asToken1 = program.encodeParams(600, 10_000, 6, 18, true);
        bytes memory asToken0 = program.encodeParams(600, 10_000, 6, 18, false);

        (Target memory pos, bool upPos) = program.computeTarget(PoolId.wrap(0), _ctx(0, 0), asToken1);
        (Target memory neg, bool upNeg) = program.computeTarget(PoolId.wrap(0), _ctx(0, 0), asToken0);
        assertTrue(upPos);
        assertTrue(upNeg);

        int24 center = TickMath.getTickAtSqrtPrice(uint160(uint256(20_000) << 96));
        assertTrue(_withinOne(pos, center));
        // Reciprocal sqrt floors one tick below -center. Alignment then steps the upper edge by one spacing.
        assertTrue(_withinOne(neg, -center), "inverse tick is not -center within 1");
        assertEq(int256(neg.lower), -198_680);
        assertEq(int256(neg.upper), -197_480);
        assertGt(pos.lower, 0);
        assertLt(neg.upper, 0);

        int256 midP = (int256(pos.lower) + int256(pos.upper)) / 2;
        int256 midN = (int256(neg.lower) + int256(neg.upper)) / 2;
        int256 sum = midP + midN;
        if (sum < 0) sum = -sum;
        assertLe(sum, 20);
    }

    function test_MissingAndNonPositive_NoUpdate() public {
        bytes memory params = program.encodeParams(600, 10_000, 6, 18, true);
        (, bool missing) = program.computeTarget(PoolId.wrap(0), _ctx(0, 0), params);
        assertFalse(missing);

        pyth.setPrice(ETH_USD, 0, EXPO, block.timestamp);
        (, bool zero) = program.computeTarget(PoolId.wrap(0), _ctx(0, 0), params);
        assertFalse(zero);

        pyth.setPrice(ETH_USD, -1, EXPO, block.timestamp);
        (, bool neg) = program.computeTarget(PoolId.wrap(0), _ctx(0, 0), params);
        assertFalse(neg);

        bytes[] memory updateData = new bytes[](0);
        pyth.updatePriceFeeds(updateData);
    }

    function _ctx(int24 lo, int24 hi) internal pure returns (ProgramCtx memory) {
        return ProgramCtx({
            tick: 0,
            valTick: 0,
            sigmaTicksWad: 0,
            curLower: lo,
            curUpper: hi,
            lastTargetAt: 0,
            epochLength: 600,
            tickSpacing: 10
        });
    }

    function _withinOne(Target memory t, int24 center) internal pure returns (bool) {
        for (int256 d = -1; d <= 1; ++d) {
            (int24 lo, int24 hi) = _align(int24(int256(center) + d));
            if (t.lower == lo && t.upper == hi) return true;
        }
        return false;
    }

    function _align(int24 center) internal pure returns (int24 lo, int24 hi) {
        lo = _floorToSpacing(center - 600, 10);
        hi = _ceilToSpacing(center + 600, 10);
        int24 minT = TickMath.MIN_TICK / 10 * 10;
        int24 maxT = TickMath.MAX_TICK / 10 * 10;
        if (lo < minT) lo = minT;
        if (hi > maxT) hi = maxT;
        if (hi <= lo) hi = lo + 10;
    }

    function _floorToSpacing(int24 tick, int24 spacing) internal pure returns (int24) {
        int24 c = tick / spacing;
        if (tick < 0 && tick % spacing != 0) c--;
        return c * spacing;
    }

    function _ceilToSpacing(int24 tick, int24 spacing) internal pure returns (int24) {
        int24 c = tick / spacing;
        if (tick > 0 && tick % spacing != 0) c++;
        return c * spacing;
    }

    function _register(bytes memory params) internal returns (uint256 id) {
        int24 mid = initTick();
        RegisterParams memory p = RegisterParams({
            pool: pid,
            manager: manager1,
            operator: bob,
            program: address(program),
            programParams: params,
            initialTarget: Target({lower: mid - 100, upper: mid + 100, coreWeightBps: 10_000}),
            perfFeeBps: 100,
            gate: address(0),
            backtestHash: bytes32(0),
            claimedAlphaBps: 0,
            claimedDDBps: 0,
            agentId: 0
        });
        vm.prank(manager1);
        id = h.registerStrategy(p);
    }
}
