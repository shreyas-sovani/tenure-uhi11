// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {StdInvariant} from "forge-std/StdInvariant.sol";
import {Vm} from "forge-std/Vm.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {Stage, CreateParams, RegisterParams, Target} from "../../src/interfaces/ITenureTypes.sol";

/// @notice I3 — a `FeeCrystallized` with `feeShares > 0` was charged on a pre-fee `R` above the previous hwm.
///         The handler settles a funded strategy. A run that never emits the event still holds.
contract FeeInvariantTest is StdInvariant, TenureFixture {
    bytes32 internal constant FEE_TOPIC = keccak256("FeeCrystallized(uint256,uint256,uint256,uint256)");

    uint256 internal id;
    uint256 internal calls;
    bool internal violation;

    function setUp() public override {
        super.setUp();
        id = _funded(2000);
        (uint256 a0, uint256 a1) = usdcWethAmounts(200_000 * USDC_UNIT, 100 ether);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);

        bytes4[] memory selectors = new bytes4[](1);
        selectors[0] = this.handlerSettle.selector;
        targetContract(address(this));
        targetSelector(FuzzSelector({addr: address(this), selectors: selectors}));
    }

    /// @dev Swaps match the fee unit test. Settle runs once alpha has had a chance to clear the mark.
    function handlerSettle(uint256 salt) public {
        salt = bound(salt, 0, 1);
        vm.roll(block.number + 1 + salt);
        bool zeroForOne = calls % 2 == 0;
        calls += 1;
        try this.doSwap(zeroForOne, _size(zeroForOne)) {} catch {}
        if (calls % 12 != 0) return;
        vm.warp(block.timestamp + 600);
        try h.roll(pid) {} catch {}
        vm.recordLogs();
        try h.settle(id) {} catch {}
        _note();
    }

    function doSwap(bool zeroForOne, uint256 amountIn) external {
        swapExactIn(zeroForOne, amountIn);
    }

    function invariant_NoFeeWithoutAlpha() public view {
        assertFalse(violation);
    }

    function _note() internal {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics.length == 0 || logs[i].topics[0] != FEE_TOPIC) continue;
            if (logs[i].data.length < 96) continue;
            (uint256 r, uint256 hwm, uint256 feeShares) = abi.decode(logs[i].data, (uint256, uint256, uint256));
            if (feeShares > 0 && r <= hwm) violation = true;
        }
    }

    function _funded(uint16 perf) internal returns (uint256 strategyId) {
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
        strategyId = h.registerStrategy(
            RegisterParams({
                pool: pid,
                manager: manager1,
                operator: bob,
                program: address(0),
                programParams: "",
                initialTarget: Target({lower: mid - 600, upper: mid + 600, coreWeightBps: 10_000}),
                perfFeeBps: perf,
                gate: address(0),
                backtestHash: bytes32(0),
                claimedAlphaBps: 0,
                claimedDDBps: 0,
                agentId: 0
            })
        );
        _step(strategyId);
        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(manager1);
        h.postBond(strategyId, a0, a1);
        _step(strategyId);
        assertEq(uint256(h.getStrategy(strategyId).stage), uint256(Stage.Funded));
        assertGt(h.getStrategy(strategyId).fee.perfFeeBps, 0);
    }

    function _step(uint256 strategyId) internal {
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(strategyId);
    }

    function _size(bool zeroForOne) internal view returns (uint256) {
        return
            zeroForOne ? (token0 == weth ? 1 ether : 2000 * USDC_UNIT) : (token1 == weth ? 1 ether : 2000 * USDC_UNIT);
    }
}
