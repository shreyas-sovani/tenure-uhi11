// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {Fx} from "../utils/Fx.sol";
import {LadderLib} from "../../src/libraries/LadderLib.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {ITenureEvents} from "../../src/interfaces/ITenureEvents.sol";
import {
    Stage,
    Ladder,
    Strategy,
    PoolConfig,
    CreateParams,
    RegisterParams,
    Target,
    FreezeReason
} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A4.1 — `LadderLib` matches `fixtures/ladder.json`.
contract LadderLibTest is Test {
    function test_Ladder_Fixtures() public {
        if (!Fx.exists("ladder.json")) vm.skip(true);
        string memory json = Fx.load("ladder.json");
        uint256 n = Fx.count(json);
        assertGe(n, 80);
        for (uint256 c; c < n; ++c) {
            string memory fn = Fx.s(json, Fx.p(c, ".fn"));
            if (keccak256(bytes(fn)) == keccak256("deflatedT1")) _deflate(json, c);
            else _eval(json, c);
        }
    }

    function _deflate(string memory json, uint256 c) internal pure {
        string memory name = Fx.s(json, Fx.p(c, ".name"));
        int256 got = LadderLib.deflatedT1(
            int128(int256(Fx.u(json, Fx.p(c, ".input.t1")))),
            uint16(Fx.u(json, Fx.p(c, ".input.kDeflate"))),
            Fx.u(json, Fx.p(c, ".input.shadowsByManager"))
        );
        assertEq(got, Fx.i(json, Fx.p(c, ".output.deflatedT1")), name);
    }

    function _eval(string memory json, uint256 c) internal pure {
        string memory base = Fx.p(c, "");
        string memory name = Fx.s(json, string.concat(base, ".name"));
        Ladder memory p = _ladder(json, base);
        LadderLib.Result memory r = LadderLib.evaluate(
            LadderLib.Input({
                stage: _stage(Fx.s(json, string.concat(base, ".input.stage"))),
                n: uint32(Fx.u(json, string.concat(base, ".input.stats.n"))),
                t: Fx.i(json, string.concat(base, ".input.stats.t")),
                tWindow: Fx.i(json, string.concat(base, ".input.stats.tWindow")),
                maxDDBps: uint32(Fx.u(json, string.concat(base, ".input.stats.maxDDBps"))),
                consBps: uint16(Fx.u(json, string.concat(base, ".input.stats.consBps"))),
                shadowsByManager: uint8(Fx.u(json, string.concat(base, ".input.shadowsByManager"))),
                fundedCount: Fx.u(json, string.concat(base, ".input.fundedCount")),
                maxFunded: uint8(Fx.u(json, string.concat(base, ".input.params.maxFundedStrategies")))
            }),
            p
        );
        assertEq(uint256(r.next), uint256(_stage(Fx.s(json, string.concat(base, ".output.next")))), name);
        assertEq(r.eligibleSeeded, Fx.b(json, string.concat(base, ".output.eligibleSeeded")), name);
        assertEq(r.fundedBlocked, Fx.b(json, string.concat(base, ".output.fundedBlocked")), name);
        assertEq(r.frozen, Fx.b(json, string.concat(base, ".output.frozen")), name);
        assertEq(r.slash, Fx.b(json, string.concat(base, ".output.slash")), name);
        assertEq(r.retired, Fx.b(json, string.concat(base, ".output.retired")), name);
    }

    function _ladder(string memory json, string memory base) internal pure returns (Ladder memory p) {
        string memory k = string.concat(base, ".input.params.");
        p.n1 = uint32(Fx.u(json, string.concat(k, "n1")));
        p.n2 = uint32(Fx.u(json, string.concat(k, "n2")));
        p.t1 = int128(Fx.i(json, string.concat(k, "t1")));
        p.t2 = int128(Fx.i(json, string.concat(k, "t2")));
        p.d1 = uint32(Fx.u(json, string.concat(k, "d1")));
        p.d2 = uint32(Fx.u(json, string.concat(k, "d2")));
        p.c1 = uint16(Fx.u(json, string.concat(k, "c1")));
        p.dKill = uint32(Fx.u(json, string.concat(k, "dKill")));
        p.wKill = uint32(Fx.u(json, string.concat(k, "wKill")));
        p.tKill = int128(Fx.i(json, string.concat(k, "tKill")));
        p.dSlash = uint32(Fx.u(json, string.concat(k, "dSlash")));
        p.slashBps = uint16(Fx.u(json, string.concat(k, "slashBps")));
        p.mEarly = uint32(Fx.u(json, string.concat(k, "mEarly")));
        p.kDeflate = uint16(Fx.u(json, string.concat(k, "kDeflate")));
        p.nMax = uint32(Fx.u(json, string.concat(k, "nMax")));
        p.bMin = 1;
        p.maxShadows = 1;
    }

    function _stage(string memory s) internal pure returns (Stage) {
        bytes32 h = keccak256(bytes(s));
        if (h == keccak256("None")) return Stage.None;
        if (h == keccak256("Shadow")) return Stage.Shadow;
        if (h == keccak256("Seeded")) return Stage.Seeded;
        if (h == keccak256("Funded")) return Stage.Funded;
        if (h == keccak256("Frozen")) return Stage.Frozen;
        if (h == keccak256("Retired")) return Stage.Retired;
        revert("stage");
    }
}

