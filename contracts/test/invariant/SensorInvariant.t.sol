// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {StdInvariant} from "forge-std/StdInvariant.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Stage, Strategy, RegisterParams, Target} from "../../src/interfaces/ITenureTypes.sol";

/// @notice I7 — every live Shadow leg has one 1-wei sensor, and a retired strategy has none.
contract SensorInvariantTest is StdInvariant, TenureFixture {
    function setUp() public override {
        super.setUp();
        createDefaultPool();
        vm.prank(manager1);
        h.registerStrategy(_reg());
        bytes4[] memory selectors = new bytes4[](1);
        selectors[0] = this.handlerRetireOrRegister.selector;
        targetContract(address(this));
        targetSelector(FuzzSelector({addr: address(this), selectors: selectors}));
    }

    function handlerRetireOrRegister(uint256 seed) public {
        uint256 n = h.nextStrategyId();
        if (seed % 2 == 0) {
            for (uint256 id = 1; id < n; ++id) {
                if (h.getStrategy(id).stage == Stage.Shadow && h.getStrategy(id).manager == manager1) {
                    vm.prank(manager1);
                    try h.retire(id) {} catch {}
                    return;
                }
            }
        }
        vm.prank(manager1);
        try h.registerStrategy(_reg()) {} catch {}
    }

    function invariant_Sensors() public view {
        uint256 n = h.nextStrategyId();
        for (uint256 id = 1; id < n; ++id) {
            Strategy memory s = h.getStrategy(id);
            for (uint8 i; i < s.legCount; ++i) {
                if (s.legs[i].liquidity == 0) continue;
                (uint128 liq,,) = StateLibrary.getPositionInfo(
                    manager,
                    PoolId.wrap(s.pool),
                    address(hook),
                    s.legs[i].lower,
                    s.legs[i].upper,
                    bytes32((id << 8) | uint256(i))
                );
                if (s.stage == Stage.Shadow) assertEq(liq, 1);
                if (s.stage == Stage.Retired) assertEq(liq, 0);
            }
        }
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
}
