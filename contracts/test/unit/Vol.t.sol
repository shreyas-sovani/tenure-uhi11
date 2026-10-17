// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {VolLib} from "../../src/libraries/VolLib.sol";
import {Fx} from "../utils/Fx.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";

/// @notice A2.2 — EWMA matches `fixtures/vol.json`.
contract VolLibTest is Test {
    function test_Vol_Fixtures() public {
        if (!Fx.exists("vol.json")) vm.skip(true);
        string memory json = Fx.load("vol.json");
        uint256 n = Fx.count(json);
        assertGe(n, 50);
        for (uint256 c; c < n; ++c) {
            _check(json, c);
        }
    }

    function _check(string memory json, uint256 c) internal pure {
        string memory base = string.concat(".cases[", vm.toString(c), "]");
        string[] memory ticks = vm.parseJsonStringArray(json, string.concat(base, ".input.blockOpenTicks"));
        string memory name = vm.parseJsonString(json, string.concat(base, ".name"));
        if (ticks.length < 2) return;

        uint128 ewma;
        int24 prev = int24(vm.parseInt(ticks[0]));
        for (uint256 i = 1; i < ticks.length; ++i) {
            string memory step = string.concat(base, ".output.steps[", vm.toString(i - 1), "]");
            int24 tick = int24(vm.parseInt(ticks[i]));
            int256 d = int256(tick) - int256(prev);
            ewma = VolLib.step(ewma, d);
            assertEq(d, Fx.i(json, string.concat(step, ".d")), name);
            assertEq(uint256(ewma), Fx.u(json, string.concat(step, ".ewmaVarWad")), name);
            assertEq(uint256(VolLib.sigma(ewma)), Fx.u(json, string.concat(step, ".sigmaWad")), name);
            prev = tick;
        }
    }
}

/// @notice The swap path commits vol in `afterSwap`, and that extra work stays within 10k gas.
contract VolHookTest is TenureFixture {
    function test_Vol_AfterSwapMatchesBlockOpenStep() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(200_000 * USDC_UNIT, 100 ether);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);

        uint256 b0 = block.number;
        int24 open0 = currentTick();
        vm.roll(b0 + 1);
        swapExactIn(true, token0 == weth ? 8 ether : 20_000 * USDC_UNIT);
        int24 open1 = currentTick();
        assertTrue(open1 != open0, "price did not move");

        // The next block's first swap records `open1` (the price the previous block left behind).
        vm.roll(b0 + 2);
        swapExactIn(false, token1 == weth ? 0.01 ether : 100 * USDC_UNIT);

        uint128 got = h.getVolatility(pid);
        uint128 want = VolLib.sigma(VolLib.step(0, int256(open1) - int256(open0)));
        assertEq(got, want);
    }

    function test_AfterSwap_VolGasDeltaAtMost10k() public {
        createDefaultPool();
        SwapParams memory sp =
            SwapParams({zeroForOne: true, amountSpecified: -1, sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1});

        // Warm both paths, then compare an afterSwap that commits vol with one that does not.
        // Block numbers are offsets from a single read; see ValuationHookTest.
        uint256 b0 = block.number;
        vm.roll(b0 + 1);
        _before(sp);
        _after(sp);
        vm.roll(b0 + 2);
        _after(sp);

        vm.roll(b0 + 3);
        _before(sp);
        uint256 g0 = gasleft();
        _after(sp);
        uint256 withVol = g0 - gasleft();

        vm.roll(b0 + 4);
        g0 = gasleft();
        _after(sp);
        uint256 bare = g0 - gasleft();

        uint256 delta = withVol > bare ? withVol - bare : bare - withVol;
        assertLe(delta, 10_000, "vol gas delta");
    }

    function _before(SwapParams memory sp) internal {
        vm.prank(address(manager));
        hook.beforeSwap(address(this), poolKey, sp, "");
    }

    function _after(SwapParams memory sp) internal {
        vm.prank(address(manager));
        hook.afterSwap(address(this), poolKey, sp, BalanceDelta.wrap(0), "");
    }
}
