// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TenureFixture} from "../utils/TenureFixture.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {Strategy, PoolConfig} from "../../src/interfaces/ITenureTypes.sol";
import {ValueLib} from "../../src/libraries/ValueLib.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";

/// @notice Initial handlers for I1 (solvency), I2 (exclusivity) and I6 (no dilution).
contract CoreInvariantTest is StdInvariant, TenureFixture {
    uint256 internal ghostShares;
    uint256 internal ghostNav;
    bool internal exclusiveBreached;

    function setUp() public override {
        super.setUp();
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(20_000 * USDC_UNIT, 10 ether);
        vm.prank(alice);
        ghostShares = h.deposit(defaultId, a0, a1, 0);
        (uint256 p0, uint256 p1) = h.previewWithdraw(defaultId, ghostShares);
        ghostNav = ValueLib.toQuote(p0, p1, TickMath.getSqrtPriceAtTick(initTick()), quoteIs0);

        bytes4[] memory selectors = new bytes4[](3);
        selectors[0] = this.handlerDeposit.selector;
        selectors[1] = this.handlerWithdraw.selector;
        selectors[2] = this.handlerExternalAdd.selector;
        targetContract(address(this));
        targetSelector(FuzzSelector({addr: address(this), selectors: selectors}));
    }

    function handlerDeposit(uint256 usdcAmt, uint256 wethAmt) public {
        usdcAmt = bound(usdcAmt, 100 * USDC_UNIT, 20_000 * USDC_UNIT);
        wethAmt = bound(wethAmt, 0.05 ether, 10 ether);
        (uint256 a0, uint256 a1) = usdcWethAmounts(usdcAmt, wethAmt);
        vm.prank(bob);
        try h.deposit(defaultId, a0, a1, 0) {} catch {}
    }

    function handlerWithdraw(uint256 frac) public {
        uint256 bal = h.sharesOf(defaultId, bob);
        if (bal == 0) return;
        uint256 sh = bound(frac, 1, bal);
        vm.prank(bob);
        try h.withdraw(defaultId, sh, 0, 0) {} catch {}
    }

    function handlerExternalAdd(uint128 liq) public {
        liq = uint128(bound(liq, 1, 1e12));
        int24 mid = initTick();
        ModifyLiquidityParams memory params = ModifyLiquidityParams({
            tickLower: mid - 500, tickUpper: mid + 500, liquidityDelta: int256(uint256(liq)), salt: bytes32(uint256(1))
        });
        vm.startPrank(bob);
        token0.approve(address(modifyLiquidityRouter), type(uint256).max);
        token1.approve(address(modifyLiquidityRouter), type(uint256).max);
        try modifyLiquidityRouter.modifyLiquidity(poolKey, params, "") {
            exclusiveBreached = true;
        } catch {}
        vm.stopPrank();
    }

    function invariant_Solvency() public view {
        PoolConfig memory cfg = h.getPool(pid);
        Strategy memory s = h.getStrategy(defaultId);
        uint256 claims0 = manager.balanceOf(address(hook), uint256(uint160(Currency.unwrap(cfg.key.currency0))));
        uint256 claims1 = manager.balanceOf(address(hook), uint256(uint160(Currency.unwrap(cfg.key.currency1))));
        assertGe(claims0, s.idle0 + cfg.sensorReserve0, "currency0 claims");
        assertGe(claims1, s.idle1 + cfg.sensorReserve1, "currency1 claims");
    }

    function invariant_NoDilution() public view {
        (uint256 p0, uint256 p1) = h.previewWithdraw(defaultId, ghostShares);
        uint256 nav = ValueLib.toQuote(p0, p1, TickMath.getSqrtPriceAtTick(initTick()), quoteIs0);
        // Other deposits change the shared inventory ratio. Quote value of the same shares can read a few wei
        // lower because each leg and the idle balance floor. Measured slack at this depth is 3 quote wei.
        assertGe(nav + 16, ghostNav, "ghost NAV diluted");
    }

    function invariant_Exclusivity() public view {
        assertFalse(exclusiveBreached, "external liquidity landed in an exclusive pool");
    }
}
