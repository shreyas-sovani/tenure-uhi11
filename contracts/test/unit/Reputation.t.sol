// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Vm} from "forge-std/Vm.sol";
import {Test} from "forge-std/Test.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {ITenureEvents} from "../../src/interfaces/ITenureEvents.sol";
import {ITenureHook} from "../../src/interfaces/ITenureHook.sol";
import {IReputationSink} from "../../src/interfaces/IReputationSink.sol";
import {ERC8004Sink} from "../../src/sinks/ERC8004Sink.sol";
import {MockReputationRegistry} from "../../src/mocks/MockReputationRegistry.sol";
import {RepEvent, Stage, CreateParams, RegisterParams, Target} from "../../src/interfaces/ITenureTypes.sol";

/// @dev `record` reverts. The ladder transition must still complete.
contract RevertSink is IReputationSink {
    function record(uint256, uint256, RepEvent, int256) external pure {
        revert("sink");
    }
}

/// @dev Burns every gas it is given. The hook forwards at most 300_000.
contract GasGriefSink is IReputationSink {
    function record(uint256, uint256, RepEvent, int256) external pure {
        assembly {
            let x := 1
            for {} 1 {} {
                x := keccak256(0x00, 0x20)
                mstore(0x00, x)
            }
        }
    }
}

/// @dev Calls `take` on the PoolManager. Inside the hook's unlock this would leave a currency delta and
///      revert the whole transition. The hook must call the sink only after that unlock returns.
contract DeltaSink is IReputationSink {
    IPoolManager internal immutable pm;
    address internal immutable token;

    constructor(address pm_, address token_) {
        pm = IPoolManager(pm_);
        token = token_;
    }

    function record(uint256, uint256, RepEvent, int256) external {
        pm.take(Currency.wrap(token), address(this), 1);
    }
}

