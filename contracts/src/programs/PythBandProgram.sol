// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {FixedPointMathLib} from "solady/utils/FixedPointMathLib.sol";
import {IPyth} from "../interfaces/IPyth.sol";
import {IStrategyProgram} from "../interfaces/IStrategyProgram.sol";
import {ProgramCtx, Target} from "../interfaces/ITenureTypes.sol";

/// @title PythBandProgram: tick band centered on a Pyth USD price
/// @notice params = abi.encode(int24 halfWidth, uint16 coreWeightBps, uint8 token0Decimals,
///         uint8 token1Decimals, bool ethIsToken1).
///         Pyth `price * 10^expo` is USD per 1 ETH. View-only: the keeper pushes `updatePriceFeeds`.
///         `SEPOLIA_PYTH` is Ethereum Sepolia Pyth Core, not Unichain `0x2880aB155794e7179c9eE2e38200202908C17B43`.
contract PythBandProgram is IStrategyProgram {
    /// @dev Pyth ETH/USD price id.
    bytes32 public constant ETH_USD = 0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace;
    /// @dev Ethereum Sepolia Pyth Core.
    address public constant SEPOLIA_PYTH = 0xDd24F84d36BF92C65F92307595335bdFab5Bbd21;
    uint256 public constant MAX_STALENESS = 60;

    IPyth public immutable PYTH;
    bytes32 public immutable PRICE_ID;

    constructor(address pyth, bytes32 priceId) {
        PYTH = IPyth(pyth);
        PRICE_ID = priceId;
    }

    function encodeParams(
        int24 halfWidth,
        uint16 coreWeightBps,
        uint8 token0Decimals,
        uint8 token1Decimals,
        bool ethIsToken1
    ) external pure returns (bytes memory) {
        return abi.encode(halfWidth, coreWeightBps, token0Decimals, token1Decimals, ethIsToken1);
    }

    function computeTarget(PoolId, ProgramCtx calldata ctx, bytes calldata params)
        external
        view
        returns (Target memory t, bool shouldUpdate)
    {
        (int24 halfWidth, uint16 core, uint8 dec0, uint8 dec1, bool ethIsToken1) =
            abi.decode(params, (int24, uint16, uint8, uint8, bool));

        try PYTH.getPriceNoOlderThan(PRICE_ID, MAX_STALENESS) returns (IPyth.PythPrice memory px) {
            if (px.price <= 0) return (t, false);
            int24 center = TickMath.getTickAtSqrtPrice(_sqrtPriceX96(px.price, px.expo, dec0, dec1, ethIsToken1));
            t = _band(center, halfWidth, ctx.tickSpacing, core);
            shouldUpdate = ctx.curLower >= ctx.curUpper || t.lower != ctx.curLower || t.upper != ctx.curUpper;
        } catch {
            return (t, false);
        }
    }

    /// @dev USD/ETH = price * 10^expo.
    ///      ethIsToken1: raw token1/token0 = 10^(dec1-dec0) / usdPerEth = 10^(dec1-dec0-expo) / price.
    ///      otherwise the reciprocal. 2500 USD, decimals 6 and 18, ethIsToken1 => raw = 400_000_000.
    function _sqrtPriceX96(int64 price, int32 expo, uint8 dec0, uint8 dec1, bool ethIsToken1)
        internal
        pure
        returns (uint160)
    {
        int256 exp = int256(uint256(dec1)) - int256(uint256(dec0)) - int256(expo);
        uint256 p = uint256(uint64(price));
        uint256 num;
        uint256 den = 1;
        if (ethIsToken1) {
            if (exp >= 0) {
                if (exp > 77) return TickMath.MAX_SQRT_PRICE - 1;
                num = _pow10(uint256(exp));
                den = p;
            } else {
                uint256 n = uint256(-exp);
                if (n > 77) return TickMath.MIN_SQRT_PRICE;
                uint256 scale = _pow10(n);
                if (p > type(uint256).max / scale) return TickMath.MIN_SQRT_PRICE;
                num = 1;
                den = p * scale;
            }
        } else if (exp >= 0) {
            if (exp > 77) return TickMath.MIN_SQRT_PRICE;
            num = p;
            den = _pow10(uint256(exp));
        } else {
            uint256 n = uint256(-exp);
            if (n > 77) return TickMath.MAX_SQRT_PRICE - 1;
            uint256 scale = _pow10(n);
            if (p > type(uint256).max / scale) return TickMath.MAX_SQRT_PRICE - 1;
            num = p * scale;
        }
        return _ratioToSqrt(num, den);
    }

    /// @dev sqrt(num/den) * 2^96, clamped to a tick TickMath will accept.
    function _ratioToSqrt(uint256 num, uint256 den) internal pure returns (uint160) {
        if (den == 0 || _atLeast(num, den, 128)) return TickMath.MAX_SQRT_PRICE - 1;
        uint256 x;
        if (_atLeast(num, den, 64)) {
            x = FixedPointMathLib.sqrt(FixedPointMathLib.fullMulDiv(num, 1 << 128, den)) << 32;
        } else {
            x = FixedPointMathLib.sqrt(FixedPointMathLib.fullMulDiv(num, 1 << 192, den));
        }
        if (x < TickMath.MIN_SQRT_PRICE) return TickMath.MIN_SQRT_PRICE;
        if (x >= TickMath.MAX_SQRT_PRICE) return TickMath.MAX_SQRT_PRICE - 1;
        return uint160(x);
    }

    function _atLeast(uint256 num, uint256 den, uint8 shift) internal pure returns (bool) {
        if (den == 0) return true;
        if (den > type(uint256).max >> shift) return false;
        return num >= (den << shift);
    }

    function _pow10(uint256 e) internal pure returns (uint256 r) {
        r = 1;
        for (uint256 i; i < e; ++i) {
            r *= 10;
        }
    }

    function _band(int24 center, int24 halfWidth, int24 spacing, uint16 core) internal pure returns (Target memory t) {
        int24 lo = _floorToSpacing(_clamp24(int256(center) - int256(halfWidth)), spacing);
        int24 hi = _ceilToSpacing(_clamp24(int256(center) + int256(halfWidth)), spacing);
        int24 minT = TickMath.MIN_TICK / spacing * spacing;
        int24 maxT = TickMath.MAX_TICK / spacing * spacing;
        if (lo < minT) lo = minT;
        if (hi > maxT) hi = maxT;
        if (hi <= lo) hi = lo + spacing;
        t = Target({lower: lo, upper: hi, coreWeightBps: core});
    }

    function _clamp24(int256 v) internal pure returns (int24) {
        if (v < TickMath.MIN_TICK) return TickMath.MIN_TICK;
        if (v > TickMath.MAX_TICK) return TickMath.MAX_TICK;
        return int24(v);
    }

    function _floorToSpacing(int24 tick, int24 spacing) internal pure returns (int24) {
        int24 c = tick / spacing;
        if (tick < 0 && tick % spacing != 0) c--;
        return c * spacing;
    }

    function _ceilToSpacing(int24 tick, int24 spacing) internal pure returns (int24) {
        int24 c = tick / spacing;
        if (tick > 0 && tick % spacing != 0) c++;
        return c * spacing;
    }
}
