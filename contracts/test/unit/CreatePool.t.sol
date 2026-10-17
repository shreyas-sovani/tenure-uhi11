// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TenureFixture} from "../utils/TenureFixture.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {CustomRevert} from "@uniswap/v4-core/src/libraries/CustomRevert.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {ITenureEvents} from "../../src/interfaces/ITenureEvents.sol";
import {CreateParams, PoolConfig, Strategy, Stage, BenchmarkType} from "../../src/interfaces/ITenureTypes.sol";

contract CreatePoolTest is TenureFixture, ITenureEvents {
    using PoolIdLibrary for PoolKey;
    using StateLibrary for *;

    function test_CreatePool_HappyPath() public {
        CreateParams memory c = defaultParams();
        vm.expectEmit(false, true, false, false, address(hook));
        emit PoolCreated(bytes32(0), curator, c.currency0, c.currency1, c.tickSpacing, c.baseFee, true, 1);
        bytes32 id = createPoolWith(c);

        PoolConfig memory cfg = h.getPool(id);
        assertEq(cfg.curator, curator);
        assertTrue(cfg.exclusive);
        assertEq(cfg.quoteIsCurrency0, quoteIs0);
        assertEq(cfg.key.tickSpacing, 10);
        assertEq(cfg.key.fee, LPFeeLibrary.DYNAMIC_FEE_FLAG);
        assertEq(address(cfg.key.hooks), address(hook));
        assertEq(cfg.baseFee, 3000);
        assertEq(cfg.kTwap, 16);
        assertEq(cfg.epochLength, 600);
        assertEq(cfg.epoch, 0);
        assertEq(cfg.sensorReserve0, c.sensorReserve0);
        assertEq(cfg.sensorReserve1, c.sensorReserve1);
        assertEq(cfg.ladder.n1, 24);
        assertEq(cfg.policy.maxWidth, 4000);
        assertEq(cfg.defaultStrategyId, 1);

        Strategy memory d = h.getStrategy(cfg.defaultStrategyId);
        assertEq(uint8(d.stage), uint8(Stage.Funded));
        assertEq(d.program, address(volBand));
        assertEq(d.manager, address(0));
        assertTrue(d.target.lower < d.target.upper);
        assertEq(h.getPoolStrategies(id).length, 1);
        assertEq(h.getPoolIds().length, 1);
        assertEq(h.nextStrategyId(), 2);

        // pool is initialized in the PoolManager at the requested price with the base LP fee
        (uint160 sqrtP, int24 tick,, uint24 lpFee) = StateLibrary.getSlot0(manager, PoolId.wrap(id));
        assertEq(sqrtP, c.sqrtPriceX96);
        assertEq(tick, initTick());
        assertEq(lpFee, 3000);
    }

    function test_CreatePool_HookFlagsAsserted() public view {
        assertEq(uint160(address(hook)) & Hooks.ALL_HOOK_MASK, FLAGS);
        assertTrue(Hooks.hasPermission(IHooks(address(hook)), Hooks.BEFORE_INITIALIZE_FLAG));
        assertTrue(Hooks.hasPermission(IHooks(address(hook)), Hooks.BEFORE_ADD_LIQUIDITY_FLAG));
        assertTrue(Hooks.hasPermission(IHooks(address(hook)), Hooks.BEFORE_SWAP_FLAG));
        assertTrue(Hooks.hasPermission(IHooks(address(hook)), Hooks.AFTER_SWAP_FLAG));
        assertFalse(Hooks.hasPermission(IHooks(address(hook)), Hooks.AFTER_INITIALIZE_FLAG));
        assertFalse(Hooks.hasPermission(IHooks(address(hook)), Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG));
        assertFalse(Hooks.hasPermission(IHooks(address(hook)), Hooks.BEFORE_SWAP_RETURNS_DELTA_FLAG));
    }

    function test_CreatePool_ConstructorRejectsWrongAddress() public {
        // deploying at an address without the flag bits must revert in the constructor
        address engine = address(0);
        vm.expectRevert();
        new TenureHook(manager, address(volBand), engine, address(0), address(0), address(0));
    }

    function test_CreatePool_DirectInitializeReverts() public {
        createDefaultPool();
        // a second pool key with the same hook, initialized directly on the PoolManager
        PoolKey memory k = PoolKey({
            currency0: Currency.wrap(address(token0)),
            currency1: Currency.wrap(address(token1)),
            fee: LPFeeLibrary.DYNAMIC_FEE_FLAG,
            tickSpacing: 60,
            hooks: IHooks(address(hook))
        });
        vm.expectRevert(
            abi.encodeWithSelector(
                CustomRevert.WrappedError.selector,
                address(hook),
                IHooks.beforeInitialize.selector,
                abi.encodeWithSelector(ITenureErrors.NotCreatedViaHook.selector),
                abi.encodeWithSelector(Hooks.HookCallFailed.selector)
            )
        );
        manager.initialize(k, defaultParams().sqrtPriceX96);
    }

    function test_CreatePool_DoubleCreateReverts() public {
        createDefaultPool();
        vm.prank(curator);
        vm.expectRevert(ITenureErrors.PoolExists.selector);
        h.createPool(defaultParams());
    }

    function test_CreatePool_TwoPoolsDifferentSpacing() public {
        createDefaultPool();
        CreateParams memory c = defaultParams();
        c.tickSpacing = 60;
        c.policy.minWidth = 60;
        c.policy.maxWidth = 3960;
        bytes32 id2 = createPoolWith(c);
        assertTrue(id2 != bytes32(0));
        assertEq(h.getPoolIds().length, 2);
        assertEq(h.getPool(id2).defaultStrategyId, 2);
    }

    function test_CreatePool_Bounds() public {
        CreateParams memory c;

        c = defaultParams();
        c.currency0 = address(token1);
        c.currency1 = address(token0);
        _expectBounds(c, "currencyOrder");

        c = defaultParams();
        c.tickSpacing = 5;
        _expectBounds(c, "tickSpacing");

        c = defaultParams();
        c.baseFee = 1_000_001;
        _expectBounds(c, "baseFee");

        c = defaultParams();
        c.epochLength = 59;
        _expectBounds(c, "epochLength");
        c.epochLength = 7 days + 1;
        _expectBounds(c, "epochLength");

        c = defaultParams();
        c.kTwap = 3;
        _expectBounds(c, "kTwap");
        c.kTwap = 65;
        _expectBounds(c, "kTwap");

        c = defaultParams();
        c.benchmark = BenchmarkType.Band;
        _expectBounds(c, "benchmark");

        c = defaultParams();
        c.dirFeeMaxBps = 5001;
        _expectBounds(c, "dirFeeMaxBps");

        c = defaultParams();
        c.maxFundedStrategies = 17;
        _expectBounds(c, "maxFunded");
        c.maxFundedStrategies = 0;
        _expectBounds(c, "maxFunded");

        c = defaultParams();
        c.curatorCutBps = 2001;
        _expectBounds(c, "curatorCut");

        c = defaultParams();
        c.perfFeeCapBps = 5001;
        _expectBounds(c, "perfFeeCap");

        c = defaultParams();
        c.ladder.wKill = 0;
        _expectBounds(c, "wKill");

        c = defaultParams();
        c.policy.minWidth = 25; // not aligned to spacing 10
        _expectBounds(c, "policyWidth");

        c = defaultParams();
        c.shadowV0 = 0;
        _expectBounds(c, "shadowV0");
    }

    function _expectBounds(CreateParams memory c, bytes32 what) internal {
        vm.prank(curator);
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.ParamOutOfBounds.selector, what));
        h.createPool(c);
    }

    function test_CreatePool_SeedBootstrapsDefaultStrategy() public {
        CreateParams memory c = defaultParams();
        (c.seed0, c.seed1) = usdcWethAmounts(10_000 * USDC_UNIT, 5 * WETH_UNIT);
        vm.prank(curator);
        bytes32 id = h.createPool(c);
        uint256 dId = h.getPool(id).defaultStrategyId;
        Strategy memory d = h.getStrategy(dId);
        assertGt(d.totalShares, 0);
        assertGt(d.legCount, 0);
        assertEq(h.sharesOf(dId, curator) + 1000, d.totalShares); // + dead shares
        assertEq(h.sharesOf(dId, address(0)), 1000);
    }

    function test_Modules_CannotBeCalledDirectly() public {
        LedgerModule m = LedgerModule(h.poolManager() == address(0) ? address(0) : address(0));
        m; // silence
        EngineModule e = new EngineModule(manager, address(volBand));
        vm.expectRevert(ITenureErrors.NotDelegated.selector);
        e.accrue(1);
    }
}

import {TenureHook} from "../../src/TenureHook.sol";
import {EngineModule} from "../../src/modules/EngineModule.sol";
import {LedgerModule} from "../../src/modules/LedgerModule.sol";