/// @notice Hook transitions: not-yet, postBond, fast-track, nMax retire, Seeded→Funded, and the funded cap.
contract LadderHookTest is TenureFixture {
    function test_PostBond_NotYetThenEligible() public {
        createPoolWith(_pool(4, 8, 0, int128(0)));
        vm.prank(manager1);
        uint256 id = h.registerStrategy(_reg());
        (uint256 a0, uint256 a1) = usdcWethAmounts(2000 * USDC_UNIT, 1 ether);
        vm.prank(manager1);
        vm.expectRevert(ITenureErrors.NotEligible.selector);
        h.postBond(id, a0, a1);

        _settle(id);
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.NotManager.selector);
        h.postBond(id, a0, a1);

        vm.expectEmit(true, false, false, true, address(hook));
        emit ITenureEvents.Promoted(id, Stage.Shadow, Stage.Seeded);
        vm.prank(manager1);
        uint256 sh = h.postBond(id, a0, a1);
        Strategy memory s = h.getStrategy(id);
        assertEq(uint256(s.stage), uint256(Stage.Seeded));
        assertEq(s.bondedShares, sh);
        assertGt(s.totalShares, 1);
        assertGt(s.legCount, 0);
        assertEq(s.stats.n, 0);
        assertEq(h.getPool(pid).fundedIds.length, 0);
    }

    function test_FastTrack_SkipsEvidenceButRequiresBond() public {
        createPoolWith(_pool(100, 8, 0, int128(0)));
        vm.prank(manager1);
        uint256 id = h.registerStrategy(_reg());
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.NotCurator.selector);
        h.fastTrack(id);
        vm.expectEmit(true, true, false, true, address(hook));
        emit ITenureEvents.FastTracked(id, curator);
        vm.prank(curator);
        h.fastTrack(id);
        assertTrue(h.isFastTracked(id));

        vm.prank(manager1);
        vm.expectRevert();
        h.postBond(id, 1, 0);

        (uint256 a0, uint256 a1) = usdcWethAmounts(2000 * USDC_UNIT, 1 ether);
        vm.prank(manager1);
        h.postBond(id, a0, a1);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Seeded));
    }

    function test_Settle_RetiresAtNMaxWhenNotEligible() public {
        createPoolWith(_pool(2, 8, 10_000, int128(0)));
        vm.prank(manager1);
        uint256 id = h.registerStrategy(_reg());
        uint256 bal = usdc.balanceOf(manager1);
        _settle(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Shadow));
        _settle(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Retired));
        assertEq(h.getStrategy(id).legCount, 0);
        assertEq(usdc.balanceOf(manager1), bal + 22.5e6);
    }

    function test_Settle_PromotesSeededToFunded_AndRespectsCap() public {
        createPoolWith(_pool(1, 1, 0, int128(0)));
        vm.prank(manager1);
        uint256 id = h.registerStrategy(_reg());
        _settle(id);
        (uint256 a0, uint256 a1) = usdcWethAmounts(2000 * USDC_UNIT, 1 ether);
        vm.prank(manager1);
        h.postBond(id, a0, a1);
        _settle(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));
        assertEq(h.getPool(pid).fundedIds.length, 1);
        assertEq(h.getPool(pid).fundedIds[0], id);

        vm.prank(manager1);
        uint256 id2 = h.registerStrategy(_reg());
        _settle(id2);
        vm.prank(manager1);
        h.postBond(id2, a0, a1);
        _settle(id2);
        assertEq(uint256(h.getStrategy(id2).stage), uint256(Stage.Seeded));
    }

    function test_Settle_FreezesFundedWhenWindowEvidenceIsShort() public {
        CreateParams memory c = _pool(10, 8, 0, int128(0));
        c.ladder.dKill = 10_000;
        c.ladder.wKill = 1;
        c.ladder.tKill = 1;
        createPoolWith(c);
        vm.prank(manager1);
        uint256 id = h.registerStrategy(_reg());
        _settle(id);
        (uint256 a0, uint256 a1) = usdcWethAmounts(2000 * USDC_UNIT, 1 ether);
        vm.prank(manager1);
        h.postBond(id, a0, a1);
        _settle(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));

        vm.warp(block.timestamp + 600);
        h.roll(pid);
        vm.expectEmit(true, false, false, true, address(hook));
        emit ITenureEvents.Frozen(id, FreezeReason.WindowEvidence);
        h.settle(id);
        Strategy memory s = h.getStrategy(id);
        assertEq(uint256(s.stage), uint256(Stage.Frozen));
        assertEq(s.operator, address(0));
        assertGt(s.unbondAt, block.timestamp);
        assertEq(h.getPool(pid).fundedIds.length, 0);
        assertEq(s.target.lower, h.getStrategy(h.getPool(pid).defaultStrategyId).target.lower);
    }

    function _pool(uint32 nMax, uint8 maxFunded, uint16 c1, int128 t1) internal view returns (CreateParams memory c) {
        c = defaultParams();
        c.ladder.n1 = 1;
        c.ladder.n2 = 1;
        c.ladder.nMax = nMax;
        c.ladder.t1 = t1;
        c.ladder.t2 = 0;
        c.ladder.c1 = c1;
        c.ladder.d1 = 10_000;
        c.ladder.d2 = 10_000;
        c.maxFundedStrategies = maxFunded;
        c.ladder.bMin = 1000 * USDC_UNIT;
    }

    function _reg() internal view returns (RegisterParams memory p) {
        int24 mid = initTick();
        p = RegisterParams({
            pool: pid,
            manager: manager1,
            operator: bob,
            program: address(0),
            programParams: "",
            initialTarget: Target({lower: mid - 100, upper: mid + 100, coreWeightBps: 10_000}),
            perfFeeBps: 100,
            gate: address(0),
            backtestHash: bytes32(0),
            claimedAlphaBps: 0,
            claimedDDBps: 0,
            agentId: 0
        });
    }

    function _settle(uint256 id) internal {
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(id);
    }
}
