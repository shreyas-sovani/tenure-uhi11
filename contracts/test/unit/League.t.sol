// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {LeagueLib} from "../../src/libraries/LeagueLib.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {
    LeagueView,
    CreateParams,
    RegisterParams,
    Target,
    Stage,
    PoolConfig
} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A4.4 — cap, renormalize, DEFAULT residual, turnover budget.
contract LeagueLibTest is Test {
    function test_Weights_AllZeroScoreGoesToDefault() public pure {
        LeagueLib.Score[] memory s = new LeagueLib.Score[](3);
        s[1].tWad = -1e18;
        s[2].maxDDBps = 10_000;
        uint256[] memory w = LeagueLib.targetWeights(s, 0, 4000);
        assertEq(w[0], 10_000);
        assertEq(w[1], 0);
        assertEq(w[2], 0);
    }

    function test_Weights_CapThenResidualToDefault() public pure {
        LeagueLib.Score[] memory s = new LeagueLib.Score[](2);
        s[1].tWad = 5e18;
        uint256[] memory w = LeagueLib.targetWeights(s, 0, 4000);
        assertEq(w[1], 4000);
        assertEq(w[0], 6000);
        assertEq(_sum(w), 10_000);
    }

    function test_Weights_EqualScoresStayUnderCap() public pure {
        LeagueLib.Score[] memory s = new LeagueLib.Score[](4);
        s[1].tWad = 2e18;
        s[2].tWad = 2e18;
        s[3].tWad = 2e18;
        uint256[] memory w = LeagueLib.targetWeights(s, 0, 4000);
        assertLe(w[1], 4000);
        assertLe(w[2], 4000);
        assertLe(w[3], 4000);
        assertEq(_sum(w), 10_000);
        assertLt(_absDiff(w[1], w[2]), 2);
    }

    function test_Weights_DrawdownCutsTheScore() public pure {
        LeagueLib.Score[] memory s = new LeagueLib.Score[](3);
        s[1].tWad = 4e18;
        s[2].tWad = 4e18;
        s[2].maxDDBps = 10_000;
        uint256[] memory w = LeagueLib.targetWeights(s, 0, 10_000);
        assertEq(w[2], 0);
        assertEq(w[1], 10_000);
        assertEq(w[0], 0);
    }

    function test_Weights_TwoNamesBothHitTheCap() public pure {
        LeagueLib.Score[] memory s = new LeagueLib.Score[](3);
        s[1].tWad = 3e18;
        s[2].tWad = 3e18;
        uint256[] memory w = LeagueLib.targetWeights(s, 0, 4000);
        assertEq(w[1], 4000);
        assertEq(w[2], 4000);
        assertEq(w[0], 2000);
    }

    function test_Turnover_ScalesTheGap() public pure {
        uint256[] memory nav = new uint256[](2);
        nav[0] = 1000e6;
        nav[1] = 0;
        uint256[] memory target = new uint256[](2);
        target[0] = 6000;
        target[1] = 4000;
        (uint256[] memory pay, uint256[] memory recv) = LeagueLib.turnover(nav, target, 2500);
        assertEq(pay[0], 250e6);
        assertEq(recv[1], 250e6);
        assertEq(pay[1], 0);
        assertEq(recv[0], 0);
        assertLe(pay[0], nav[0] * 2500 / 10_000);
    }

    function test_Turnover_FullGapWhenBudgetIsLarger() public pure {
        uint256[] memory nav = new uint256[](2);
        nav[0] = 1000;
        uint256[] memory target = new uint256[](2);
        target[1] = 10_000;
        (uint256[] memory pay, uint256[] memory recv) = LeagueLib.turnover(nav, target, 10_000);
        assertEq(pay[0], 1000);
        assertEq(recv[1], 1000);
    }

    function test_NavWeights_EmptyBookIsDefault() public pure {
        uint256[] memory nav = new uint256[](2);
        uint256[] memory w = LeagueLib.navWeights(nav, 0);
        assertEq(w[0], 10_000);
        assertEq(w[1], 0);
    }

    function testFuzz_Weights_SumAndCap(uint128 a, uint128 b, uint128 c, uint16 cap, uint32 dd) public pure {
        cap = uint16(bound(cap, 1, 10_000));
        dd = uint32(bound(dd, 0, 10_000));
        LeagueLib.Score[] memory s = new LeagueLib.Score[](4);
        s[1].tWad = int256(uint256(a));
        s[2].tWad = int256(uint256(b));
        s[3].tWad = int256(uint256(c));
        s[3].maxDDBps = dd;
        uint256[] memory w = LeagueLib.targetWeights(s, 0, cap);
        assertEq(_sum(w), 10_000);
        assertLe(w[1], cap);
        assertLe(w[2], cap);
        assertLe(w[3], cap);
    }

    function testFuzz_Turnover_BudgetAndConservation(uint128 x, uint128 y, uint16 turn, uint16 w1) public pure {
        uint256[] memory nav = new uint256[](2);
        nav[0] = bound(x, 0, 1e24);
        nav[1] = bound(y, 0, 1e24);
        turn = uint16(bound(turn, 0, 10_000));
        w1 = uint16(bound(w1, 0, 10_000));
        uint256[] memory target = new uint256[](2);
        target[1] = w1;
        target[0] = 10_000 - w1;
        (uint256[] memory pay, uint256[] memory recv) = LeagueLib.turnover(nav, target, turn);
        uint256 paid;
        uint256 got;
        for (uint256 i; i < 2; ++i) {
            paid += pay[i];
            got += recv[i];
            assertLe(pay[i], nav[i]);
            assertTrue(pay[i] == 0 || recv[i] == 0);
        }
        assertEq(paid, got);
        uint256 total = nav[0] + nav[1];
        if (total > 0) assertLe(paid, total * turn / 10_000 + 1);
    }

    function _sum(uint256[] memory w) internal pure returns (uint256 s) {
        for (uint256 i; i < w.length; ++i) {
            s += w[i];
        }
    }

    function _absDiff(uint256 a, uint256 b) internal pure returns (uint256) {
        return a > b ? a - b : b - a;
    }
}

