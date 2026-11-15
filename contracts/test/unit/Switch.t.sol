// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Vm} from "forge-std/Vm.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {CreateParams, RegisterParams, Target, Stage} from "../../src/interfaces/ITenureTypes.sol";

/// @dev Destination gate that refuses every depositor. Set on the strategy while it is still Shadow.
contract DenyGate {
    function canDeposit(address, uint256) external pure returns (bool) {
        return false;
    }
}

/// @notice A4.5 — pro-rata move between strategies inside one unlock. No swap.
contract SwitchTest is TenureFixture {
    bytes32 internal constant SWAP_TOPIC =
        keccak256("Swap(bytes32,address,int128,int128,uint160,uint128,int24,uint24)");
    bytes32 internal constant SWITCHED_TOPIC = keccak256("Switched(uint256,uint256,address,uint256,uint256)");

    /// @dev USDC returns within 2 wei. WETH can be short about one quote-wei of share rounding
    ///      (7.4e7 wei at this price) because the manager's bond shares stay in the strategy,
    ///      so the depositor's exit cannot sweep the leftover liquidity unit.
    uint256 internal constant WETH_DUST = 73_971_352;

    function test_Switch_ConservesInventory_NoSwap_PreviewClose() public {
        (, uint256 aId, uint256 bId) = _twoFunded();
        // Same ratio as the 2 ETH + 5_000 USDC bond, so pro-rata mixing does not rebalance the claim.
        (uint256 a0, uint256 a1) = usdcWethAmounts(10_000 * USDC_UNIT, 4 ether);
        uint256 t0 = token0.balanceOf(alice);
        uint256 t1 = token1.balanceOf(alice);
        vm.prank(alice);
        uint256 sh = h.deposit(aId, a0, a1, 1);
        assertEq(h.sharesOf(aId, alice), sh);

        (uint256 src0, uint256 src1) = h.previewWithdraw(aId, sh);
        uint256 quoted = h.previewSwitch(aId, bId, sh);
        assertGt(quoted, 0);

        uint256 mid0 = token0.balanceOf(alice);
        uint256 mid1 = token1.balanceOf(alice);
        vm.recordLogs();
        vm.prank(alice);
        uint256 outSh = h.switchStrategy(aId, bId, sh, 1);
        // getRecordedLogs clears the buffer, so the swap check and Switched check share one read.
        _assertMove(aId, bId, alice);
        // The move does not pull or take. Wallet balances stay put across the switch itself.
        assertEq(token0.balanceOf(alice), mid0);
        assertEq(token1.balanceOf(alice), mid1);
        assertEq(h.sharesOf(aId, alice), 0);
        assertEq(h.sharesOf(bId, alice), outSh);
        assertApproxEqAbs(outSh, quoted, 5e12);

        (uint256 dst0, uint256 dst1) = h.previewWithdraw(bId, outSh);
        assertApproxEqAbs(dst0, src0, _dust(address(token0)), "token0 claim");
        assertApproxEqAbs(dst1, src1, _dust(address(token1)), "token1 claim");

        vm.prank(alice);
        (uint256 o0, uint256 o1) = h.withdraw(bId, outSh, 0, 0);
        assertEq(h.sharesOf(bId, alice), 0);
        assertApproxEqAbs(o0, a0, _dust(address(token0)), "token0 vs deposit");
        assertApproxEqAbs(o1, a1, _dust(address(token1)), "token1 vs deposit");
        assertApproxEqAbs(token0.balanceOf(alice), t0, _dust(address(token0)), "token0 wallet");
        assertApproxEqAbs(token1.balanceOf(alice), t1, _dust(address(token1)), "token1 wallet");

        vm.recordLogs();
        _swapSmall();
        assertTrue(_saw(SWAP_TOPIC));
    }

    function test_Switch_FrozenSourceStillMoves() public {
        CreateParams memory c = _loose();
        c.ladder.wKill = 1;
        c.ladder.tKill = 1;
        createPoolWith(c);
        bytes32 pool = pid;

        uint256 aId = _register(pool, manager1, address(0));
        _step(pool, aId);
        (uint256 bond0, uint256 bond1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(manager1);
        h.postBond(aId, bond0, bond1);
        _step(pool, aId);
        assertEq(uint256(h.getStrategy(aId).stage), uint256(Stage.Funded));

        (uint256 a0, uint256 a1) = usdcWethAmounts(8000 * USDC_UNIT, 4 ether);
        vm.prank(alice);
        uint256 sh = h.deposit(aId, a0, a1, 1);

        // B's promote settle still runs as Seeded, so the Funded window rule does not freeze it.
        uint256 bId = _register(pool, bob, address(0));
        _step(pool, bId);
        vm.prank(bob);
        h.postBond(bId, bond0, bond1);
        _step(pool, bId);
        assertEq(uint256(h.getStrategy(bId).stage), uint256(Stage.Funded));
        assertEq(uint256(h.getStrategy(aId).stage), uint256(Stage.Funded));

        vm.warp(block.timestamp + 600);
        h.roll(pool);
        h.settle(aId);
        assertEq(uint256(h.getStrategy(aId).stage), uint256(Stage.Frozen));
        assertEq(uint256(h.getStrategy(bId).stage), uint256(Stage.Funded));
        assertEq(h.sharesOf(aId, alice), sh);

        vm.prank(alice);
        uint256 outSh = h.switchStrategy(aId, bId, sh, 1);
        assertGt(outSh, 0);
        assertEq(h.sharesOf(aId, alice), 0);
        assertEq(h.sharesOf(bId, alice), outSh);

        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.WrongStage.selector, Stage.Frozen));
        h.switchStrategy(bId, aId, 1, 0);
    }

    function test_Switch_RejectsBadInput() public {
        (bytes32 pool, uint256 aId, uint256 bId) = _twoFunded();
        (uint256 a0, uint256 a1) = usdcWethAmounts(8000 * USDC_UNIT, 4 ether);
        vm.prank(alice);
        uint256 sh = h.deposit(aId, a0, a1, 1);

        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.WrongStage.selector, Stage.Funded));
        h.switchStrategy(aId, aId, sh, 0);

        vm.prank(alice);
        vm.expectRevert(ITenureErrors.ZeroShares.selector);
        h.switchStrategy(aId, bId, 0, 0);

        uint256 shadowId = _register(pool, manager1, address(0));
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.WrongStage.selector, Stage.Shadow));
        h.switchStrategy(shadowId, bId, 1, 0);
        vm.prank(manager1);
        h.retire(shadowId);
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.WrongStage.selector, Stage.Retired));
        h.switchStrategy(shadowId, bId, 1, 0);

        uint256 seededId = _register(pool, manager1, address(0));
        vm.prank(curator);
        h.fastTrack(seededId);
        (uint256 bond0, uint256 bond1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(manager1);
        h.postBond(seededId, bond0, bond1);
        assertEq(uint256(h.getStrategy(seededId).stage), uint256(Stage.Seeded));
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.WrongStage.selector, Stage.Seeded));
        h.switchStrategy(aId, seededId, sh, 0);

        CreateParams memory other = defaultParams();
        other.tickSpacing = 60;
        other.policy.minWidth = 60;
        other.policy.maxWidth = 3600;
        bytes32 pool2 = createPoolWith(other);
        uint256 otherDefault = h.getPool(pool2).defaultStrategyId;
        vm.expectRevert(ITenureErrors.UnknownPool.selector);
        h.switchStrategy(aId, otherDefault, sh, 0);

        // Gate lives on the destination only. Alice manages a Funded strategy that denies everyone, so leaving
        // it still hits the bond lock rather than GateDenied. Entering it is GateDenied.
        uint256 gated = _promote(pool, alice, address(new DenyGate()));
        uint256 gatedSh = h.sharesOf(gated, alice);
        assertEq(gatedSh, h.getStrategy(gated).bondedShares);
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.BondLocked.selector);
        h.switchStrategy(gated, bId, gatedSh, 0);
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.GateDenied.selector);
        h.switchStrategy(aId, gated, sh, 0);

        uint256 mgrSh = h.sharesOf(aId, manager1);
        assertEq(mgrSh, h.getStrategy(aId).bondedShares);
        vm.prank(manager1);
        vm.expectRevert(ITenureErrors.BondLocked.selector);
        h.switchStrategy(aId, bId, mgrSh, 0);

        vm.prank(alice);
        vm.expectPartialRevert(ITenureErrors.SlippageShares.selector);
        h.switchStrategy(aId, bId, sh, type(uint256).max);

        vm.prank(curator);
        h.pauseDeposits(pool, true);
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.DepositsPausedError.selector);
        h.switchStrategy(aId, bId, sh, 0);
    }

    function _twoFunded() internal returns (bytes32 pool, uint256 aId, uint256 bId) {
        createPoolWith(_loose());
        pool = pid;
        aId = _promote(pool, manager1, address(0));
        bId = _promote(pool, bob, address(0));
    }

    function _promote(bytes32 pool, address mgr, address gate) internal returns (uint256 id) {
        id = _register(pool, mgr, gate);
        _step(pool, id);
        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(mgr);
        h.postBond(id, a0, a1);
        _step(pool, id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));
    }

    function _register(bytes32 pool, address mgr, address gate) internal returns (uint256 id) {
        vm.prank(mgr);
        id = h.registerStrategy(_reg(pool, mgr, gate));
    }

    function _reg(bytes32 pool, address mgr, address gate) internal view returns (RegisterParams memory p) {
        int24 mid = initTick();
        p = RegisterParams({
            pool: pool,
            manager: mgr,
            operator: mgr == bob ? manager1 : bob,
            program: address(0),
            programParams: "",
            initialTarget: Target({lower: mid - 600, upper: mid + 600, coreWeightBps: 10_000}),
            perfFeeBps: 0,
            gate: gate,
            backtestHash: bytes32(0),
            claimedAlphaBps: 0,
            claimedDDBps: 0,
            agentId: 0
        });
    }

    function _loose() internal view returns (CreateParams memory c) {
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
        c.ladder.bMin = 1000 * USDC_UNIT;
    }

    function _step(bytes32 pool, uint256 id) internal {
        vm.warp(block.timestamp + 600);
        h.roll(pool);
        h.settle(id);
    }

    function _dust(address token) internal view returns (uint256) {
        return address(token) == address(weth) ? WETH_DUST : 2;
    }

    function _swapSmall() internal {
        if (token0 == weth) swapExactIn(true, 0.05 ether);
        else swapExactIn(false, 0.05 ether);
    }

    function _saw(bytes32 topic) internal view returns (bool) {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics.length > 0 && logs[i].topics[0] == topic) return true;
        }
        return false;
    }

    /// @dev One pass: `vm.getRecordedLogs` clears the buffer, so a second read would miss `Switched`.
    function _assertMove(uint256 fromId, uint256 toId, address who) internal view {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        bool found;
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics.length == 0) continue;
            assertTrue(logs[i].topics[0] != SWAP_TOPIC, "Swap");
            if (logs[i].topics[0] != SWITCHED_TOPIC) continue;
            assertEq(logs[i].topics[1], bytes32(fromId));
            assertEq(logs[i].topics[2], bytes32(toId));
            assertEq(logs[i].topics[3], bytes32(uint256(uint160(who))));
            found = true;
        }
        assertTrue(found, "Switched");
    }
}
