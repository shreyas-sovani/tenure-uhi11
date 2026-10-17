// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {PriceMemoryLib} from "../../src/libraries/PriceMemoryLib.sol";
import {Fx} from "../utils/Fx.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";

/// @notice A2.1 — ring mean matches `fixtures/valuation.json`.
contract ValuationLibTest is Test {
    PriceMemoryLib.Header internal hdr;
    mapping(uint256 => uint256) internal ring;

    function test_Valuation_Fixtures() public {
        if (!Fx.exists("valuation.json")) vm.skip(true);
        string memory json = Fx.load("valuation.json");
        uint256 n = Fx.count(json);
        assertGe(n, 50);
        for (uint256 c; c < n; ++c) {
            _check(json, c);
        }
    }

    function _check(string memory json, uint256 c) internal {
        string memory base = string.concat(".cases[", vm.toString(c), "]");
        string[] memory ticks = vm.parseJsonStringArray(json, string.concat(base, ".input.ring"));
        uint256 len = ticks.length;
        assertGt(len, 0);
        assertLe(len, 64);

        int24 first = int24(vm.parseInt(ticks[0]));
        PriceMemoryLib.init(hdr, ring, uint8(len), first);
        uint256 b = 1;
        for (uint256 i = 1; i < len; ++i) {
            vm.roll(b);
            bool pushed = PriceMemoryLib.observe(hdr, ring, int24(vm.parseInt(ticks[i])));
            assertTrue(pushed, "observe");
            ++b;
        }

        int24 got = PriceMemoryLib.valTick(hdr);
        int24 want = int24(Fx.i(json, string.concat(base, ".output.valTick")));
        string memory name = Fx.s(json, string.concat(base, ".name"));
        assertEq(got, want, name);
        assertEq(
            uint256(TickMath.getSqrtPriceAtTick(got)), Fx.u(json, string.concat(base, ".output.sqrtPriceVal")), name
        );
    }
}

/// @notice A2.1 — a one-block price spike moves the valuation by less than 1/K of the spike, and `beforeSwap`
///         stays within the gas budget when it only records the block-open tick.
contract ValuationHookTest is TenureFixture {
    function test_Valuation_SingleBlockSpikeBounded() public {
        createDefaultPool();
        (uint256 a0, uint256 a1) = usdcWethAmounts(500_000 * USDC_UNIT, 250 ether);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);

        (int24 valBefore,) = h.getValuation(pid);
        int24 spotBefore = currentTick();

        vm.roll(block.number + 1);
        uint256 sell0 = token0 == weth ? 8 ether : 20_000 * USDC_UNIT;
        swapExactIn(true, sell0);

        int24 spotAfter = currentTick();
        (int24 valAfter,) = h.getValuation(pid);

        uint256 spike = _abs(int256(spotAfter) - int256(spotBefore));
        uint256 moved = _abs(int256(valAfter) - int256(valBefore));
        uint256 k = h.getPool(pid).kTwap;
        assertGt(spike, k, "spike smaller than K");
        assertLt(moved * k, spike, "valuation moved by >= 1/K of the spike");
    }

    function test_BeforeSwap_GasAtMost25k() public {
        createDefaultPool();
        SwapParams memory sp =
            SwapParams({zeroForOne: true, amountSpecified: -1, sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1});
        // Capture once: solc may reuse the first `block.number` read for the rest of the call, so a later
        // `block.number + 1` would not advance. Warm the account, then measure a new block's observe.
        uint256 b0 = block.number;
        vm.roll(b0 + 1);
        vm.prank(address(manager));
        hook.beforeSwap(address(this), poolKey, sp, "");

        vm.roll(b0 + 2);
        uint256 g0 = gasleft();
        vm.prank(address(manager));
        hook.beforeSwap(address(this), poolKey, sp, "");
        uint256 used = g0 - gasleft();
        assertLe(used, 25_000, "beforeSwap");
    }

    function _abs(int256 x) internal pure returns (uint256) {
        return uint256(x < 0 ? -x : x);
    }
}
