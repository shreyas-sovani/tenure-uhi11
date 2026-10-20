// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {IStrategyProgram} from "../../src/interfaces/IStrategyProgram.sol";
import {ProgramCtx, Target, Strategy, RegisterParams} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A3.3 — VolBand recenters on the valuation tick once spot leaves the tau band. `poke` swallows a bad program.
contract ProgramTest is TenureFixture {
    function setUp() public override {
        super.setUp();
        createDefaultPool();
    }

    function test_VolBand_RecentersWhenOutsideTauBand() public view {
        bytes memory params = volBand.encodeParams(3e18, 3600, 0.5e18, 600, 6000, 10_000);
        ProgramCtx memory inside = _ctx(100, 0, -600, 600);
        (, bool stay) = volBand.computeTarget(PoolId.wrap(0), inside, params);
        assertFalse(stay);

        ProgramCtx memory outside = _ctx(1000, 1000, -600, 600);
        (Target memory t, bool move) = volBand.computeTarget(PoolId.wrap(0), outside, params);
        assertTrue(move);
        int256 mid = (int256(t.lower) + int256(t.upper)) / 2;
        int256 gap = mid - 1000;
        if (gap < 0) gap = -gap;
        assertLe(gap, 10);
        assertGe(int256(t.upper) - int256(t.lower), 1200);
        assertEq(t.coreWeightBps, 10_000);
    }

    function test_Poke_RecentersDefaultWhenOutsideTauBand() public {
        (uint256 a0, uint256 a1) = usdcWethAmounts(500_000 * USDC_UNIT, 250 ether);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);

        Strategy memory before = h.getStrategy(defaultId);
        int24 center = int24((int256(before.target.lower) + int256(before.target.upper)) / 2);
        int256 half = (int256(before.target.upper) - int256(before.target.lower)) / 2;
        assertTrue(half > 0, "default has no band");

        bool left;
        for (uint256 i; i < 40; ++i) {
            vm.roll(block.number + 1);
            try this.doSwap(true, token0 == weth ? 15 ether : 30_000 * USDC_UNIT) {} catch {}
            int256 dev = int256(currentTick()) - int256(center);
            if (dev < 0) dev = -dev;
            if (dev * 1e18 > int256(0.5e18) * half) {
                left = true;
                break;
            }
        }
        assertTrue(left, "price did not leave the tau band");

        h.poke(defaultId);
        Strategy memory afterS = h.getStrategy(defaultId);
        (int24 valTick,) = h.getValuation(pid);
        int256 newMid = (int256(afterS.target.lower) + int256(afterS.target.upper)) / 2;
        int256 gap = newMid - int256(valTick);
        if (gap < 0) gap = -gap;
        assertLe(gap, 10);
        assertTrue(afterS.lastTargetAt == block.timestamp);
    }

    function test_Poke_MaliciousProgramIsNoOp() public {
        RevertingProgram bad = new RevertingProgram();
        GasBomb bomb = new GasBomb();
        NarrowProgram narrow = new NarrowProgram();

        uint256 revertingId = _withProgram(address(bad));
        uint256 bombId = _withProgram(address(bomb));
        uint256 narrowId = _withProgram(address(narrow));

        int24 revertingLower = h.getStrategy(revertingId).target.lower;
        int24 bombLower = h.getStrategy(bombId).target.lower;
        int24 narrowLower = h.getStrategy(narrowId).target.lower;

        h.poke(revertingId);
        h.poke(bombId);
        h.poke(narrowId);

        assertEq(h.getStrategy(revertingId).target.lower, revertingLower);
        assertEq(h.getStrategy(bombId).target.lower, bombLower);
        assertEq(h.getStrategy(narrowId).target.lower, narrowLower);
        assertEq(h.getStrategy(revertingId).lastTargetAt, 0);
    }

    function test_Default_PokeSurvivesRandomSwaps() public {
        (uint256 a0, uint256 a1) = usdcWethAmounts(200_000 * USDC_UNIT, 100 ether);
        vm.prank(alice);
        h.deposit(defaultId, a0, a1, 0);
        for (uint256 i; i < 1000; ++i) {
            uint256 salt = uint256(keccak256(abi.encode(i)));
            bool zeroForOne = salt % 2 == 0;
            uint256 amt = _swapSize(zeroForOne, salt);
            vm.roll(block.number + 1);
            try this.doSwap(zeroForOne, amt) {} catch {}
            if (i % 25 == 0) h.poke(defaultId);
        }
        h.poke(defaultId);
    }

    function doSwap(bool zeroForOne, uint256 amountIn) external {
        swapExactIn(zeroForOne, amountIn);
    }

    function _ctx(int24 tick, int24 valTick, int24 lo, int24 hi) internal pure returns (ProgramCtx memory) {
        return ProgramCtx({
            tick: tick,
            valTick: valTick,
            sigmaTicksWad: 0,
            curLower: lo,
            curUpper: hi,
            lastTargetAt: 1,
            epochLength: 600,
            tickSpacing: 10
        });
    }

    function _withProgram(address program) internal returns (uint256 id) {
        int24 mid = initTick();
        RegisterParams memory p = RegisterParams({
            pool: pid,
            manager: manager1,
            operator: bob,
            program: program,
            programParams: "",
            initialTarget: Target({lower: mid - 100, upper: mid + 100, coreWeightBps: 10_000}),
            perfFeeBps: 100,
            gate: address(0),
            backtestHash: bytes32(0),
            claimedAlphaBps: 0,
            claimedDDBps: 0,
            agentId: 0
        });
        vm.prank(manager1);
        id = h.registerStrategy(p);
    }

    function _swapSize(bool zeroForOne, uint256 salt) internal view returns (uint256) {
        uint256 unit = zeroForOne
            ? (token0 == weth ? 0.01 ether : 20 * USDC_UNIT)
            : (token1 == weth ? 0.01 ether : 20 * USDC_UNIT);
        return unit * (1 + (salt % 4));
    }
}

contract RevertingProgram is IStrategyProgram {
    function computeTarget(PoolId, ProgramCtx calldata, bytes calldata) external pure returns (Target memory, bool) {
        revert("no");
    }
}

contract GasBomb is IStrategyProgram {
    function computeTarget(PoolId, ProgramCtx calldata, bytes calldata) external view returns (Target memory, bool) {
        while (gasleft() > 0) {}
        revert("gas");
    }
}

/// @dev Width 10 is aligned but under the pool `minWidth` of 20, so `poke` must ignore it.
contract NarrowProgram is IStrategyProgram {
    function computeTarget(PoolId, ProgramCtx calldata, bytes calldata)
        external
        pure
        returns (Target memory t, bool shouldUpdate)
    {
        t = Target({lower: -10, upper: 0, coreWeightBps: 10_000});
        shouldUpdate = true;
    }
}
