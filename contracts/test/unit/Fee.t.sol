// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {Fx} from "../utils/Fx.sol";
import {FeeLib} from "../../src/libraries/FeeLib.sol";
import {ITenureEvents} from "../../src/interfaces/ITenureEvents.sol";
import {Stage, Strategy, CreateParams, RegisterParams, Target} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A4.2 — `FeeLib.crystallize` matches `fixtures/fee.json`. HWM never falls. A fee requires `R > hwm`.
contract FeeLibTest is Test {
    function test_Fee_Fixtures() public {
        if (!Fx.exists("fee.json")) vm.skip(true);
        string memory json = Fx.load("fee.json");
        uint256 n = Fx.count(json);
        assertGe(n, 70);
        for (uint256 c; c < n; ++c) {
            _check(json, c);
        }
    }

    function testFuzz_HwmNeverDecreases(uint96 shares, uint96 r, uint96 hwm, uint96 peak, uint16 fee, uint16 cut)
        public
        pure
    {
        shares = uint96(bound(shares, 1, type(uint96).max));
        fee = uint16(bound(fee, 0, 3000));
        cut = uint16(bound(cut, 0, 2000));
        if (peak < hwm) peak = hwm;
        FeeLib.Result memory out = FeeLib.crystallize(shares, r, hwm, peak, fee, cut);
        assertGe(out.hwmR, hwm);
        if (out.feeShares > 0) assertGt(r, hwm);
        assertEq(out.managerShares + out.curatorShares, out.feeShares);
    }

    function _check(string memory json, uint256 c) internal pure {
        string memory base = Fx.p(c, "");
        string memory name = Fx.s(json, string.concat(base, ".name"));
        uint256 shares = Fx.u(json, string.concat(base, ".input.totalShares"));
        uint256 r = Fx.u(json, string.concat(base, ".input.R"));
        uint256 hwm = Fx.u(json, string.concat(base, ".input.hwmR"));
        uint256 peak = Fx.u(json, string.concat(base, ".input.peakR"));
        FeeLib.Result memory got = FeeLib.crystallize(
            shares,
            r,
            hwm,
            peak,
            uint16(Fx.u(json, string.concat(base, ".input.perfFeeBps"))),
            uint16(Fx.u(json, string.concat(base, ".input.curatorCutBps")))
        );
        assertEq(got.crystallized, Fx.b(json, string.concat(base, ".output.crystallized")), name);
        assertEq(got.feeShares, Fx.u(json, string.concat(base, ".output.feeShares")), name);
        assertEq(got.managerShares, Fx.u(json, string.concat(base, ".output.managerShares")), name);
        assertEq(got.curatorShares, Fx.u(json, string.concat(base, ".output.curatorShares")), name);
        assertEq(got.totalShares, Fx.u(json, string.concat(base, ".output.totalShares")), name);
        assertEq(got.R, Fx.u(json, string.concat(base, ".output.R")), name);
        assertEq(got.hwmR, Fx.u(json, string.concat(base, ".output.hwmR")), name);
        assertEq(got.peakR, Fx.u(json, string.concat(base, ".output.peakR")), name);
        assertGe(got.hwmR, hwm, name);
        if (got.feeShares > 0) assertGt(r, hwm, name);
    }
}

/// @notice A funded strategy pays the performance fee in shares only after `R` clears the high-water mark.
contract FeeHookTest is TenureFixture {
    function test_Funded_NoFeeWhenPerformanceIsFlat() public {
        uint256 id = _funded(2000);
        uint256 hwm = h.getStrategy(id).fee.hwmR;
        uint256 mgr = h.sharesOf(id, manager1);
        _settle(id);
        Strategy memory s = h.getStrategy(id);
        assertEq(uint256(s.stage), uint256(Stage.Funded));
        assertEq(s.fee.hwmR, hwm);
        assertEq(h.sharesOf(id, manager1), mgr);
    }

    function test_Funded_CrystallizesFeeInShares() public {
        uint256 id = _funded(2000);
        uint256 hwm = h.getStrategy(id).fee.hwmR;
        uint256 mgrBefore = h.sharesOf(id, manager1);
        uint256 curBefore = h.sharesOf(id, curator);
        (uint256 a0, uint256 a1) = usdcWethAmounts(200_000 * USDC_UNIT, 100 ether);
        vm.prank(alice);
        h.deposit(h.getPool(pid).defaultStrategyId, a0, a1, 0);
        for (uint256 i; i < 12; ++i) {
            vm.roll(block.number + 1);
            bool zeroForOne = i % 2 == 0;
            try this.doSwap(zeroForOne, _size(zeroForOne)) {} catch {}
        }
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        vm.expectEmit(true, false, false, false, address(hook));
        emit ITenureEvents.FeeCrystallized(id, 0, 0, 0);
        h.settle(id);
        Strategy memory s = h.getStrategy(id);
        assertGt(s.fee.hwmR, hwm);
        assertGt(h.sharesOf(id, manager1), mgrBefore);
        assertGt(h.sharesOf(id, curator), curBefore);
        assertGt(s.totalShares, 0);
    }

    function doSwap(bool zeroForOne, uint256 amountIn) external {
        swapExactIn(zeroForOne, amountIn);
    }

    function _funded(uint16 perf) internal returns (uint256 id) {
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
        RegisterParams memory p = RegisterParams({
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
        });
        vm.prank(manager1);
        id = h.registerStrategy(p);
        _settle(id);
        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(manager1);
        h.postBond(id, a0, a1);
        _settle(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));
    }

    function _settle(uint256 id) internal {
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(id);
    }

    function _size(bool zeroForOne) internal view returns (uint256) {
        return
            zeroForOne ? (token0 == weth ? 1 ether : 2000 * USDC_UNIT) : (token1 == weth ? 1 ether : 2000 * USDC_UNIT);
    }
}
