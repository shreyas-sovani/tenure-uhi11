// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {StdInvariant} from "forge-std/StdInvariant.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";

/// @notice I9 — gas of `roll` stays bounded no matter how the handler sequences warps.
contract RollInvariantTest is StdInvariant, TenureFixture {
    uint256 internal maxRollGas;
    uint256 internal constant ROLL_GAS_BOUND = 80_000;

    function setUp() public override {
        super.setUp();
        createDefaultPool();
        bytes4[] memory selectors = new bytes4[](1);
        selectors[0] = this.handlerRoll.selector;
        targetContract(address(this));
        targetSelector(FuzzSelector({addr: address(this), selectors: selectors}));
    }

    function handlerRoll(uint256 steps) public {
        steps = bound(steps, 1, 20);
        vm.warp(block.timestamp + 600 * steps);
        uint256 g0 = gasleft();
        h.roll(pid);
        uint256 used = g0 - gasleft();
        if (used > maxRollGas) maxRollGas = used;
    }

    function invariant_RollBounded() public view {
        assertLe(maxRollGas, ROLL_GAS_BOUND);
    }
}
