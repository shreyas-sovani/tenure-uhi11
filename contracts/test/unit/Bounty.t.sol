// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Vm} from "forge-std/Vm.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {PoolConfig} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A6.7 — quote-token tip for a direct `settle` or `roll`. The lazy `afterSwap` roll pays nothing.
contract BountyTest is TenureFixture {
    address internal keeper = makeAddr("keeper");

    /// @dev 100 quote units. USDC has 6 decimals, so this is 100e6, not 100 wei.
    function _units(uint256 whole) internal view returns (uint256) {
        assertEq(usdc.decimals(), 6);
        return whole * (10 ** usdc.decimals());
    }

    function _deposit() internal {
        (uint256 a0, uint256 a1) = usdcWethAmounts(20_000 * USDC_UNIT, 10 ether);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);
    }

    function _quote(bytes32 poolId) internal view returns (address) {
        PoolConfig memory p = h.getPool(poolId);
        return p.quoteIsCurrency0 ? Currency.unwrap(p.key.currency0) : Currency.unwrap(p.key.currency1);
    }

    function test_SettleThenRoll_PaysTheCap() public {
        createDefaultPool();
        assertEq(_quote(pid), address(usdc));
        _deposit();
        uint256 sensor0 = h.getPool(pid).sensorReserve0;
        uint256 sensor1 = h.getPool(pid).sensorReserve1;
        uint64 start = h.getPool(pid).epochStart;
        uint256 cap = _units(100);
        uint256 fund = _units(250);

        vm.prank(curator);
        h.setBountyCap(pid, cap);

        // Open the epoch before the reserve exists, so this roll is not the paid one.
        vm.warp(uint256(start) + 600);
        h.roll(pid);
        assertEq(h.getPool(pid).epoch, 1);

        uint256 aliceUsdc = usdc.balanceOf(alice);
        vm.recordLogs();
        vm.prank(alice);
        h.fundBounty(pid, fund);
        assertEq(usdc.balanceOf(alice), aliceUsdc - fund);
        _assertEvent(vm.getRecordedLogs(), keccak256("BountyFunded(bytes32,address,uint256)"), alice, fund);
        (uint256 reserve, uint256 gotCap) = h.getBounty(pid);
        assertEq(reserve, fund);
        assertEq(gotCap, cap);

        uint256 bobUsdc = usdc.balanceOf(bob);
        uint256 bobWeth = weth.balanceOf(bob);
        vm.expectRevert(ITenureErrors.EpochNotDue.selector);
        vm.prank(bob);
        h.roll(pid);
        assertEq(usdc.balanceOf(bob), bobUsdc);
        (reserve,) = h.getBounty(pid);
        assertEq(reserve, fund);

        vm.recordLogs();
        vm.prank(bob);
        h.settle(defaultId);
        assertEq(usdc.balanceOf(bob), bobUsdc + cap);
        assertEq(weth.balanceOf(bob), bobWeth);
        _assertEvent(vm.getRecordedLogs(), keccak256("BountyPaid(bytes32,address,uint256)"), bob, cap);
        (reserve, gotCap) = h.getBounty(pid);
        assertEq(reserve, fund - cap);
        assertEq(gotCap, cap);

        vm.expectRevert(ITenureErrors.AlreadyObserved.selector);
        vm.prank(bob);
        h.settle(defaultId);
        assertEq(usdc.balanceOf(bob), bobUsdc + cap);
        (reserve,) = h.getBounty(pid);
        assertEq(reserve, fund - cap);

        vm.warp(uint256(start) + 1200);
        uint256 keeperWeth = weth.balanceOf(keeper);
        vm.recordLogs();
        vm.prank(keeper);
        h.roll(pid);
        assertEq(usdc.balanceOf(keeper), cap);
        assertEq(weth.balanceOf(keeper), keeperWeth);
        _assertEvent(vm.getRecordedLogs(), keccak256("BountyPaid(bytes32,address,uint256)"), keeper, cap);
        (reserve, gotCap) = h.getBounty(pid);
        assertEq(reserve, fund - cap - cap);
        assertEq(gotCap, cap);
        assertEq(h.getPool(pid).epoch, 2);
        assertEq(h.getPool(pid).epochLength, 600);
        assertEq(uint256(h.getPool(pid).epochStart), uint256(start) + 1200);
        assertEq(h.getPool(pid).sensorReserve0, sensor0);
        assertEq(h.getPool(pid).sensorReserve1, sensor1);
    }

    function test_ReserveBelowCap_PaysReserveThenZero() public {
        createDefaultPool();
        assertEq(_quote(pid), address(usdc));
        _deposit();
        uint64 start = h.getPool(pid).epochStart;
        uint256 cap = _units(100);
        uint256 fund = _units(40);

        vm.prank(curator);
        h.setBountyCap(pid, cap);
        vm.warp(uint256(start) + 600);
        h.roll(pid);

        vm.prank(alice);
        h.fundBounty(pid, fund);

        uint256 bobUsdc = usdc.balanceOf(bob);
        vm.recordLogs();
        vm.prank(bob);
        h.settle(defaultId);
        assertEq(usdc.balanceOf(bob), bobUsdc + fund);
        _assertEvent(vm.getRecordedLogs(), keccak256("BountyPaid(bytes32,address,uint256)"), bob, fund);
        (uint256 reserve, uint256 gotCap) = h.getBounty(pid);
        assertEq(reserve, 0);
        assertEq(gotCap, cap);

        vm.warp(uint256(start) + 1200);
        vm.recordLogs();
        vm.prank(keeper);
        h.roll(pid);
        assertEq(usdc.balanceOf(keeper), 0);
        assertEq(_countTopic(vm.getRecordedLogs(), keccak256("BountyPaid(bytes32,address,uint256)")), 0);
        assertEq(h.getPool(pid).epoch, 2);

        vm.prank(bob);
        h.settle(defaultId);
        assertEq(usdc.balanceOf(bob), bobUsdc + fund);
        (reserve,) = h.getBounty(pid);
        assertEq(reserve, 0);
        assertEq(h.historyLength(defaultId), 2);
    }

    function test_NonCurator_CannotSetCap() public {
        createDefaultPool();
        uint256 capAmt = _units(100);
        vm.expectRevert(ITenureErrors.NotCurator.selector);
        vm.prank(alice);
        h.setBountyCap(pid, capAmt);
        (uint256 reserve, uint256 cap) = h.getBounty(pid);
        assertEq(reserve, 0);
        assertEq(cap, 0);
    }

    /// @dev Same shape as `RollTest.test_Roll_LazyInAfterSwap`: warp past the epoch, then swap.
    function test_LazyRoll_DoesNotPay() public {
        createDefaultPool();
        _deposit();
        uint256 cap = _units(100);
        uint256 fund = _units(250);
        vm.prank(curator);
        h.setBountyCap(pid, cap);
        vm.prank(alice);
        h.fundBounty(pid, fund);

        vm.warp(block.timestamp + 600);
        vm.roll(block.number + 1);
        vm.recordLogs();
        swapExactIn(true, 1e6);
        assertEq(h.getPool(pid).epoch, 1);
        (uint256 reserve, uint256 gotCap) = h.getBounty(pid);
        assertEq(reserve, fund);
        assertEq(gotCap, cap);
        assertEq(_countTopic(vm.getRecordedLogs(), keccak256("BountyPaid(bytes32,address,uint256)")), 0);
    }

    function test_ZeroFund_Reverts_EmptyReserveSucceeds() public {
        createDefaultPool();
        _deposit();
        uint256 aliceUsdc = usdc.balanceOf(alice);
        vm.expectRevert(ITenureErrors.ZeroAmount.selector);
        vm.prank(alice);
        h.fundBounty(pid, 0);
        assertEq(usdc.balanceOf(alice), aliceUsdc);
        (uint256 reserve, uint256 cap) = h.getBounty(pid);
        assertEq(reserve, 0);
        assertEq(cap, 0);

        uint256 tip = _units(100);
        vm.prank(curator);
        h.setBountyCap(pid, tip);
        uint64 start = h.getPool(pid).epochStart;
        vm.warp(uint256(start) + 600);
        uint256 bobUsdc = usdc.balanceOf(bob);
        vm.prank(bob);
        h.roll(pid);
        vm.prank(bob);
        h.settle(defaultId);
        assertEq(usdc.balanceOf(bob), bobUsdc);
        (reserve, cap) = h.getBounty(pid);
        assertEq(reserve, 0);
        assertEq(cap, tip);
        assertEq(h.getPool(pid).epoch, 1);
        assertEq(h.historyLength(defaultId), 1);
    }

    function _assertEvent(Vm.Log[] memory logs, bytes32 sig, address who, uint256 amt) internal view {
        bytes32 whoTopic = bytes32(uint256(uint160(who)));
        uint256 n;
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter != address(hook) || logs[i].topics.length < 3 || logs[i].topics[0] != sig) continue;
            assertEq(logs[i].topics[1], pid);
            assertEq(logs[i].topics[2], whoTopic);
            assertEq(abi.decode(logs[i].data, (uint256)), amt);
            ++n;
        }
        assertEq(n, 1);
    }

    function _countTopic(Vm.Log[] memory logs, bytes32 sig) internal pure returns (uint256 n) {
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics.length > 0 && logs[i].topics[0] == sig) ++n;
        }
    }
}
