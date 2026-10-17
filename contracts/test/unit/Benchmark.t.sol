// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {BenchmarkLib} from "../../src/libraries/BenchmarkLib.sol";
import {BenchmarkType} from "../../src/interfaces/ITenureTypes.sol";
import {Fx} from "../utils/Fx.sol";

/// @notice A2.4 — passive benchmark matches `fixtures/benchmark.json`.
contract BenchmarkLibTest is Test {
    uint256 internal constant U128 = type(uint128).max;

    function test_Benchmark_Fixtures() public {
        if (!Fx.exists("benchmark.json")) vm.skip(true);
        string memory json = Fx.load("benchmark.json");
        uint256 n = Fx.count(json);
        assertGe(n, 50);
        uint256 skipped;
        for (uint256 c; c < n; ++c) {
            skipped += _one(json, c);
        }
        assertLe(skipped, 2, "too many infeasible benchmark inits");
    }

    function _one(string memory json, uint256 c) internal view returns (uint256 skipped) {
        if (c == type(uint256).max) return _one(json, c);
        string memory base = string.concat(".cases[", vm.toString(c), "]");
        string memory fn = Fx.s(json, string.concat(base, ".fn"));
        if (_fn(fn, "feeDelta")) {
            _fee(json, base);
        } else if (_fn(fn, "nav")) {
            _nav(json, base);
        } else if (_fn(fn, "init")) {
            if (_initOverflows(json, base)) return 1;
            _init(json, base);
        } else {
            revert("unknown fn");
        }
    }

    /// @dev At a fixed price, raising either fee balance cannot lower benchmark NAV.
    function testFuzz_BenchmarkNav_NonDecreasingInFeeGrowth(uint96 f0, uint96 f1, uint96 d0, uint96 d1) public pure {
        uint160 sqrtP = TickMath.getSqrtPriceAtTick(0);
        (uint256 navBefore,) = BenchmarkLib.nav(1e18, -600, 600, f0, f1, sqrtP, 1e18, 1e18, false);
        (uint256 navAfter,) =
            BenchmarkLib.nav(1e18, -600, 600, uint256(f0) + d0, uint256(f1) + d1, sqrtP, 1e18, 1e18, false);
        assertGe(navAfter, navBefore);
    }

    function _fee(string memory json, string memory base) internal pure {
        uint256 got = BenchmarkLib.feeDelta(
            uint128(Fx.u(json, string.concat(base, ".input.liquidity"))),
            Fx.u(json, string.concat(base, ".input.fgNow")),
            Fx.u(json, string.concat(base, ".input.fgCp"))
        );
        assertEq(got, Fx.u(json, string.concat(base, ".output.fees")), Fx.s(json, string.concat(base, ".name")));
    }

    function _nav(string memory json, string memory base) internal pure {
        (uint256 navB, uint256 hodl) = BenchmarkLib.nav(
            uint128(Fx.u(json, string.concat(base, ".input.liquidity"))),
            int24(Fx.i(json, string.concat(base, ".input.lower"))),
            int24(Fx.i(json, string.concat(base, ".input.upper"))),
            Fx.u(json, string.concat(base, ".input.bFees0")),
            Fx.u(json, string.concat(base, ".input.bFees1")),
            uint160(Fx.u(json, string.concat(base, ".input.sqrtPriceVal"))),
            Fx.u(json, string.concat(base, ".input.xB")),
            Fx.u(json, string.concat(base, ".input.yB")),
            Fx.u(json, string.concat(base, ".input.q")) == 0
        );
        string memory name = Fx.s(json, string.concat(base, ".name"));
        assertEq(navB, Fx.u(json, string.concat(base, ".output.navB")), name);
        assertEq(hodl, Fx.u(json, string.concat(base, ".output.hodl")), name);
    }

    function _init(string memory json, string memory base) internal view {
        int24 band;
        if (Fx.has(json, string.concat(base, ".input.bandWidth"))) {
            band = int24(Fx.i(json, string.concat(base, ".input.bandWidth")));
        }
        BenchmarkLib.Init memory r = BenchmarkLib.init(
            Fx.u(json, string.concat(base, ".input.navB0")),
            int24(Fx.i(json, string.concat(base, ".input.valTick"))),
            uint160(Fx.u(json, string.concat(base, ".input.sqrtPriceVal"))),
            int24(Fx.i(json, string.concat(base, ".input.spacing"))),
            _type(json, base),
            band,
            Fx.u(json, string.concat(base, ".input.q")) == 0
        );
        string memory name = Fx.s(json, string.concat(base, ".name"));
        assertEq(r.xB, Fx.u(json, string.concat(base, ".output.xB")), name);
        assertEq(r.yB, Fx.u(json, string.concat(base, ".output.yB")), name);
        assertEq(uint256(r.liquidity), Fx.u(json, string.concat(base, ".output.liquidity")), name);
        assertEq(int256(r.lower), Fx.i(json, string.concat(base, ".output.lower")), name);
        assertEq(int256(r.upper), Fx.i(json, string.concat(base, ".output.upper")), name);
    }

    /// @dev Two extreme-price inits ask for more than `uint128` liquidity, which a v4 position cannot hold.
    function _initOverflows(string memory json, string memory base) internal pure returns (bool) {
        return Fx.u(json, string.concat(base, ".output.liquidity")) > U128;
    }

    function _type(string memory json, string memory base) internal pure returns (BenchmarkType) {
        string memory typ = Fx.s(json, string.concat(base, ".input.type"));
        if (_fn(typ, "Band")) return BenchmarkType.Band;
        return BenchmarkType.FullRange;
    }

    function _fn(string memory a, string memory b) internal pure returns (bool) {
        return keccak256(bytes(a)) == keccak256(bytes(b));
    }
}
