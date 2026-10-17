// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {ScoringLib} from "../../src/libraries/ScoringLib.sol";
import {Fixed} from "../../src/libraries/Fixed.sol";
import {Stats} from "../../src/interfaces/ITenureTypes.sol";
import {Fx} from "../utils/Fx.sol";

/// @notice A2.5 — observation statistics match `fixtures/scoring.json` (exact integers; the 1e-9 budget is slack).
contract ScoringLibTest is Test {
    using ScoringLib for Stats;

    Stats internal st;

    function test_Scoring_Fixtures_0() public {
        _band(0, 8);
    }

    function test_Scoring_Fixtures_1() public {
        _band(8, 16);
    }

    function test_Scoring_Fixtures_2() public {
        _band(16, 24);
    }

    function test_Scoring_Fixtures_3() public {
        _band(24, 32);
    }

    function test_Scoring_Fixtures_4() public {
        _band(32, 40);
    }

    function test_Scoring_Fixtures_5() public {
        _band(40, 48);
    }

    function test_Scoring_Fixtures_6() public {
        _band(48, type(uint256).max);
    }

    /// @dev Separate tests: one walk of every case exceeds the block gas limit.
    function _band(uint256 from, uint256 to) internal {
        if (!Fx.exists("scoring.json")) vm.skip(true);
        string memory json = Fx.load("scoring.json");
        uint256 n = Fx.count(json);
        if (from == 0) assertGe(n, 50);
        if (to > n) to = n;
        for (uint256 c = from; c < to; ++c) {
            string memory base = string.concat(".cases[", vm.toString(c), "]");
            string memory fn = Fx.s(json, string.concat(base, ".fn"));
            if (keccak256(bytes(fn)) == keccak256("series")) _series(json, base);
            else _evidence(json, base);
        }
    }

    function testFuzz_Scoring_TFinite_DDInRange(uint128 a, uint128 b, uint128 c, uint128 d) public {
        a = uint128(bound(a, 1e6, 1e24));
        b = uint128(bound(b, 1e6, 1e24));
        c = uint128(bound(c, 1e6, 1e24));
        d = uint128(bound(d, 1e6, 1e24));
        ScoringLib.reset(st, a, a);
        (, int256 t1, uint32 dd1) = ScoringLib.observe(st, a, b, a, c);
        (, int256 t2, uint32 dd2) = ScoringLib.observe(st, b, c, c, d);
        (, int256 t3, uint32 dd3) = ScoringLib.observe(st, c, d, d, a);
        assertLe(dd1, 10_000);
        assertLe(dd2, 10_000);
        assertLe(dd3, 10_000);
        // `t` is a WAD integer. Reaching here means the score finished; n < 3 forces the first two to 0.
        assertEq(t1, 0);
        assertEq(t2, 0);
        t3;
    }

    function _series(string memory json, string memory base) internal {
        if (bytes(base).length == type(uint256).max) _series(json, base);
        ScoringLib.reset(st, 0, 0);
        string[] memory s = vm.parseJsonStringArray(json, string.concat(base, ".input.sSeries"));
        string[] memory b = vm.parseJsonStringArray(json, string.concat(base, ".input.bSeries"));
        assertEq(s.length, b.length);
        string memory name = Fx.s(json, string.concat(base, ".name"));
        for (uint256 i = 1; i < s.length; ++i) {
            uint256 sPrev = vm.parseUint(s[i - 1]);
            uint256 sNow = vm.parseUint(s[i]);
            uint256 bPrev = vm.parseUint(b[i - 1]);
            uint256 bNow = vm.parseUint(b[i]);
            (int256 alpha, int256 t, uint32 dd) = ScoringLib.observe(st, sPrev, sNow, bPrev, bNow);
            string memory step = string.concat(base, ".output.steps[", vm.toString(i - 1), "]");
            assertEq(alpha, Fx.i(json, string.concat(step, ".alpha")), name);
            assertEq(t, Fx.i(json, string.concat(step, ".t")), name);
            assertEq(uint256(dd), Fx.u(json, string.concat(step, ".ddBps")), name);
            assertEq(
                uint256(ScoringLib.consistencyBps(st.nPos, st.n)), Fx.u(json, string.concat(step, ".consBps")), name
            );
            (int256 mean, uint256 std) = _meanStd(st.sumA, st.sumA2, st.n);
            _near(mean, Fx.i(json, string.concat(step, ".mean")), name);
            _near(int256(std), Fx.i(json, string.concat(step, ".std")), name);
            assertEq(uint256(st.n), Fx.u(json, string.concat(step, ".stats.n")), name);
            assertEq(uint256(st.nPos), Fx.u(json, string.concat(step, ".stats.nPos")), name);
            assertEq(st.sumA, Fx.i(json, string.concat(step, ".stats.sumA")), name);
            assertEq(st.sumA2, Fx.i(json, string.concat(step, ".stats.sumA2")), name);
            assertEq(st.R, Fx.u(json, string.concat(step, ".stats.R")), name);
            assertEq(st.peakR, Fx.u(json, string.concat(step, ".stats.peakR")), name);
            assertEq(uint256(st.maxDDBps), Fx.u(json, string.concat(step, ".stats.maxDDBps")), name);
        }
    }

    function _evidence(string memory json, string memory base) internal pure {
        string[] memory alphas = vm.parseJsonStringArray(json, string.concat(base, ".input.alphas"));
        int256 sumA;
        int256 sumA2;
        for (uint256 i; i < alphas.length; ++i) {
            int256 a = vm.parseInt(alphas[i]);
            sumA += a;
            sumA2 += (a * a) / int256(Fixed.WAD);
        }
        int256 t = ScoringLib.evidence(sumA, sumA2, alphas.length);
        _near(t, Fx.i(json, string.concat(base, ".output.t")), Fx.s(json, string.concat(base, ".name")));
    }

    function _meanStd(int256 sumA, int256 sumA2, uint256 n) internal pure returns (int256 mean, uint256 std) {
        mean = sumA / int256(n);
        int256 variance = sumA2 / int256(n) - (mean * mean) / int256(Fixed.WAD);
        uint256 v = variance > int256(1e6) ? uint256(variance) : 1e6;
        std = Fixed.sqrtWad(v);
    }

    /// @dev |got − want| / |want| ≤ 1e-9, with an absolute slack of 1 for tiny values.
    function _near(int256 got, int256 want, string memory name) internal pure {
        if (got == want) return;
        uint256 diff = uint256(got > want ? got - want : want - got);
        uint256 scale = uint256(want >= 0 ? want : -want);
        if (scale == 0) {
            assertLe(diff, 1, name);
            return;
        }
        assertLe(diff * 1e9, scale, name);
    }
}