/// @notice A6.6 — ERC-8004 sink. A zero sink and a zero `agentId` stay no-ops.
contract ReputationTest is TenureFixture {
    function test_Promotion_ThenSlashAndFreeze_RecordsScore() public {
        MockReputationRegistry reg = new MockReputationRegistry();
        ERC8004Sink sink = new ERC8004Sink(address(reg));

        vm.prank(curator);
        vm.expectRevert(ITenureErrors.NotCurator.selector);
        h.setReputationSink(address(sink));

        _fastLadder();
        vm.prank(alice);
        vm.expectRevert(ITenureErrors.NotCurator.selector);
        h.setReputationSink(address(sink));
        vm.prank(curator);
        h.setReputationSink(address(sink));

        uint256 id = _register(8004);
        assertTrue(id != 8004);
        _settle(id);

        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.expectEmit(true, false, false, true, address(hook));
        emit ITenureEvents.Promoted(id, Stage.Shadow, Stage.Seeded);
        vm.prank(manager1);
        h.postBond(id, a0, a1);
        // One observation is not enough for an evidence score, so this promotion reports 0.
        _assertLast(reg, 8004, 0, "promoted");
        assertEq(reg.count(), 1);

        _settle(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));
        _assertLast(reg, 8004, 0, "promoted");
        assertEq(reg.count(), 2);

        _seedBook();
        _churn();
        _settle(id);
        _churn();
        _settle(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));
        assertEq(reg.count(), 2);

        uint256 bonded = h.getStrategy(id).bondedShares;
        vm.recordLogs();
        _churn();
        _settle(id);

        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Frozen));
        assertLt(h.getStrategy(id).bondedShares, bonded);
        assertEq(reg.count(), 4);

        int256 score = h.getLadderProgress(id).t;
        assertTrue(score != 0);
        assertLe(score, int256(type(int128).max));
        assertGe(score, int256(type(int128).min));

        MockReputationRegistry.Call memory latest = reg.last();
        assertEq(latest.agentId, 8004);
        assertEq(latest.valueDecimals, 18);
        assertEq(latest.tag1, "tenure");
        assertEq(latest.tag2, "frozen");
        assertEq(int256(latest.value), score);

        MockReputationRegistry.Call[] memory calls = _recorded(address(reg));
        assertEq(calls.length, 2);
        assertEq(calls[0].tag1, "tenure");
        assertEq(calls[0].tag2, "slashed");
        assertEq(calls[0].valueDecimals, 18);
        assertEq(calls[0].agentId, 8004);
        assertEq(int256(calls[0].value), score);
        assertEq(calls[1].tag2, "frozen");
        assertEq(int256(calls[1].value), score);
    }

    function test_ZeroAgent_PromotionSkipsSink() public {
        createDefaultPool();
        MockReputationRegistry reg = new MockReputationRegistry();
        ERC8004Sink sink = new ERC8004Sink(address(reg));
        vm.prank(curator);
        h.setReputationSink(address(sink));

        uint256 id = _register(0);
        vm.prank(curator);
        h.fastTrack(id);
        (uint256 a0, uint256 a1) = usdcWethAmounts(2000 * USDC_UNIT, 1 ether);
        vm.expectEmit(true, false, false, true, address(hook));
        emit ITenureEvents.Promoted(id, Stage.Shadow, Stage.Seeded);
        vm.prank(manager1);
        h.postBond(id, a0, a1);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Seeded));
        assertEq(reg.count(), 0);
    }

    function test_RevertAndGrief_TransitionCompletes() public {
        createDefaultPool();
        RevertSink reverting = new RevertSink();
        GasGriefSink grief = new GasGriefSink();
        uint256 revertId = _register(11);
        vm.prank(curator);
        h.setReputationSink(address(reverting));
        vm.prank(curator);
        h.fastTrack(revertId);
        (uint256 a0, uint256 a1) = usdcWethAmounts(2000 * USDC_UNIT, 1 ether);
        vm.prank(manager1);
        h.postBond(revertId, a0, a1);
        assertEq(uint256(h.getStrategy(revertId).stage), uint256(Stage.Seeded));

        uint256 griefId = _register(12);
        vm.prank(curator);
        h.setReputationSink(address(grief));
        vm.prank(curator);
        h.fastTrack(griefId);

        uint256 before = gasleft();
        vm.prank(manager1);
        (bool ok, bytes memory ret) =
            address(h).call{gas: 10_000_000}(abi.encodeCall(ITenureHook.postBond, (griefId, a0, a1)));
        uint256 used = before - gasleft();

        // An escaped loop would burn the 10_000_000 gas passed to `postBond` and return empty returndata.
        assertTrue(ok, string(ret));
        assertEq(uint256(h.getStrategy(griefId).stage), uint256(Stage.Seeded));
        assertGt(used, 100_000);
        assertLt(used, 8_000_000);
        assertGt(gasleft(), 20_000_000);
    }

    function test_SinkTake_DoesNotRevertPromotion() public {
        createDefaultPool();
        DeltaSink sink = new DeltaSink(address(manager), address(token0));
        vm.prank(curator);
        h.setReputationSink(address(sink));
        uint256 id = _register(77);
        vm.prank(curator);
        h.fastTrack(id);
        (uint256 a0, uint256 a1) = usdcWethAmounts(2000 * USDC_UNIT, 1 ether);
        vm.prank(manager1);
        h.postBond(id, a0, a1);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Seeded));
    }

    function _fastLadder() internal {
        CreateParams memory c = defaultParams();
        c.ladder.n1 = 1;
        c.ladder.n2 = 1;
        c.ladder.nMax = 20;
        c.ladder.t1 = 0;
        c.ladder.t2 = 0;
        c.ladder.c1 = 0;
        c.ladder.d1 = 10_000;
        c.ladder.d2 = 10_000;
        c.ladder.dKill = 10_000;
        c.ladder.dSlash = 10_000;
        c.ladder.wKill = 3;
        c.ladder.tKill = type(int128).max;
        c.ladder.mEarly = 12;
        c.ladder.slashBps = 5000;
        c.ladder.bMin = 1000 * USDC_UNIT;
        createPoolWith(c);
    }

    function _register(uint256 agentId) internal returns (uint256 id) {
        int24 mid = initTick();
        vm.prank(manager1);
        id = h.registerStrategy(
            RegisterParams({
                pool: pid,
                manager: manager1,
                operator: bob,
                program: address(0),
                programParams: "",
                initialTarget: Target({lower: mid - 600, upper: mid + 600, coreWeightBps: 10_000}),
                perfFeeBps: 0,
                gate: address(0),
                backtestHash: bytes32(0),
                claimedAlphaBps: 0,
                claimedDDBps: 0,
                agentId: agentId
            })
        );
    }

    function _seedBook() internal {
        (uint256 a0, uint256 a1) = usdcWethAmounts(200_000 * USDC_UNIT, 100 ether);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);
    }

    function _churn() internal {
        for (uint256 i; i < 6; ++i) {
            vm.roll(block.number + 1);
            bool zeroForOne = i % 2 == 0;
            swapExactIn(zeroForOne, _size(zeroForOne));
        }
    }

    function _size(bool zeroForOne) internal view returns (uint256) {
        return
            zeroForOne ? (token0 == weth ? 1 ether : 2000 * USDC_UNIT) : (token1 == weth ? 1 ether : 2000 * USDC_UNIT);
    }

    function _settle(uint256 id) internal {
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(id);
    }

    function _assertLast(MockReputationRegistry reg, uint256 agentId, int128 value, string memory tag2) internal view {
        MockReputationRegistry.Call memory c = reg.last();
        assertEq(c.agentId, agentId);
        assertEq(int256(c.value), int256(value));
        assertEq(c.valueDecimals, 18);
        assertEq(c.tag1, "tenure");
        assertEq(c.tag2, tag2);
    }

    function _recorded(address reg) internal view returns (MockReputationRegistry.Call[] memory out) {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        bytes32 topic = MockReputationRegistry.Recorded.selector;
        uint256 n;
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter == reg && logs[i].topics.length > 0 && logs[i].topics[0] == topic) ++n;
        }
        out = new MockReputationRegistry.Call[](n);
        uint256 w;
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter != reg || logs[i].topics.length == 0 || logs[i].topics[0] != topic) continue;
            (uint256 agentId, int128 value, uint8 dec, string memory tag1, string memory tag2) =
                abi.decode(logs[i].data, (uint256, int128, uint8, string, string));
            out[w++] = MockReputationRegistry.Call(agentId, value, dec, tag1, tag2);
        }
    }
}