/// @notice Deposits follow the book, withdrawals return the inventory, rebalance does not swap.
contract LeagueHookTest is TenureFixture {
    bytes32 internal constant SWAP_TOPIC =
        keccak256("Swap(bytes32,address,int128,int128,uint160,uint128,int24,uint24)");

    function test_DepositWithdraw_RoundTripConservesNav() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(20_000 * USDC_UNIT, 10 ether);
        uint256 u0 = usdc.balanceOf(alice);
        uint256 w0 = weth.balanceOf(alice);
        vm.prank(alice);
        uint256 sh = h.depositLeague(pid, a0, a1, 1);
        assertEq(sh, h.leagueSharesOf(pid, alice));
        LeagueView memory v = h.getLeague(pid);
        assertGt(v.nav, 0);
        assertEq(_sum(v.weightsBps), 10_000);
        assertEq(v.ids[0], defaultId);
        assertGt(v.holdings[0], 0);
        assertGt(h.previewDepositLeague(pid, a0, a1), 0);

        vm.prank(alice);
        h.withdrawLeague(pid, sh, 0, 0);
        assertEq(h.leagueSharesOf(pid, alice), 0);
        assertEq(h.getLeague(pid).totalShares, 0);
        // Reshape rounds inside the position. A full exit sweeps the dead-share dust.
        assertApproxEqAbs(usdc.balanceOf(alice), u0, 5);
        assertApproxEqAbs(weth.balanceOf(alice), w0, 5);
    }

    function test_Deposit_SecondDepositorDoesNotDilute() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(10_000 * USDC_UNIT, 5 ether);
        vm.prank(alice);
        h.depositLeague(pid, a0, a1, 0);
        LeagueView memory open = h.getLeague(pid);
        uint256 aliceSh = h.leagueSharesOf(pid, alice);
        vm.prank(bob);
        h.depositLeague(pid, a0, a1, 0);
        LeagueView memory later = h.getLeague(pid);
        assertEq(h.leagueSharesOf(pid, alice), aliceSh);
        assertGe(later.nav * open.totalShares + later.totalShares, open.nav * later.totalShares);
    }

    function test_Deposit_FollowsCurrentBook() public {
        uint256 id = _funded();
        (uint256 a0, uint256 a1) = usdcWethAmounts(8000 * USDC_UNIT, 4 ether);
        vm.prank(alice);
        h.depositLeague(pid, a0, a1, 0);
        assertGt(h.sharesOf(defaultId, address(hook)), 0);
        assertEq(h.sharesOf(id, address(hook)), 0);
        vm.prank(bob);
        h.depositLeague(pid, a0, a1, 0);
        assertEq(h.sharesOf(id, address(hook)), 0);
    }

    function test_Rebalance_OncePerEpoch_AndNoSwap() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.recordLogs();
        vm.prank(alice);
        h.depositLeague(pid, a0, a1, 0);
        h.rebalanceLeague(pid);
        assertFalse(_sawSwap());
        assertEq(h.getLeague(pid).lastRebalanceEpoch, 0);
        vm.expectRevert(ITenureErrors.LeagueAlreadyRebalanced.selector);
        h.rebalanceLeague(pid);

        vm.warp(block.timestamp + 600);
        h.roll(pid);
        vm.expectRevert(ITenureErrors.LeagueNotReady.selector);
        h.rebalanceLeague(pid);
        h.settle(defaultId);
        vm.recordLogs();
        h.rebalanceLeague(pid);
        assertFalse(_sawSwap());
        assertEq(h.getPool(pid).lastLeagueEpoch, h.getPool(pid).epoch);
    }

    function test_Rebalance_FundedMustBeSettled() public {
        uint256 id = _funded();
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        vm.expectRevert(ITenureErrors.LeagueNotReady.selector);
        h.rebalanceLeague(pid);
        h.settle(id);
        h.rebalanceLeague(pid);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));
    }

    function test_League_RejectsBadInput() public {
        createDefaultPool();
        vm.prank(curator);
        h.pauseDeposits(pid, true);
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.DepositsPausedError.selector);
        h.depositLeague(pid, 1, 0, 0);
        vm.prank(curator);
        h.pauseDeposits(pid, false);

        vm.prank(alice);
        vm.expectRevert(ITenureErrors.ZeroAmount.selector);
        h.depositLeague(pid, 0, 0, 0);

        (uint256 a0, uint256 a1) = usdcWethAmounts(1000 * USDC_UNIT, 1 ether);
        vm.prank(alice);
        uint256 sh = h.depositLeague(pid, a0, a1, 0);
        vm.prank(bob);
        vm.expectRevert(ITenureErrors.InsufficientShares.selector);
        h.withdrawLeague(pid, sh, 0, 0);
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.ZeroShares.selector);
        h.withdrawLeague(pid, 0, 0, 0);

        // Same strategy is not a switch. DEFAULT has no shares yet, so the quote is empty.
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.WrongStage.selector, Stage.Funded));
        h.switchStrategy(defaultId, defaultId, 1, 0);
        assertEq(h.previewSwitch(defaultId, defaultId, 1), 0);
    }

    /// @dev Build a positive evidence score, then rebalance a League that was parked in DEFAULT.
    function test_Rebalance_MovesOffDefaultWhenScoreIsPositive() public {
        uint256 id = _funded();
        (uint256 a0, uint256 a1) = usdcWethAmounts(20_000 * USDC_UNIT, 10 ether);
        vm.prank(alice);
        h.depositLeague(pid, a0, a1, 0);
        assertEq(h.sharesOf(id, address(hook)), 0);

        for (uint256 k; k < 3; ++k) {
            for (uint256 i; i < 6; ++i) {
                vm.roll(block.number + 1);
                try this.doSwap(i % 2 == 0, _size(i % 2 == 0)) {} catch {}
            }
            PoolConfig memory cfg = h.getPool(pid);
            vm.warp(uint256(cfg.epochStart) + cfg.epochLength);
            h.roll(pid);
            h.settle(id);
            h.settle(defaultId);
        }
        int256 t = h.getLadderProgress(id).t;
        assertGt(t, 0);
        assertLt(h.getLadderProgress(id).maxDDBps, 10_000);
        vm.recordLogs();
        h.rebalanceLeague(pid);
        assertFalse(_sawSwap());
        assertGt(h.sharesOf(id, address(hook)), 0);
    }

    function doSwap(bool zeroForOne, uint256 amountIn) external {
        swapExactIn(zeroForOne, amountIn);
    }

    function test_invariant_ZeroSwapMigration() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(12_000 * USDC_UNIT, 6 ether);
        vm.recordLogs();
        vm.prank(alice);
        h.depositLeague(pid, a0, a1, 0);
        uint256 sh = h.leagueSharesOf(pid, alice);
        vm.prank(alice);
        h.withdrawLeague(pid, sh, 0, 0);
        h.rebalanceLeague(pid);
        assertFalse(_sawSwap());

        vm.recordLogs();
        if (token0 == weth) swapExactIn(true, 1 ether);
        else swapExactIn(false, 1 ether);
        assertTrue(_sawSwap());
    }

    function _funded() internal returns (uint256 id) {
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
        id = h.registerStrategy(
            RegisterParams({
                pool: pid,
                manager: manager1,
                operator: bob,
                program: address(0),
                programParams: "",
                initialTarget: Target({lower: mid - 600, upper: mid + 600, coreWeightBps: 10_000}),
                perfFeeBps: 0,
                gate: address(0),
                backtestHash: bytes32(0),
                claimedAlphaBps: 0,
                claimedDDBps: 0,
                agentId: 0
            })
        );
        _step(id);
        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(manager1);
        h.postBond(id, a0, a1);
        _step(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));
    }

    function _step(uint256 id) internal {
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(id);
    }

    function _size(bool zeroForOne) internal view returns (uint256) {
        if (zeroForOne) return token0 == weth ? 1 ether : 2000 * USDC_UNIT;
        return token1 == weth ? 1 ether : 2000 * USDC_UNIT;
    }

    function _sawSwap() internal view returns (bool) {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics.length > 0 && logs[i].topics[0] == SWAP_TOPIC) return true;
        }
        return false;
    }

    function _sum(uint256[] memory w) internal pure returns (uint256 s) {
        for (uint256 i; i < w.length; ++i) {
            s += w[i];
        }
    }
}
