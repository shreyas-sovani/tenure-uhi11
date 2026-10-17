// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TenureFixture} from "../utils/TenureFixture.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {CustomRevert} from "@uniswap/v4-core/src/libraries/CustomRevert.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Strategy} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A1.4 — exclusive pools reject outside liquidity; the hook's own modifyLiquidity still runs.
contract ExclusivityTest is TenureFixture {
    using StateLibrary for *;

    function test_Exclusivity_ExternalAddReverts() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(2000 * USDC_UNIT, 1 ether);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);

        Strategy memory s = h.getStrategy(defaultId);
        assertGt(s.legCount, 0);
        (uint128 liq,,) = StateLibrary.getPositionInfo(
            manager, PoolId.wrap(pid), address(hook), s.legs[0].lower, s.legs[0].upper, bytes32((defaultId << 8) | 0)
        );
        assertGt(liq, 0, "hook-owned position");

        ModifyLiquidityParams memory params = _band();
        vm.startPrank(bob);
        token0.approve(address(modifyLiquidityRouter), type(uint256).max);
        token1.approve(address(modifyLiquidityRouter), type(uint256).max);
        vm.expectRevert(
            abi.encodeWithSelector(
                CustomRevert.WrappedError.selector,
                address(hook),
                IHooks.beforeAddLiquidity.selector,
                abi.encodeWithSelector(ITenureErrors.ExclusivePool.selector),
                abi.encodeWithSelector(Hooks.HookCallFailed.selector)
            )
        );
        modifyLiquidityRouter.modifyLiquidity(poolKey, params, "");
        vm.stopPrank();
    }

    function test_Exclusivity_NonExclusiveAllowsExternal() public {
        CreateParams memory c = defaultParams();
        c.exclusive = false;
        createPoolWith(c);

        ModifyLiquidityParams memory params = _band();
        vm.startPrank(bob);
        token0.approve(address(modifyLiquidityRouter), type(uint256).max);
        token1.approve(address(modifyLiquidityRouter), type(uint256).max);
        modifyLiquidityRouter.modifyLiquidity(poolKey, params, "");
        vm.stopPrank();
    }

    function _band() internal view returns (ModifyLiquidityParams memory) {
        int24 mid = initTick();
        return ModifyLiquidityParams({tickLower: mid - 500, tickUpper: mid + 500, liquidityDelta: 1e8, salt: 0});
    }
}

import {CreateParams} from "../../src/interfaces/ITenureTypes.sol";
