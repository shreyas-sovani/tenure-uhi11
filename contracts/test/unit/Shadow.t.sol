// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TenureFixture} from "../utils/TenureFixture.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {
    RegisterParams,
    Target,
    Strategy,
    Leg,
    PoolConfig,
    Observation,
    CreateParams,
    Stage
} from "../../src/interfaces/ITenureTypes.sol";
import {ValueLib} from "../../src/libraries/ValueLib.sol";
import {BenchmarkLib} from "../../src/libraries/BenchmarkLib.sol";
import {IntentLib} from "../../src/libraries/IntentLib.sol";

/// @notice A3.4 — virtual Shadow inventory, 1-wei sensors, and settlement. A3.5 — active-liquidity sample.
contract ShadowTest is TenureFixture {
    uint256 internal opKey = 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d;

    function setUp() public override {
        super.setUp();
        createDefaultPool();
    }

    function test_Shadow_SeedsVirtualInventoryAndOneWeiSensors() public {
        PoolConfig memory before = h.getPool(pid);
        vm.prank(manager1);
        uint256 id = h.registerStrategy(_params(manager1, vm.addr(opKey)));
        Strategy memory s = h.getStrategy(id);

        assertEq(uint256(s.stage), uint256(Stage.Shadow));
        assertEq(s.totalShares, 1);
        assertGt(s.legCount, 0);
        assertGt(s.cp.lActive, 0);
        (uint256 nav, uint256 perShare, uint256 bench,) = h.getStrategyNAV(id);
        assertGt(nav, 0);
        assertEq(perShare, nav * 1e18);
        assertApproxEqRel(bench, nav, 0.01e18);

        uint256 spent0 = before.sensorReserve0 - h.getPool(pid).sensorReserve0;
        uint256 spent1 = before.sensorReserve1 - h.getPool(pid).sensorReserve1;
        assertGt(spent0 + spent1, 0);
        _assertSensors(id, s, 1);
    }

    function test_Shadow_RetargetMovesSensorsAndRetireClearsThem() public {
        address op = vm.addr(opKey);
        vm.prank(manager1);
        uint256 id = h.registerStrategy(_params(manager1, op));
        Strategy memory first = h.getStrategy(id);

        vm.warp(block.timestamp + 61);
        Target memory next = _band(initTick() + 200);
        _submit(id, next, 1, uint64(block.timestamp + 1 days), opKey);
        Strategy memory moved = h.getStrategy(id);
        assertEq(moved.target.lower, next.lower);
        _assertSensors(id, moved, 1);
        bool cleared;
        for (uint8 i; i < first.legCount; ++i) {
            if (_stillLeg(moved, first.legs[i].lower, first.legs[i].upper)) continue;
            (uint128 oldLiq,,) = _sensor(id, i, first.legs[i].lower, first.legs[i].upper);
            assertEq(oldLiq, 0);
            cleared = true;
        }
        assertTrue(cleared, "a sensor stayed on a range the target left");

        PoolConfig memory mid = h.getPool(pid);
        uint256 reserve = mid.quoteIsCurrency0 ? mid.sensorReserve0 : mid.sensorReserve1;
        vm.prank(manager1);
        h.retire(id);
        Strategy memory gone = h.getStrategy(id);
        assertEq(uint256(gone.stage), uint256(Stage.Retired));
        assertEq(gone.legCount, 0);
        assertEq(gone.idle0, 0);
        assertEq(gone.idle1, 0);
        _assertSensors(id, moved, 0);
        PoolConfig memory afterR = h.getPool(pid);
        uint256 reserveAfter = afterR.quoteIsCurrency0 ? afterR.sensorReserve0 : afterR.sensorReserve1;
        assertGe(reserveAfter, reserve + 2.5e6);
    }

    function test_Shadow_SettleOncePerEpoch_AumIsZero() public {
        vm.prank(manager1);
        uint256 id = h.registerStrategy(_params(manager1, vm.addr(opKey)));
        vm.expectRevert(ITenureErrors.AlreadyObserved.selector);
        h.settle(id);

        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(id);

        assertEq(h.historyLength(id), 1);
        Observation[] memory w = h.getHistory(id, 0, 1);
        assertEq(w[0].epoch, 1);
        assertGt(w[0].nav, 0);
        assertEq(w[0].aum, 0);
        assertEq(uint256(w[0].S), uint256(w[0].nav) * 1e18);
        assertGt(h.getStrategy(id).cp.lActive, 0);

        vm.expectRevert(ITenureErrors.AlreadyObserved.selector);
        h.settle(id);
    }

    function test_Shadow_MatchesRealTwinUnderFlow() public {
        CreateParams memory c = defaultParams();
        c.exclusive = false;
        c.tickSpacing = 60;
        c.policy.minWidth = 60;
        c.policy.maxWidth = 6000;
        bytes32 open = createPoolWith(c);

        int24 mid = initTick();
        vm.startPrank(bob);
        token0.approve(address(modifyLiquidityRouter), type(uint256).max);
        token1.approve(address(modifyLiquidityRouter), type(uint256).max);
        modifyLiquidityRouter.modifyLiquidity(
            poolKey,
            ModifyLiquidityParams({
                tickLower: mid - 1920, tickUpper: mid + 1920, liquidityDelta: 1e15, salt: bytes32("lp")
            }),
            ""
        );
        vm.stopPrank();

        RegisterParams memory reg = _params(manager1, vm.addr(opKey));
        reg.pool = open;
        reg.initialTarget = Target({lower: mid - 600, upper: mid + 600, coreWeightBps: 10_000});
        vm.prank(manager1);
        uint256 id = h.registerStrategy(reg);
        Strategy memory s = h.getStrategy(id);
        _mintTwins(id, s);

        for (uint256 i; i < 500; ++i) {
            uint256 salt = uint256(keccak256(abi.encode(i)));
            bool zeroForOne = salt % 2 == 0;
            vm.roll(block.number + 1);
            try this.doSwap(zeroForOne, _size(zeroForOne, salt)) {} catch {}
        }

        (, uint160 sqrtP) = h.getValuation(open);
        uint256 shadowLegs = _shadowLegQuote(id, sqrtP);
        uint256 twin = _twinQuote(id, h.getStrategy(id), sqrtP);
        assertGt(twin, 0);
        assertApproxEqRel(shadowLegs, twin, 1e12); // 1e-6 relative
    }

    function doSwap(bool zeroForOne, uint256 amountIn) external {
        swapExactIn(zeroForOne, amountIn);
    }

    function _assertSensors(uint256 id, Strategy memory s, uint128 want) internal view {
        for (uint8 i; i < s.legCount; ++i) {
            if (want == 1 && s.legs[i].liquidity == 0) continue;
            (uint128 liq,,) = _sensor(id, i, s.legs[i].lower, s.legs[i].upper);
            if (want == 1 && s.legs[i].liquidity == 0) continue;
            if (want == 0 && (s.legs[i].lower == 0 && s.legs[i].upper == 0)) continue;
            assertEq(liq, want, "sensor liquidity");
        }
    }

    function _sensor(uint256 id, uint8 i, int24 lo, int24 hi)
        internal
        view
        returns (uint128 liq, uint256 f0, uint256 f1)
    {
        return StateLibrary.getPositionInfo(
            manager, PoolId.wrap(pid), address(hook), lo, hi, bytes32((id << 8) | uint256(i))
        );
    }

    function _mintTwins(uint256 id, Strategy memory s) internal {
        vm.startPrank(alice);
        token0.approve(address(modifyLiquidityRouter), type(uint256).max);
        token1.approve(address(modifyLiquidityRouter), type(uint256).max);
        for (uint8 i; i < s.legCount; ++i) {
            if (s.legs[i].liquidity == 0) continue;
            modifyLiquidityRouter.modifyLiquidity(
                poolKey,
                ModifyLiquidityParams({
                    tickLower: s.legs[i].lower,
                    tickUpper: s.legs[i].upper,
                    liquidityDelta: int256(uint256(s.legs[i].liquidity)),
                    salt: bytes32(uint256(id) << 8 | i)
                }),
                ""
            );
        }
        vm.stopPrank();
    }

    function _shadowLegQuote(uint256 id, uint160 sqrtP) internal view returns (uint256) {
        Strategy memory s = h.getStrategy(id);
        (uint256 nav,,,) = h.getStrategyNAV(id);
        uint256 idle = ValueLib.toQuote(s.idle0, s.idle1, sqrtP, quoteIs0);
        return nav - idle;
    }

    function _twinQuote(uint256 id, Strategy memory s, uint160 sqrtP) internal view returns (uint256 q) {
        for (uint8 i; i < s.legCount; ++i) {
            Leg memory l = s.legs[i];
            if (l.liquidity == 0) continue;
            (uint256 a0, uint256 a1) = ValueLib.amountsDownTicks(sqrtP, l.lower, l.upper, l.liquidity);
            (uint256 g0, uint256 g1) = StateLibrary.getFeeGrowthInside(manager, PoolId.wrap(pid), l.lower, l.upper);
            (, uint256 snap0, uint256 snap1) = StateLibrary.getPositionInfo(
                manager,
                PoolId.wrap(pid),
                address(modifyLiquidityRouter),
                l.lower,
                l.upper,
                bytes32(uint256(id) << 8 | i)
            );
            a0 += BenchmarkLib.feeDelta(l.liquidity, g0, snap0);
            a1 += BenchmarkLib.feeDelta(l.liquidity, g1, snap1);
            q += ValueLib.toQuote(a0, a1, sqrtP, quoteIs0);
        }
    }

    function _stillLeg(Strategy memory s, int24 lo, int24 hi) internal pure returns (bool) {
        for (uint8 j; j < s.legCount; ++j) {
            if (s.legs[j].lower == lo && s.legs[j].upper == hi && s.legs[j].liquidity != 0) return true;
        }
        return false;
    }

    function _params(address mgr, address operator_) internal view returns (RegisterParams memory p) {
        p = RegisterParams({
            pool: pid,
            manager: mgr,
            operator: operator_,
            program: address(0),
            programParams: "",
            initialTarget: _band(initTick()),
            perfFeeBps: 100,
            gate: address(0),
            backtestHash: bytes32(0),
            claimedAlphaBps: 0,
            claimedDDBps: 0,
            agentId: 0
        });
    }

    function _band(int24 mid) internal pure returns (Target memory) {
        return Target({lower: mid - 100, upper: mid + 100, coreWeightBps: 10_000});
    }

    function _submit(uint256 id, Target memory t, uint64 nonce, uint64 deadline, uint256 key) internal {
        bytes32 dig =
            IntentLib.digest(block.chainid, address(hook), id, t.lower, t.upper, t.coreWeightBps, nonce, deadline);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, dig);
        h.submitTarget(id, t, nonce, deadline, abi.encodePacked(r, s, v));
    }

    function _size(bool zeroForOne, uint256 salt) internal view returns (uint256) {
        uint256 unit = zeroForOne
            ? (token0 == weth ? 0.02 ether : 50 * USDC_UNIT)
            : (token1 == weth ? 0.02 ether : 50 * USDC_UNIT);
        return unit * (1 + (salt % 3));
    }
}
