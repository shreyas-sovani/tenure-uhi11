// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {StdInvariant} from "forge-std/StdInvariant.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {Stage, Strategy, CreateParams, RegisterParams, Target} from "../../src/interfaces/ITenureTypes.sol";

/// @notice I4 — a manager cannot withdraw through the bonded balance. I5 is asserted beside the slash unit test,
///         because a random handler does not reliably cross the kill threshold.
contract BondInvariantTest is StdInvariant, TenureFixture {
    function setUp() public override {
        super.setUp();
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
        createPoolWith(c);
        int24 mid = initTick();
        vm.prank(manager1);
        uint256 id = h.registerStrategy(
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
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(id);
        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(manager1);
        h.postBond(id, a0, a1);

        bytes4[] memory selectors = new bytes4[](1);
        selectors[0] = this.handlerManagerWithdraw.selector;
        targetContract(address(this));
        targetSelector(FuzzSelector({addr: address(this), selectors: selectors}));
    }

    function handlerManagerWithdraw(uint256 sh) public {
        uint256 n = h.nextStrategyId();
        for (uint256 id = 1; id < n; ++id) {
            if (h.getStrategy(id).stage != Stage.Seeded && h.getStrategy(id).stage != Stage.Funded) continue;
            uint256 bal = h.sharesOf(id, manager1);
            if (bal == 0) continue;
            sh = bound(sh, 1, bal);
            vm.prank(manager1);
            try h.withdraw(id, sh, 0, 0) {} catch {}
        }
    }

    function invariant_BondLocked() public view {
        uint256 n = h.nextStrategyId();
        for (uint256 id = 1; id < n; ++id) {
            Strategy memory s = h.getStrategy(id);
            if (s.bondedShares == 0) continue;
            assertGe(h.sharesOf(id, s.manager), s.bondedShares);
        }
    }
}
