// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {StdInvariant} from "forge-std/StdInvariant.sol";
import {Vm} from "forge-std/Vm.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {LeagueView} from "../../src/interfaces/ITenureTypes.sol";

/// @notice I10 — League deposit, withdraw, and rebalance emit no Swap. Weights stay a partition of 10_000.
contract LeagueInvariantTest is StdInvariant, TenureFixture {
    bytes32 internal constant SWAP_TOPIC =
        keccak256("Swap(bytes32,address,int128,int128,uint160,uint128,int24,uint24)");

    bool public swapped;

    function setUp() public override {
        super.setUp();
        createDefaultPool();
        bytes4[] memory selectors = new bytes4[](2);
        selectors[0] = this.handlerDepositWithdraw.selector;
        selectors[1] = this.handlerRebalance.selector;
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
}
