// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {StdInvariant} from "forge-std/StdInvariant.sol";
import {Vm} from "forge-std/Vm.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {LeagueView, CreateParams, RegisterParams, Target, Stage} from "../../src/interfaces/ITenureTypes.sol";

/// @notice I10 — League deposit, withdraw, rebalance, and `switchStrategy` emit no Swap.
///         Weights stay a partition of 10_000. Source and destination here are both Funded.
contract LeagueInvariantTest is StdInvariant, TenureFixture {
    bytes32 internal constant SWAP_TOPIC =
        keccak256("Swap(bytes32,address,int128,int128,uint160,uint128,int24,uint24)");

    uint256 internal altId;
    bool public swapped;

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
        altId = _fund(manager1);
        (uint256 a0, uint256 a1) = usdcWethAmounts(8000 * USDC_UNIT, 3 ether);
        vm.prank(alice);
        h.deposit(altId, a0, a1, 0);
        assertEq(uint256(h.getStrategy(altId).stage), uint256(Stage.Funded));
        assertGt(h.sharesOf(altId, alice), 0);

        bytes4[] memory selectors = new bytes4[](3);
        selectors[0] = this.handlerDepositWithdraw.selector;
        selectors[1] = this.handlerRebalance.selector;
        selectors[2] = this.handlerSwitch.selector;
        targetContract(address(this));
        targetSelector(FuzzSelector({addr: address(this), selectors: selectors}));
    }

    function handlerDepositWithdraw(uint96 quoteAmt) public {
        quoteAmt = uint96(bound(quoteAmt, 1e6, 50_000e6));
        if (usdc.balanceOf(alice) < quoteAmt || weth.balanceOf(alice) < 1 ether) return;
        (uint256 a0, uint256 a1) = usdcWethAmounts(quoteAmt, 0.5 ether);
        vm.recordLogs();
        vm.prank(alice);
        try h.depositLeague(pid, a0, a1, 0) {} catch {}
        _note();
        uint256 sh = h.leagueSharesOf(pid, alice);
        if (sh == 0) return;
        vm.recordLogs();
        vm.prank(alice);
        try h.withdrawLeague(pid, sh / 2 == 0 ? sh : sh / 2, 0, 0) {} catch {}
        _note();
    }

    function handlerRebalance() public {
        vm.recordLogs();
        try h.rebalanceLeague(pid) {} catch {}
        _note();
    }

    /// @dev Moves Alice between the funded strategy and `DEFAULT`. Both directions are a real switch once she holds shares.
    function handlerSwitch(uint256 frac) public {
        uint256 src = altId;
        uint256 dst = defaultId;
        uint256 bal = h.sharesOf(src, alice);
        if (bal == 0) {
            src = defaultId;
            dst = altId;
            bal = h.sharesOf(src, alice);
        }
        if (bal == 0) return;
        uint256 sh = bound(frac, 1, bal);
        vm.recordLogs();
        vm.prank(alice);
        try h.switchStrategy(src, dst, sh, 0) {} catch {}
        _note();
    }

    function invariant_ZeroSwapMigration() public view {
        assertFalse(swapped);
        LeagueView memory v = h.getLeague(pid);
        uint256 sum;
        for (uint256 i; i < v.weightsBps.length; ++i) {
            sum += v.weightsBps[i];
        }
        if (v.ids.length > 0) assertEq(sum, 10_000);
    }

    function _note() internal {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics.length > 0 && logs[i].topics[0] == SWAP_TOPIC) swapped = true;
        }
    }

    function _fund(address mgr) internal returns (uint256 strategyId) {
        int24 mid = initTick();
        vm.prank(mgr);
        strategyId = h.registerStrategy(
            RegisterParams({
                pool: pid,
                manager: mgr,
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
        _step(strategyId);
        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(mgr);
        h.postBond(strategyId, a0, a1);
        _step(strategyId);
    }

    function _step(uint256 strategyId) internal {
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(strategyId);
    }
}
