// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {StdInvariant} from "forge-std/StdInvariant.sol";
import {Vm} from "forge-std/Vm.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {Stage, CreateParams, RegisterParams, Target} from "../../src/interfaces/ITenureTypes.sol";

/// @notice I5 — cumulative `Slashed` burn stays within the bonded shares recorded after funding.
///         A run that never slashes holds because the burned total is zero.
contract SlashInvariantTest is StdInvariant, TenureFixture {
    bytes32 internal constant SLASHED_TOPIC = keccak256("Slashed(uint256,uint256)");

    uint256 internal id;
    mapping(uint256 => uint256) internal bonded0;
    mapping(uint256 => uint256) internal burned;

    function setUp() public override {
        super.setUp();
        id = _funded();
        uint256 n = h.nextStrategyId();
        for (uint256 i = 1; i < n; ++i) {
            bonded0[i] = h.getStrategy(i).bondedShares;
        }
        assertGt(bonded0[id], 0);

        bytes4[] memory selectors = new bytes4[](1);
        selectors[0] = this.handlerSettle.selector;
        targetContract(address(this));
        targetSelector(FuzzSelector({addr: address(this), selectors: selectors}));
    }

    function handlerSettle(uint256) public {
        vm.warp(block.timestamp + 600);
        try h.roll(pid) {} catch {}
        vm.recordLogs();
        try h.settle(id) {} catch {}
        _note();
    }

    function invariant_SlashBounded() public view {
        uint256 n = h.nextStrategyId();
        for (uint256 i = 1; i < n; ++i) {
            assertLe(burned[i], bonded0[i]);
        }
    }

    function _note() internal {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics.length < 2 || logs[i].topics[0] != SLASHED_TOPIC) continue;
            if (logs[i].data.length < 32) continue;
            burned[uint256(logs[i].topics[1])] += abi.decode(logs[i].data, (uint256));
        }
    }

    function _funded() internal returns (uint256 strategyId) {
        createPoolWith(_params());
        int24 mid = initTick();
        vm.prank(manager1);
        strategyId = h.registerStrategy(
            RegisterParams({
                pool: pid,
                manager: manager1,
                operator: bob,
                program: address(0),
                programParams: "",
                initialTarget: Target({lower: mid - 200, upper: mid + 200, coreWeightBps: 10_000}),
                perfFeeBps: 0,
                gate: address(0),
                backtestHash: bytes32(0),
                claimedAlphaBps: 0,
                claimedDDBps: 0,
                agentId: 0
            })
        );
        _step(strategyId);
        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(manager1);
        h.postBond(strategyId, a0, a1);
        _step(strategyId);
        assertEq(uint256(h.getStrategy(strategyId).stage), uint256(Stage.Funded));
    }

    /// @dev Same ladder as the slash unit test: the next Funded settle freezes inside `mEarly` and slashes once.
    function _params() internal view returns (CreateParams memory c) {
        c = defaultParams();
        c.ladder.n1 = 1;
        c.ladder.n2 = 1;
        c.ladder.nMax = 10;
        c.ladder.t1 = 0;
        c.ladder.t2 = 0;
        c.ladder.c1 = 0;
        c.ladder.d1 = 10_000;
        c.ladder.d2 = 10_000;
        c.ladder.dKill = 10_000;
        c.ladder.dSlash = 10_000;
        c.ladder.wKill = 1;
        c.ladder.tKill = 1;
        c.ladder.mEarly = 12;
        c.ladder.slashBps = 5000;
        c.ladder.bondCooldown = 3600;
        c.ladder.bMin = 1000 * USDC_UNIT;
    }

    function _step(uint256 strategyId) internal {
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(strategyId);
    }
}
