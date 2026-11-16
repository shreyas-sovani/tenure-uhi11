// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {IntentLib} from "../../src/libraries/IntentLib.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {CreateParams, RegisterParams, Strategy, Target, Stage} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A6.4 — a signed target can wait for the next swap, one id per swap, under `LAZY_GAS`.
contract LazyApplyTest is TenureFixture {
    /// @dev Must match `TenureBase.LAZY_GAS`.
    uint256 internal constant LAZY_GAS = 800_000;

    uint256 internal opKey = 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d;
    address internal op;

    function setUp() public override {
        super.setUp();
        op = vm.addr(opKey);
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(500_000 * USDC_UNIT, 250 ether);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);
    }

    function test_QueueThenSwap_AppliesAndClears() public {
        int24 mid = initTick();
        Target memory initial = Target({lower: mid - 60, upper: mid + 60, coreWeightBps: 10_000});
        uint256 id = _register(initial);
        Target memory queued = Target({lower: mid - 200, upper: mid + 200, coreWeightBps: 5000});

        _queue(id, queued, 1);

        Strategy memory before = h.getStrategy(id);
        assertEq(before.target.lower, initial.lower);
        assertEq(before.target.upper, initial.upper);
        assertEq(before.nonce, 1);
        assertEq(before.lastTargetAt, 0);

        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.BadNonce.selector, uint64(2), uint64(1)));
        _submit(id, queued, 1);

        _swap();

        _assertApplied(id, queued);
        assertEq(h.getStrategy(id).lastTargetAt, uint64(block.timestamp));
        vm.expectRevert(ITenureErrors.NothingQueued.selector);
        h.reapply(id);
    }

    function test_TwoQueued_SwapAppliesFirst_ReapplySecond() public {
        int24 mid = initTick();
        Target memory initial = Target({lower: mid - 60, upper: mid + 60, coreWeightBps: 10_000});
        uint256 first = _register(initial);
        uint256 second = _register(initial);
        Target memory q1 = Target({lower: mid - 200, upper: mid + 200, coreWeightBps: 5000});
        Target memory q2 = Target({lower: mid - 300, upper: mid + 100, coreWeightBps: 5000});
        _queue(first, q1, 1);
        _queue(second, q2, 1);

        _swap();

        _assertApplied(first, q1);
        Strategy memory still = h.getStrategy(second);
        assertEq(still.target.lower, initial.lower);
        assertEq(still.target.upper, initial.upper);
        assertEq(still.lastTargetAt, 0);

        h.reapply(second);
        _assertApplied(second, q2);
        vm.expectRevert(ITenureErrors.NothingQueued.selector);
        h.reapply(second);
        _assertApplied(first, q1);
    }

    /// @dev A failed in-swap apply must not be attempted again on the next swap. `reapply` still applies it.
    function test_FailedLazyApply_SkippedUntilReapply() public {
        int24 mid = initTick();
        Target memory initial = Target({lower: mid - 60, upper: mid + 60, coreWeightBps: 10_000});
        uint256 id = _register(initial);
        Target memory queued = Target({lower: mid - 200, upper: mid + 200, coreWeightBps: 5000});
        _queue(id, queued, 1);

        // The PoolManager is not unlocked, so the reshape inside `beforeSwap` reverts and the stipend call fails.
        SwapParams memory sp =
            SwapParams({zeroForOne: true, amountSpecified: -1, sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1});
        vm.prank(address(manager));
        hook.beforeSwap(address(this), poolKey, sp, "");
        assertEq(h.getStrategy(id).target.lower, initial.lower);

        _swap();
        assertEq(h.getStrategy(id).target.lower, initial.lower);
        assertEq(h.getStrategy(id).lastTargetAt, 0);

        h.reapply(id);
        _assertApplied(id, queued);
    }

    /// @dev Replacing a queued id must not push it again, or the next swap would spend its one apply on a stale copy.
    function test_Queue_ReplaceDoesNotEnqueueTwice() public {
        int24 mid = initTick();
        Target memory initial = Target({lower: mid - 60, upper: mid + 60, coreWeightBps: 10_000});
        uint256 id = _register(initial);
        uint256 other = _register(initial);
        Target memory first = Target({lower: mid - 120, upper: mid + 120, coreWeightBps: 5000});
        Target memory replaced = Target({lower: mid - 200, upper: mid + 200, coreWeightBps: 5000});
        Target memory second = Target({lower: mid - 300, upper: mid + 100, coreWeightBps: 5000});

        _queue(id, first, 1);
        _queue(id, replaced, 2);
        _queue(other, second, 1);
        assertEq(h.getStrategy(id).target.lower, initial.lower);
        assertEq(h.getStrategy(id).nonce, 2);

        _swap();
        _assertApplied(id, replaced);
        assertEq(h.getStrategy(other).target.lower, initial.lower);

        _swap();
        _assertApplied(other, second);
        vm.expectRevert(ITenureErrors.NothingQueued.selector);
        h.reapply(id);
    }

    function test_LazyApply_MarginalSwapGas() public {
        int24 mid = initTick();
        Target memory initial = Target({lower: mid - 60, upper: mid + 60, coreWeightBps: 10_000});
        uint256 id = _register(initial);
        Target memory queued = Target({lower: mid - 200, upper: mid + 200, coreWeightBps: 5000});

        _swap();
        uint256 empty = _swapGas();
        _queue(id, queued, 1);
        uint256 applied = _swapGas();

        _assertApplied(id, queued);
        uint256 delta = applied > empty ? applied - empty : 0;
        assertLe(delta, LAZY_GAS + 40_000, "marginal gas");
    }

    function test_LazyApply_FundedThreeLegFits() public {
        CreateParams memory c = defaultParams();
        c.ladder.n1 = 1;
        c.ladder.n2 = 1;
        c.ladder.nMax = 10;
        c.ladder.t1 = 0;
        c.ladder.t2 = 0;
        c.ladder.c1 = 0;
        c.ladder.d1 = 10_000;
        c.ladder.d2 = 10_000;
        c.ladder.dKill = 10_000;
        c.ladder.bMin = 1000 * USDC_UNIT;
        c.tickSpacing = 1;
        createPoolWith(c);
        (uint256 d0, uint256 d1) = usdcWethAmounts(500_000 * USDC_UNIT, 250 ether);
        vm.prank(alice);
        h.deposit(defaultId, d0, d1, 0);

        int24 mid = initTick();
        Target memory initial = Target({lower: mid - 600, upper: mid + 600, coreWeightBps: 10_000});
        vm.prank(manager1);
        uint256 id = h.registerStrategy(
            RegisterParams({
                pool: pid,
                manager: manager1,
                operator: op,
                program: address(0),
                programParams: "",
                initialTarget: initial,
                perfFeeBps: 100,
                gate: address(0),
                backtestHash: bytes32(0),
                claimedAlphaBps: 0,
                claimedDDBps: 0,
                agentId: 0
            })
        );
        _settle(id);
        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(manager1);
        h.postBond(id, a0, a1);
        _settle(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));

        Target memory queued = Target({lower: mid - 480, upper: mid + 480, coreWeightBps: 5000});
        _queue(id, queued, 1);
        assertEq(h.getStrategy(id).target.lower, initial.lower);

        _swap();
        _assertApplied(id, queued);
        vm.expectRevert(ITenureErrors.NothingQueued.selector);
        h.reapply(id);
    }

    function _assertApplied(uint256 id, Target memory t) internal view {
        Strategy memory s = h.getStrategy(id);
        assertEq(s.target.lower, t.lower, "lower");
        assertEq(s.target.upper, t.upper, "upper");
        assertEq(uint256(s.target.coreWeightBps), uint256(t.coreWeightBps), "core");
        assertEq(uint256(s.legCount), 3, "3 legs");
        int24 lo = type(int24).max;
        int24 hi = type(int24).min;
        for (uint8 i; i < s.legCount; ++i) {
            assertGe(s.legs[i].lower, t.lower, "leg inside");
            assertLe(s.legs[i].upper, t.upper, "leg inside");
            if (s.legs[i].lower < lo) lo = s.legs[i].lower;
            if (s.legs[i].upper > hi) hi = s.legs[i].upper;
        }
        assertEq(lo, t.lower, "leg lower");
        assertEq(hi, t.upper, "leg upper");
    }

    function _register(Target memory initial) internal returns (uint256 id) {
        vm.prank(manager1);
        id = h.registerStrategy(
            RegisterParams({
                pool: pid,
                manager: manager1,
                operator: op,
                program: address(0),
                programParams: "",
                initialTarget: initial,
                perfFeeBps: 100,
                gate: address(0),
                backtestHash: bytes32(0),
                claimedAlphaBps: 0,
                claimedDDBps: 0,
                agentId: 0
            })
        );
    }

    function _queue(uint256 id, Target memory t, uint64 nonce) internal {
        uint64 deadline = uint64(block.timestamp + 1 days);
        bytes32 dig =
            IntentLib.digest(block.chainid, address(hook), id, t.lower, t.upper, t.coreWeightBps, nonce, deadline);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(opKey, dig);
        h.queueTarget(id, t, nonce, deadline, abi.encodePacked(r, s, v));
    }

    function _submit(uint256 id, Target memory t, uint64 nonce) internal {
        uint64 deadline = uint64(block.timestamp + 1 days);
        bytes32 dig =
            IntentLib.digest(block.chainid, address(hook), id, t.lower, t.upper, t.coreWeightBps, nonce, deadline);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(opKey, dig);
        h.submitTarget(id, t, nonce, deadline, abi.encodePacked(r, s, v));
    }

    function _swap() internal {
        vm.roll(block.number + 1);
        swapExactIn(true, _amount());
    }

    function _swapGas() internal returns (uint256 used) {
        vm.roll(block.number + 1);
        uint256 amount = _amount();
        uint256 g0 = gasleft();
        swapExactIn(true, amount);
        used = g0 - gasleft();
    }

    function _amount() internal view returns (uint256) {
        return token0 == weth ? 0.01 ether : 100 * USDC_UNIT;
    }

    function _settle(uint256 id) internal {
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(id);
    }
}
