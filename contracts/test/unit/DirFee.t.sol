// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolSwapTest} from "@uniswap/v4-core/src/test/PoolSwapTest.sol";
import {DirFeeLib} from "../../src/libraries/DirFeeLib.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {CreateParams} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A6.1 — directional LP fee. Pure cases are the PRD worked example. The hook reads `Swap.fee`.
contract DirFeeLibTest is Test {
    uint24 internal constant FLAG = LPFeeLibrary.OVERRIDE_FEE_FLAG;

    function test_WorkedExample_AndSignFlip() public pure {
        // base 3000, dirFeeMaxBps 3000, skew +1e18 → 3900 zeroForOne, 2100 oneForZero.
        assertEq(DirFeeLib.overrideFee(3000, 3000, 1e18, true), 3900 | FLAG);
        assertEq(DirFeeLib.overrideFee(3000, 3000, 1e18, false), 2100 | FLAG);
        // skew −1e18 flips the two fees.
        assertEq(DirFeeLib.overrideFee(3000, 3000, -1e18, true), 2100 | FLAG);
        assertEq(DirFeeLib.overrideFee(3000, 3000, -1e18, false), 3900 | FLAG);
    }

    function test_FactorClamp_AndDirZero() public pure {
        // dirFeeMaxBps above the pool cap (the pool still rejects > 5000). factor < 0 → fee 0, flag set.
        // skew −1e18, zeroForOne: product = −2e18, factor = −1e18.
        assertEq(DirFeeLib.overrideFee(3000, 20_000, -1e18, true), FLAG);
        // skew +1e18, zeroForOne: product = 3e18, raw fee 12000, cap is 2 * base = 6000.
        assertEq(DirFeeLib.overrideFee(3000, 30_000, 1e18, true), 6000 | FLAG);
        // 2 * base would be 1_600_000, which is above MAX_LP_FEE.
        assertEq(DirFeeLib.overrideFee(800_000, 20_000, 1e18, true), LPFeeLibrary.MAX_LP_FEE | FLAG);
        // No override flag, so the stored dynamic fee is left alone.
        assertEq(DirFeeLib.overrideFee(3000, 0, 1e18, true), 0);
        assertEq(DirFeeLib.overrideFee(3000, 0, -1e18, false), 0);
        // skew 0 still overrides, and the fee equals the base.
        assertEq(DirFeeLib.overrideFee(3000, 3000, 0, true), 3000 | FLAG);
        assertEq(DirFeeLib.overrideFee(3000, 3000, 0, false), 3000 | FLAG);
    }

    function test_QuoteHoldings_AndEmptyNav() public pure {
        uint160 sqrtP = uint160(2) << 96; // P = 4
        (uint256 v0, uint256 v1) = DirFeeLib.quoteHoldings(1e18, 8e18, sqrtP, true);
        assertEq(v0, 1e18, "quote is token0");
        assertEq(v1, 2e18, "token1 / P");
        assertEq(DirFeeLib.skewWad(int256(v0) - int256(v1), v0 + v1), int256(-1e18) / 3);

        (v0, v1) = DirFeeLib.quoteHoldings(1e18, 1e18, sqrtP, false);
        assertEq(v0, 4e18, "token0 * P");
        assertEq(v1, 1e18, "quote is token1");
        assertEq(DirFeeLib.skewWad(int256(v0) - int256(v1), v0 + v1), int256(3e18) / 5);

        assertEq(DirFeeLib.skewWad(0, 0), 0);
        assertEq(DirFeeLib.skewWad(5, 4), int256(1e18));
        assertEq(DirFeeLib.skewWad(-5, 4), -int256(1e18));
    }
}

/// @notice A Funded book that is entirely token0 has skew +1e18, so a zeroForOne swap pays more than oneForZero.
contract DirFeeHookTest is TenureFixture {
    bytes32 internal constant SWAP_SIG = keccak256("Swap(bytes32,address,int128,int128,uint160,uint128,int24,uint24)");

    function test_PositiveSkew_ZeroForOneFeeAboveOneForZero() public {
        createDefaultPool();
        // Token0 only. DEFAULT's band contains spot, so the leftover token0 sits in the upper wing and idle.
        // v1 is 0 and skew is +1e18: zeroForOne fee 3900, oneForZero fee 2100 (base 3000, dir 3000).
        uint256 a0 = token0 == usdc ? 50_000 * USDC_UNIT : 20 ether;
        vm.prank(alice);
        h.deposit(defaultId, a0, 0, 0);

        uint24 zeroForOne = _swapFee(true);
        uint24 oneForZero = _swapFee(false);
        assertGt(zeroForOne, oneForZero, "zeroForOne fee");
        assertEq(zeroForOne, 3900);
        assertEq(oneForZero, 2100);
    }

    function test_BeforeSwap_DirFeeGasDeltaAtMost8k() public {
        createDefaultPool();
        uint256 a0 = token0 == usdc ? 50_000 * USDC_UNIT : 20 ether;
        vm.prank(alice);
        h.deposit(defaultId, a0, 0, 0);
        PoolKey memory hiKey = poolKey;

        CreateParams memory c = defaultParams();
        c.dirFeeMaxBps = 0;
        c.tickSpacing = 1; // a second pool; spacing 10 already exists
        vm.prank(curator);
        bytes32 loPid = h.createPool(c);
        PoolKey memory loKey = h.getPool(loPid).key;

        SwapParams memory sp =
            SwapParams({zeroForOne: true, amountSpecified: -1, sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1});
        // A fresh block, then one unmeasured call per pool, so the delta is the fee math and not a cold SLOAD.
        vm.roll(block.number + 1);
        uint256 gasHi = _warmedBeforeSwap(hiKey, sp);
        uint256 gasLo = _warmedBeforeSwap(loKey, sp);
        emit log_named_uint("gasHi", gasHi);
        emit log_named_uint("gasLo", gasLo);
        assertGe(gasHi, gasLo, "fee path cheaper than the zero path");
        emit log_named_uint("dirFee gas delta", gasHi - gasLo);
        assertLe(gasHi - gasLo, 8000);
    }

    /// @dev One tick of price limit. An empty side still emits `Swap` without walking the book to the min tick.
    function _swapFee(bool zeroForOne) internal returns (uint24 fee) {
        int24 tick = currentTick();
        uint160 limit = zeroForOne ? TickMath.getSqrtPriceAtTick(tick - 1) : TickMath.getSqrtPriceAtTick(tick + 1);
        SwapParams memory sp = SwapParams({zeroForOne: zeroForOne, amountSpecified: -1, sqrtPriceLimitX96: limit});
        vm.recordLogs();
        swapRouter.swap(poolKey, sp, PoolSwapTest.TestSettings({takeClaims: false, settleUsingBurn: false}), "");
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics.length == 0 || logs[i].topics[0] != SWAP_SIG) continue;
            (,,,,, fee) = abi.decode(logs[i].data, (int128, int128, uint160, uint128, int24, uint24));
            return fee;
        }
        revert("no Swap");
    }

    function _warmedBeforeSwap(PoolKey memory key, SwapParams memory sp) internal returns (uint256 used) {
        vm.prank(address(manager));
        hook.beforeSwap(address(this), key, sp, "");
        uint256 g0 = gasleft();
        vm.prank(address(manager));
        hook.beforeSwap(address(this), key, sp, "");
        used = g0 - gasleft();
    }
}
