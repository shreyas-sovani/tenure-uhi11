// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TenureFixture} from "../utils/TenureFixture.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {CreateParams, RegisterParams, Target, Strategy, Leg} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A6.2 — shadow accrue credits `L_active / (L_active + Lv)` only while `valTick` is inside the leg.
contract ShadowCapacityTest is TenureFixture {
    int24 internal constant SPACING = 60;

    function test_Shadow_AdjustedCumulativeDoesNotExceedRaw() public {
        // Active liquidity is comparable to virtual liquidity, so the in-range haircut is visible.
        uint256 amountIn = token1 == usdc ? 20_000 * USDC_UNIT : 0.02 ether;
        uint256 id = _flow(1e20, amountIn);
        (uint256 raw0, uint256 raw1, uint256 adj0, uint256 adj1) = h.getShadowFees(id);
        assertGt(raw0 + raw1, 0, "no shadow fees");
        assertLe(adj0, raw0, "token0 adjusted");
        assertLe(adj1, raw1, "token1 adjusted");
        assertLt(adj0 + adj1, raw0 + raw1, "haircut did not bind");
    }

    function test_Shadow_LargeActiveLiquidityMatchesRawWithinOneWei() public {
        // External LP dwarfs Lv. Flooring still drops at most 1 wei on a positive in-range fee.
        uint256 amountIn = token1 == usdc ? 500_000 * USDC_UNIT : 0.05 ether;
        uint256 id = _flow(1e25, amountIn);
        (uint256 raw0, uint256 raw1, uint256 adj0, uint256 adj1) = h.getShadowFees(id);
        assertGt(raw0 + raw1, 0, "no shadow fees");
        assertLe(adj0, raw0, "token0 adjusted");
        assertLe(adj1, raw1, "token1 adjusted");
        assertLe(raw0 - adj0, 1, "token0 haircut");
        assertLe(raw1 - adj1, 1, "token1 haircut");
    }

    /// @dev Non-exclusive pool, external LP on the one-spacing core, one swap that stays inside that core, then settle.
    function _flow(uint128 liq, uint256 amountIn) internal returns (uint256 id) {
        CreateParams memory c = defaultParams();
        c.exclusive = false;
        c.tickSpacing = SPACING;
        c.policy.minWidth = SPACING;
        c.policy.maxWidth = 6000;
        c.dirFeeMaxBps = 0;
        bytes32 open = createPoolWith(c);

        int24 mid = initTick();
        assertEq(mid % SPACING, 0, "init tick alignment");

        weth.mint(bob, 2_000_000_000 ether);
        usdc.mint(bob, 10_000_000_000_000_000 * USDC_UNIT);
        vm.startPrank(bob);
        token0.approve(address(modifyLiquidityRouter), type(uint256).max);
        token1.approve(address(modifyLiquidityRouter), type(uint256).max);
        modifyLiquidityRouter.modifyLiquidity(
            poolKey,
            ModifyLiquidityParams({
                tickLower: mid, tickUpper: mid + SPACING, liquidityDelta: int256(uint256(liq)), salt: bytes32("lp")
            }),
            ""
        );
        vm.stopPrank();

        RegisterParams memory reg = RegisterParams({
            pool: open,
            manager: manager1,
            operator: address(0),
            program: address(0),
            programParams: "",
            initialTarget: Target({lower: mid - 600, upper: mid + 600, coreWeightBps: 10_000}),
            perfFeeBps: 100,
            gate: address(0),
            backtestHash: bytes32(0),
            claimedAlphaBps: 0,
            claimedDDBps: 0,
            agentId: 0
        });
        vm.prank(manager1);
        id = h.registerStrategy(reg);

        // Selling token1 buys token0 and moves the tick up, into the core that starts at `mid`.
        swapExactIn(false, amountIn);
        int24 tick = currentTick();
        assertGe(tick, mid, "spot left the core");
        assertLt(tick, mid + SPACING, "spot left the core");

        (int24 valTick,) = h.getValuation(open);
        assertGe(valTick, mid, "valTick left the core");
        assertLt(valTick, mid + SPACING, "valTick left the core");
        _assertCore(id, mid);

        vm.warp(block.timestamp + 600);
        h.roll(open);
        h.settle(id);

        Strategy memory s = h.getStrategy(id);
        (valTick,) = h.getValuation(open);
        assertGe(valTick, mid, "accrue valTick left the core");
        assertLt(valTick, mid + SPACING, "accrue valTick left the core");
        uint128 lv = _assertCore(id, mid);
        assertGt(uint256(s.cp.lActive), uint256(lv), "L_active should exceed Lv");
        assertGe(s.cp.lActive, liq, "external LP missing from L_active");
    }

    function _assertCore(uint256 id, int24 mid) internal view returns (uint128 lv) {
        Strategy memory s = h.getStrategy(id);
        for (uint8 i; i < s.legCount; ++i) {
            Leg memory leg = s.legs[i];
            if (leg.lower == mid && leg.upper == mid + SPACING && leg.liquidity > 0) return leg.liquidity;
        }
        revert("core leg missing");
    }
}