/// @notice Direct `giveFeedback` encoding: tags, decimals, and the int128 clamp.
contract ERC8004SinkTest is Test {
    function test_GiveFeedback_TagsDecimalsAndClamp() public {
        MockReputationRegistry reg = new MockReputationRegistry();
        ERC8004Sink sink = new ERC8004Sink(address(reg));
        assertEq(address(sink.registry()), address(reg));

        sink.record(9, 8004, RepEvent.Promoted, 123e18);
        MockReputationRegistry.Call memory c = reg.last();
        assertEq(c.agentId, 8004);
        assertTrue(c.agentId != 9);
        assertEq(int256(c.value), 123e18);
        assertEq(c.valueDecimals, 18);
        assertEq(c.tag1, "tenure");
        assertEq(c.tag2, "promoted");
        assertEq(reg.count(), 1);

        sink.record(9, 8004, RepEvent.Frozen, -5e18);
        c = reg.last();
        assertEq(c.tag2, "frozen");
        assertEq(int256(c.value), -5e18);

        sink.record(9, 8004, RepEvent.Slashed, type(int256).max);
        c = reg.last();
        assertEq(c.tag2, "slashed");
        assertEq(c.value, type(int128).max);

        sink.record(9, 8004, RepEvent.Promoted, type(int256).min);
        c = reg.last();
        assertEq(c.value, type(int128).min);
        assertEq(reg.count(), 4);

        MockReputationRegistry cold = new MockReputationRegistry();
        ERC8004Sink coldSink = new ERC8004Sink(address(cold));
        uint256 before = gasleft();
        coldSink.record(1, 42, RepEvent.Promoted, 1);
        assertLt(before - gasleft(), 100_000);
    }
}
