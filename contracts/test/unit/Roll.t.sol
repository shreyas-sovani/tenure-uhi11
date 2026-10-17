// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TenureFixture} from "../utils/TenureFixture.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {ITenureEvents} from "../../src/interfaces/ITenureEvents.sol";
import {PoolConfig} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A2.3 — permissionless O(1) epoch roll, including the lazy `afterSwap` path.
contract RollTest is TenureFixture {
    function test_Roll_NotDueReverts() public {
        createDefaultPool();
        vm.expectRevert(ITenureErrors.EpochNotDue.selector);
        h.roll(pid);
    }

    function test_Roll_IsPermissionlessAndEmits() public {
        createDefaultPool();
        vm.warp(block.timestamp + 600);
        (int24 val,) = h.getValuation(pid);
        vm.expectEmit(true, false, false, true, address(hook));
        emit ITenureEvents.EpochRolled(pid, 1, val);
        vm.prank(bob);
        h.roll(pid);
        assertEq(h.getPool(pid).epoch, 1);
    }

    function test_Roll_GapCountsAsOneEpoch() public {
        createDefaultPool();
        uint64 start = h.getPool(pid).epochStart;
        vm.warp(uint256(start) + 600 * 3);
        h.roll(pid);
        PoolConfig memory p = h.getPool(pid);
        assertEq(p.epoch, 1);
        assertEq(p.epochStart, start + 1800);
    }

    function test_Roll_LazyInAfterSwap() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(20_000 * USDC_UNIT, 10 ether);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);

        vm.warp(block.timestamp + 600);
        vm.roll(block.number + 1);
        vm.expectEmit(true, false, false, false, address(hook));
        emit ITenureEvents.EpochRolled(pid, 1, 0);
        swapExactIn(true, 1e6);
        assertEq(h.getPool(pid).epoch, 1);
    }

    /// @dev `roll` does not walk the strategy list. Gas with the array length forced to 50 stays within 5% of
    ///      the one-strategy roll (the list is not read; a later loop would blow this bound).
    function test_Roll_IsO1_WithManyStrategies() public {
        createDefaultPool();
        // Absolute warps: a later `block.timestamp + 600` can observe a stale timestamp after `vm.warp`.
        uint256 t0 = block.timestamp;
        vm.warp(t0 + 600);
        h.roll(pid); // warm the pool slot

        vm.warp(t0 + 1200);
        uint256 one = _rollGas();

        _setStrategyArrayLength(50);
        assertEq(h.getPoolStrategies(pid).length, 50);

        vm.warp(t0 + 1800);
        uint256 many = _rollGas();

        uint256 diff = one > many ? one - many : many - one;
        assertLe(diff * 20, one, "roll gas scaled with strategy count");
    }

    function _rollGas() internal returns (uint256 used) {
        uint256 g0 = gasleft();
        h.roll(pid);
        used = g0 - gasleft();
    }

    /// @dev `poolStrategyIds` is the third TenureBase slot (0 pools, 1 poolIdList, 2 poolStrategyIds).
    function _setStrategyArrayLength(uint256 n) internal {
        bytes32 slot = keccak256(abi.encode(pid, uint256(2)));
        vm.store(address(hook), slot, bytes32(n));
    }
}
