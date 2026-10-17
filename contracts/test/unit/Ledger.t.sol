// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TenureFixture} from "../utils/TenureFixture.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {Strategy} from "../../src/interfaces/ITenureTypes.sol";
import {ValueLib} from "../../src/libraries/ValueLib.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

/// @notice A1.3 — claims, shares, deposit/withdraw, virtual-offset anti-inflation.
contract LedgerTest is TenureFixture {
    function test_DepositWithdraw_RoundTrip() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(10_000 * USDC_UNIT, 5 * WETH_UNIT);
        _roundTrip(alice, a0, a1);
    }

    function testFuzz_DepositWithdraw_RoundTrip(uint256 usdcAmt, uint256 wethAmt) public {
        usdcAmt = bound(usdcAmt, 100 * USDC_UNIT, 50_000 * USDC_UNIT);
        wethAmt = bound(wethAmt, 0.05 ether, 25 ether);
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(usdcAmt, wethAmt);
        _roundTrip(alice, a0, a1);
    }

    function _roundTrip(address who, uint256 a0, uint256 a1) internal {
        uint256 before0 = token0.balanceOf(who);
        uint256 before1 = token1.balanceOf(who);
        vm.prank(who);
        uint256 sh = h.deposit(defaultId, a0, a1, 0);
        assertGt(sh, 0);
        Strategy memory s = h.getStrategy(defaultId);
        assertGt(s.legCount, 0, "hook modifyLiquidity minted legs");
        assertEq(h.sharesOf(defaultId, address(0)), 1000);

        uint256 preview = h.previewDeposit(defaultId, a0, a1);
        // a second identical deposit quotes against the funded vault, so it is not equal to the bootstrap mint
        assertGt(preview, 0);

        vm.prank(who);
        h.withdraw(defaultId, sh, 0, 0);
        assertApproxEqAbs(token0.balanceOf(who), before0, 2, "token0 round trip");
        assertApproxEqAbs(token1.balanceOf(who), before1, 2, "token1 round trip");
    }

    /// @dev A 1-wei first deposit plus a direct token donation must not let the attacker
    ///      zero-out a later depositor (virtual offset + dead shares).
    function testFuzz_FirstDepositorCannotInflate(uint256 firstQuote, uint256 donation, uint256 victimQuote) public {
        firstQuote = bound(firstQuote, 1, 1000 * USDC_UNIT);
        donation = bound(donation, 0, 500_000 * USDC_UNIT);
        victimQuote = bound(victimQuote, 1000 * USDC_UNIT, 100_000 * USDC_UNIT);

        createDefaultPool();
        (uint256 a0, uint256 a1) = _quoteHeavy(firstQuote);
        vm.prank(alice);
        uint256 shA = h.deposit(defaultId, a0, a1, 0);
        assertGt(shA, 0);

        // Donation sits on the hook's ERC-20 balance. It is not inventory, so it must not move the share price.
        if (donation > 0) {
            if (quoteIs0) usdc.mint(address(hook), donation);
            else usdc.mint(address(hook), donation);
        }

        (uint256 b0, uint256 b1) = _quoteHeavy(victimQuote);
        uint256 bob0 = token0.balanceOf(bob);
        uint256 bob1 = token1.balanceOf(bob);
        vm.prank(bob);
        uint256 shB = h.deposit(defaultId, b0, b1, 1);
        assertGt(shB, 0, "victim minted zero shares");

        // Victim's fraction of user shares tracks the quote he actually deposited, not the donation.
        uint256 userShares = h.getStrategy(defaultId).totalShares - 1000;
        uint256 victimBps = (shB * 10_000) / userShares;
        uint256 fairBps = (victimQuote * 10_000) / (victimQuote + firstQuote);
        assertGt(victimBps + 50, fairBps / 2, "victim diluted by inflation");

        vm.prank(bob);
        h.withdraw(defaultId, shB, 0, 0);
        uint256 end0 = token0.balanceOf(bob);
        uint256 end1 = token1.balanceOf(bob);
        if (bob0 > end0) assertLe(bob0 - end0, b0 / 100 + 2, "token0 stolen");
        if (bob1 > end1) assertLe(bob1 - end1, b1 / 100 + 2, "token1 stolen");
    }

    function test_Deposit_ZeroAmountReverts() public {
        createDefaultPool();
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.ZeroAmount.selector);
        h.deposit(defaultId, 0, 0, 0);
    }

    function test_Withdraw_InsufficientShares() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(1000 * USDC_UNIT, 1 ether);
        vm.prank(alice);
        uint256 sh = h.deposit(defaultId, a0, a1, 0);
        vm.prank(bob);
        vm.expectRevert(ITenureErrors.InsufficientShares.selector);
        h.withdraw(defaultId, sh, 0, 0);
    }

    function test_PreviewWithdraw_MatchesExit() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(8000 * USDC_UNIT, 4 ether);
        vm.prank(alice);
        uint256 sh = h.deposit(defaultId, a0, a1, 0);
        (uint256 p0, uint256 p1) = h.previewWithdraw(defaultId, sh / 2);
        uint256 before0 = token0.balanceOf(alice);
        uint256 before1 = token1.balanceOf(alice);
        vm.prank(alice);
        (uint256 o0, uint256 o1) = h.withdraw(defaultId, sh / 2, 0, 0);
        assertEq(o0, token0.balanceOf(alice) - before0);
        assertEq(o1, token1.balanceOf(alice) - before1);
        assertApproxEqAbs(o0, p0, 2);
        assertApproxEqAbs(o1, p1, 2);
    }

    /// @dev Both sides valued, but mostly quote, so a donation of quote cannot be confused with inventory.
    function _quoteHeavy(uint256 quoteAmt) internal view returns (uint256 a0, uint256 a1) {
        uint256 wethAmt = quoteAmt / 2000; // raw: 1 USDC-unit of value is ~1e12 wei of WETH at $2000, but we only need both > 0
        if (wethAmt == 0) wethAmt = 1e12;
        return usdcWethAmounts(quoteAmt, wethAmt);
    }

    function test_TwoDepositors_NoDilution() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(10_000 * USDC_UNIT, 5 ether);
        vm.prank(alice);
        uint256 shA = h.deposit(defaultId, a0, a1, 0);
        (uint256 p0, uint256 p1) = h.previewWithdraw(defaultId, shA);
        uint160 sqrtP = TickMath.getSqrtPriceAtTick(initTick());
        uint256 navA = ValueLib.toQuote(p0, p1, sqrtP, quoteIs0);

        (uint256 b0, uint256 b1) = usdcWethAmounts(7000 * USDC_UNIT, 3 ether);
        vm.prank(bob);
        uint256 shB = h.deposit(defaultId, b0, b1, 0);
        vm.prank(bob);
        h.withdraw(defaultId, shB, 0, 0);

        (p0, p1) = h.previewWithdraw(defaultId, shA);
        uint256 navAfter = ValueLib.toQuote(p0, p1, sqrtP, quoteIs0);
        assertGe(navAfter + 2, navA, "alice NAV/share diluted");
    }
}
