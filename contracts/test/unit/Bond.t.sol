// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TenureFixture} from "../utils/TenureFixture.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {ITenureEvents} from "../../src/interfaces/ITenureEvents.sol";
import {Stage, Strategy, CreateParams, RegisterParams, Target} from "../../src/interfaces/ITenureTypes.sol";
import {ValueLib} from "../../src/libraries/ValueLib.sol";

/// @notice A4.3 — bonded shares stay locked, a slash burns only those shares, and unbond waits out the cooldown.
contract BondTest is TenureFixture {
    function test_Bond_LockedUntilUnbond() public {
        uint256 id = _toSeeded();
        uint256 locked = h.getStrategy(id).bondedShares;
        vm.prank(manager1);
        vm.expectRevert(ITenureErrors.BondLocked.selector);
        h.withdraw(id, locked, 0, 0);

        _settle(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));
        uint256 mgr = h.sharesOf(id, manager1);
        vm.prank(manager1);
        vm.expectRevert(ITenureErrors.BondLocked.selector);
        h.withdraw(id, mgr, 0, 0);

        _settle(id);
        Strategy memory frozen = h.getStrategy(id);
        assertEq(uint256(frozen.stage), uint256(Stage.Frozen));
        mgr = h.sharesOf(id, manager1);
        vm.prank(manager1);
        vm.expectRevert(ITenureErrors.BondLocked.selector);
        h.withdraw(id, mgr, 0, 0);

        vm.prank(alice);
        vm.expectRevert(ITenureErrors.NotManager.selector);
        h.unbond(id);
        vm.prank(manager1);
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.CooldownActive.selector, frozen.unbondAt));
        h.unbond(id);

        vm.warp(frozen.unbondAt);
        vm.expectEmit(true, true, false, true, address(hook));
        emit ITenureEvents.Unbonded(id, manager1, h.getStrategy(id).bondedShares);
        vm.prank(manager1);
        h.unbond(id);
        assertEq(h.getStrategy(id).bondedShares, 0);
        mgr = h.sharesOf(id, manager1);
        vm.prank(manager1);
        h.withdraw(id, mgr, 0, 0);
        assertEq(h.sharesOf(id, manager1), 0);
    }

    function test_invariant_SlashBounded_AndNavPerShareRises() public {
        uint256 id = _toFunded();
        (uint256 a0, uint256 a1) = usdcWethAmounts(2000 * USDC_UNIT, 1 ether);
        vm.prank(alice);
        h.deposit(id, a0, a1, 0);
        uint256 aliceSh = h.sharesOf(id, alice);
        uint256 before = _quoteOut(id, aliceSh);
        uint256 bonded = h.getStrategy(id).bondedShares;

        _settle(id);

        Strategy memory s = h.getStrategy(id);
        uint256 burned = bonded - s.bondedShares;
        assertEq(burned, bonded * 5000 / 10_000);
        assertLe(burned, bonded);
        assertGt(burned, 0);
        assertEq(h.sharesOf(id, alice), aliceSh);
        assertGt(_quoteOut(id, aliceSh), before);
        assertEq(uint256(s.stage), uint256(Stage.Frozen));
        assertEq(h.getStrategy(id).bondedShares, bonded - burned);
    }

    function _quoteOut(uint256 id, uint256 sh) internal view returns (uint256) {
        (uint256 o0, uint256 o1) = h.previewWithdraw(id, sh);
        (, uint160 sqrtP) = h.getValuation(pid);
        return ValueLib.toQuote(o0, o1, sqrtP, quoteIs0);
    }

    function _toSeeded() internal returns (uint256 id) {
        createPoolWith(_params());
        int24 mid = initTick();
        vm.prank(manager1);
        id = h.registerStrategy(
            RegisterParams({
                pool: pid,
                manager: manager1,
                operator: bob,
                program: address(0),
                programParams: "",
                initialTarget: Target({lower: mid - 200, upper: mid + 200, coreWeightBps: 10_000}),
                perfFeeBps: 0,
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
    }

    function _toFunded() internal returns (uint256 id) {
        id = _toSeeded();
        _settle(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));
    }

    function _params() internal view returns (CreateParams memory c) {
        c = defaultParams();
        c.ladder.n1 = 1;
        c.ladder.n2 = 1;
        c.ladder.nMax = 10;
        c.ladder.t1 = 0;
        c.ladder.t2 = 0;
        c.ladder.c1 = 0;
        c.ladder.d1 = 10_000;
        c.ladder.d2 = 10_000;
        c.ladder.dKill = 10_000;
        c.ladder.dSlash = 10_000;
        c.ladder.wKill = 1;
        c.ladder.tKill = 1;
        c.ladder.mEarly = 12;
        c.ladder.slashBps = 5000;
        c.ladder.bondCooldown = 3600;
        c.ladder.bMin = 1000 * USDC_UNIT;
    }

    function _settle(uint256 id) internal {
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(id);
    }
}
