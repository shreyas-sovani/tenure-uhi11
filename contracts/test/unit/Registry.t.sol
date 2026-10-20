// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TenureFixture} from "../utils/TenureFixture.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {ITenureEvents} from "../../src/interfaces/ITenureEvents.sol";
import {RegisterParams, Target, Strategy, Stage, PoolConfig} from "../../src/interfaces/ITenureTypes.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";

/// @notice A3.1 — shadow registration bond, fee delay, gate, retire, pause.
contract RegistryTest is TenureFixture {
    function setUp() public override {
        super.setUp();
        createDefaultPool();
    }

    function test_Register_PaysBondAndEmits() public {
        uint256 beforeBal = usdc.balanceOf(manager1);
        uint256 beforeClaims = _quoteClaims();
        vm.expectEmit(true, true, true, true, address(hook));
        emit ITenureEvents.StrategyRegistered(2, pid, manager1, address(0), 100);
        vm.prank(manager1);
        uint256 id = h.registerStrategy(_params(100));
        assertEq(id, 2);
        Strategy memory s = h.getStrategy(id);
        assertEq(uint256(s.stage), uint256(Stage.Shadow));
        assertEq(s.manager, manager1);
        assertEq(s.operator, bob);
        assertEq(s.fee.perfFeeBps, 100);
        assertEq(usdc.balanceOf(manager1), beforeBal - 25 * USDC_UNIT);
        // The 1-wei sensor can consume 1 quote wei from claims. The bond itself is exact.
        assertApproxEqAbs(_quoteClaims(), beforeClaims + 25 * USDC_UNIT, 2);
    }

    function test_Register_RejectsStrangerAndFeeCapAndCrowd() public {
        RegisterParams memory p = _params(100);
        p.manager = manager1;
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.NotManager.selector);
        h.registerStrategy(p);

        p = _params(3001);
        vm.prank(manager1);
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.FeeAboveCap.selector, uint16(3001)));
        h.registerStrategy(p);

        for (uint256 i; i < 8; ++i) {
            vm.prank(manager1);
            h.registerStrategy(_params(100));
        }
        vm.prank(manager1);
        vm.expectRevert(ITenureErrors.TooManyShadows.selector);
        h.registerStrategy(_params(100));
    }

    function test_SetOperator_SetGate_SetFee() public {
        vm.prank(manager1);
        uint256 id = h.registerStrategy(_params(100));

        vm.prank(alice);
        vm.expectRevert(ITenureErrors.NotManager.selector);
        h.setOperator(id, alice);

        vm.expectEmit(true, false, false, true, address(hook));
        emit ITenureEvents.OperatorSet(id, alice);
        vm.prank(manager1);
        h.setOperator(id, alice);
        assertEq(h.getStrategy(id).operator, alice);

        vm.expectEmit(true, false, false, true, address(hook));
        emit ITenureEvents.GateSet(id, bob);
        vm.prank(manager1);
        h.setGate(id, bob);
        assertEq(h.getStrategy(id).gate, bob);

        vm.prank(manager1);
        h.retire(id);
        vm.prank(manager1);
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.WrongStage.selector, Stage.Retired));
        h.setGate(id, alice);
        vm.prank(manager1);
        uint256 id2 = h.registerStrategy(_params(100));
        id = id2;

        vm.prank(manager1);
        h.setFee(id, 50);
        assertEq(h.getStrategy(id).fee.perfFeeBps, 50);

        vm.expectEmit(true, false, false, true, address(hook));
        emit ITenureEvents.FeeSet(id, 200, 1);
        vm.prank(manager1);
        h.setFee(id, 200);
        assertEq(h.getStrategy(id).fee.perfFeeBps, 50);
        assertEq(h.getStrategy(id).fee.pendingFeeBps, 200);
        assertEq(h.getStrategy(id).fee.pendingFeeEpoch, 1);

        vm.warp(block.timestamp + 600);
        h.roll(pid);
        vm.prank(manager1);
        h.setOperator(id, bob);
        assertEq(h.getStrategy(id).fee.perfFeeBps, 200);
        assertEq(h.getStrategy(id).fee.pendingFeeEpoch, 0);
    }

    function test_Retire_ReturnsBondMinusBurn() public {
        vm.prank(manager1);
        uint256 id = h.registerStrategy(_params(100));
        uint256 bal = usdc.balanceOf(manager1);
        uint256 reserve =
            h.getPool(pid).quoteIsCurrency0 ? h.getPool(pid).sensorReserve0 : h.getPool(pid).sensorReserve1;

        vm.expectEmit(true, false, false, true, address(hook));
        emit ITenureEvents.Retired(id);
        vm.prank(manager1);
        h.retire(id);

        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Retired));
        assertEq(usdc.balanceOf(manager1), bal + 22.5e6);
        PoolConfig memory cfg = h.getPool(pid);
        uint256 reserveAfter = cfg.quoteIsCurrency0 ? cfg.sensorReserve0 : cfg.sensorReserve1;
        assertEq(reserveAfter, reserve + 2.5e6);

        vm.prank(manager1);
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.WrongStage.selector, Stage.Retired));
        h.retire(id);
    }

    function test_PauseDeposits_CuratorOnly() public {
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.NotCurator.selector);
        h.pauseDeposits(pid, true);

        vm.expectEmit(true, false, false, true, address(hook));
        emit ITenureEvents.DepositsPaused(pid, true);
        vm.prank(curator);
        h.pauseDeposits(pid, true);

        (uint256 a0, uint256 a1) = usdcWethAmounts(1000 * USDC_UNIT, 1 ether);
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.DepositsPausedError.selector);
        h.deposit(defaultId, a0, a1, 0);

        vm.prank(curator);
        h.pauseDeposits(pid, false);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);
    }

    function _params(uint16 fee) internal view returns (RegisterParams memory p) {
        int24 mid = initTick();
        p = RegisterParams({
            pool: pid,
            manager: manager1,
            operator: bob,
            program: address(0),
            programParams: "",
            initialTarget: Target({lower: mid - 100, upper: mid + 100, coreWeightBps: 10_000}),
            perfFeeBps: fee,
            gate: address(0),
            backtestHash: bytes32("bt"),
            claimedAlphaBps: 0,
            claimedDDBps: 0,
            agentId: 0
        });
    }

    function _quoteClaims() internal view returns (uint256) {
        PoolConfig memory cfg = h.getPool(pid);
        Currency q = cfg.quoteIsCurrency0 ? cfg.key.currency0 : cfg.key.currency1;
        return manager.balanceOf(address(hook), uint256(uint160(Currency.unwrap(q))));
    }
}
