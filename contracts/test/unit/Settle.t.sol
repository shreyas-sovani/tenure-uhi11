// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TenureFixture} from "../utils/TenureFixture.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {ITenureEvents} from "../../src/interfaces/ITenureEvents.sol";
import {Observation, Stage, LadderProgress} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A2.6 — one observation per settle, including when several epochs were skipped.
contract SettleTest is TenureFixture {
    function setUp() public override {
        super.setUp();
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(20_000 * USDC_UNIT, 10 ether);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);
    }

    function test_Settle_OncePerEpoch() public {
        vm.expectRevert(ITenureErrors.AlreadyObserved.selector);
        h.settle(defaultId);

        _roll(1);
        vm.expectEmit(true, false, false, false, address(hook));
        emit ITenureEvents.Settled(defaultId, 1, 0, 0, 0, 0, 0, 0, 0);
        h.settle(defaultId);

        assertEq(h.historyLength(defaultId), 1);
        Observation[] memory w = h.getHistory(defaultId, 0, 10);
        assertEq(w.length, 1);
        assertEq(w[0].epoch, 1);
        assertGt(w[0].S, 0);
        assertGt(w[0].nav, 0);

        vm.expectRevert(ITenureErrors.AlreadyObserved.selector);
        h.settle(defaultId);

        _roll(1);
        h.settle{gas: 800_000}(defaultId);
        assertEq(h.historyLength(defaultId), 2);
        Observation[] memory second = h.getHistory(defaultId, 1, 1);
        assertEq(second.length, 1);
        assertEq(second[0].epoch, 2);
        assertEq(h.getHistory(defaultId, 5, 1).length, 0);

        LadderProgress memory prog = h.getLadderProgress(defaultId);
        assertEq(uint256(prog.stage), uint256(Stage.Funded));
        assertEq(prog.n, 2);
        assertLe(prog.maxDDBps, 10_000);
    }

    function test_Settle_MultiEpochGapIsOneObservation() public {
        _roll(3);
        h.settle(defaultId);
        assertEq(h.historyLength(defaultId), 1);
        Observation[] memory w = h.getHistory(defaultId, 0, 5);
        assertEq(w.length, 1);
        assertEq(w[0].epoch, 3);
        assertEq(h.getPool(pid).epoch, 3);
    }

    function _roll(uint256 n) internal {
        uint256 t0 = block.timestamp;
        for (uint256 i; i < n; ++i) {
            vm.warp(t0 + 600 * (i + 1));
            h.roll(pid);
        }
    }
}
