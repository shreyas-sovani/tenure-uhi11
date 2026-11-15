// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {StdInvariant} from "forge-std/StdInvariant.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {Stage, Strategy, RegisterParams, Target} from "../../src/interfaces/ITenureTypes.sol";

/// @notice I8 — manager-only and curator-only entry points, including `postBond`'s unlock path.
///         A caller who is not that role cannot move operator, fee, gate, pause, bonded shares,
///         stage, or the fast-track bit. The authorized caller still can.
contract PolicyInvariantTest is StdInvariant, TenureFixture {
    struct Watch {
        address operator;
        uint16 perf;
        uint16 pending;
        uint32 pendingEpoch;
        address gate;
        uint256 bonded;
        Stage stage;
        bool paused;
        bool fast;
    }

    uint256 internal shadowId;
    uint256 internal seededId;
    bool internal breached;

    function setUp() public override {
        super.setUp();
        createDefaultPool();
        shadowId = _register();
        seededId = _register();
        vm.prank(curator);
        h.fastTrack(seededId);
        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(manager1);
        h.postBond(seededId, a0, a1);
        assertEq(uint256(h.getStrategy(shadowId).stage), uint256(Stage.Shadow));
        assertGt(h.getStrategy(seededId).bondedShares, 0);

        bytes4[] memory selectors = new bytes4[](1);
        selectors[0] = this.handlerPolicy.selector;
        targetContract(address(this));
        targetSelector(FuzzSelector({addr: address(this), selectors: selectors}));
    }

    function handlerPolicy(uint256 callerSeed, uint8 which, uint256 idSeed, address newbie, uint16 bps) public {
        uint256 id = idSeed % 2 == 0 ? shadowId : seededId;
        address caller = _caller(callerSeed);
        Watch memory pre = _snap(id);
        which %= 8;
        bps = uint16(bound(bps, 0, 3000));
        if (newbie == pre.operator) newbie = address(uint160(uint160(pre.operator) + 1));
        if (newbie == pre.gate) newbie = address(uint160(uint160(pre.gate) + 1));
        if (bps == pre.perf && pre.pending == 0) bps = bps == 0 ? 100 : uint16(0);

        _call(which, caller, id, newbie, bps, !pre.paused);

        Watch memory post = _snap(id);
        bool allowed = which < 6 ? caller == h.getStrategy(id).manager : caller == h.getPool(pid).curator;
        if (!allowed && !_same(pre, post)) breached = true;
    }

    function invariant_PolicyEverywhere() public view {
        assertFalse(breached);
    }

    function _call(uint8 which, address caller, uint256 id, address newbie, uint16 bps, bool paused) internal {
        if (which == 0) {
            vm.prank(caller);
            try h.setOperator(id, newbie) {} catch {}
        } else if (which == 1) {
            vm.prank(caller);
            try h.setFee(id, bps) {} catch {}
        } else if (which == 2) {
            vm.prank(caller);
            try h.setGate(id, newbie) {} catch {}
        } else if (which == 3) {
            vm.prank(caller);
            try h.retire(id) {} catch {}
        } else if (which == 4) {
            (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
            vm.prank(caller);
            try h.postBond(id, a0, a1) {} catch {}
        } else if (which == 5) {
            vm.prank(caller);
            try h.unbond(id) {} catch {}
        } else if (which == 6) {
            vm.prank(caller);
            try h.pauseDeposits(pid, paused) {} catch {}
        } else {
            vm.prank(caller);
            try h.fastTrack(id) {} catch {}
        }
    }

    function _caller(uint256 seed) internal view returns (address) {
        uint256 k = seed % 7;
        if (k == 0) return manager1;
        if (k == 1) return curator;
        if (k == 2) return alice;
        if (k == 3) return bob;
        if (k == 4) return address(this);
        if (k == 5) return address(0);
        return address(uint160(bound(seed, 1, type(uint160).max)));
    }

    function _snap(uint256 id) internal view returns (Watch memory w) {
        Strategy memory s = h.getStrategy(id);
        w.operator = s.operator;
        w.perf = s.fee.perfFeeBps;
        w.pending = s.fee.pendingFeeBps;
        w.pendingEpoch = s.fee.pendingFeeEpoch;
        w.gate = s.gate;
        w.bonded = s.bondedShares;
        w.stage = s.stage;
        w.paused = h.getPool(s.pool).depositsPaused;
        w.fast = h.isFastTracked(id);
    }

    function _same(Watch memory a, Watch memory b) internal pure returns (bool) {
        return a.operator == b.operator && a.perf == b.perf && a.pending == b.pending
            && a.pendingEpoch == b.pendingEpoch && a.gate == b.gate && a.bonded == b.bonded && a.stage == b.stage
            && a.paused == b.paused && a.fast == b.fast;
    }

    function _register() internal returns (uint256 strategyId) {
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
                perfFeeBps: 100,
                gate: address(0),
                backtestHash: bytes32(0),
                claimedAlphaBps: 0,
                claimedDDBps: 0,
                agentId: 0
            })
        );
    }
}
