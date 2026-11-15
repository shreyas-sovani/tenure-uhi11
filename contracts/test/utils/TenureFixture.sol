// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {Deployers} from "@uniswap/v4-core/test/utils/Deployers.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolSwapTest} from "@uniswap/v4-core/src/test/PoolSwapTest.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";

import {TenureHook} from "../../src/TenureHook.sol";
import {ITenureHook} from "../../src/interfaces/ITenureHook.sol";
import {VolBandProgram} from "../../src/programs/VolBandProgram.sol";
import {EngineModule} from "../../src/modules/EngineModule.sol";
import {LedgerModule} from "../../src/modules/LedgerModule.sol";
import {StrategyModule} from "../../src/modules/StrategyModule.sol";
import {ViewModule} from "../../src/modules/ViewModule.sol";
import {LeagueModule} from "../../src/modules/LeagueModule.sol";
import {MockERC20} from "../../src/mocks/MockERC20.sol";
import {
    CreateParams,
    PoolConfig,
    Strategy,
    Ladder,
    Policy,
    BenchmarkType,
    Stage
} from "../../src/interfaces/ITenureTypes.sol";

/// @notice Shared fixture: PoolManager + routers, mock WETH(18) / USDC(6), the module stack and the hook deployed
///         at a flag-valid address. `createDefaultPool()` creates a quote=USDC pool at ~2000 USDC/WETH.
abstract contract TenureFixture is Test, Deployers {
    using PoolIdLibrary for PoolKey;

    uint160 internal constant FLAGS = uint160(
        Hooks.BEFORE_INITIALIZE_FLAG | Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG
    );

    TenureHook internal hook;
    ITenureHook internal h; // typed view of the hook
    VolBandProgram internal volBand;
    MockERC20 internal weth;
    MockERC20 internal usdc;
    MockERC20 internal token0;
    MockERC20 internal token1;
    bool internal quoteIs0;

    address internal curator = makeAddr("curator");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal manager1 = makeAddr("manager1");

    bytes32 internal pid;
    uint256 internal defaultId;
    PoolKey internal poolKey;

    uint256 internal constant USDC_UNIT = 1e6;
    uint256 internal constant WETH_UNIT = 1e18;

    function setUp() public virtual {
        deployFreshManagerAndRouters();
        volBand = new VolBandProgram();
        weth = new MockERC20("Mock WETH", "mWETH", 18);
        usdc = new MockERC20("Mock USDC", "mUSDC", 6);
        (token0, token1) = address(weth) < address(usdc) ? (weth, usdc) : (usdc, weth);
        quoteIs0 = token0 == usdc;

        address engine = address(new EngineModule(manager, address(volBand)));
        address ledger = address(new LedgerModule(manager, address(volBand), engine));
        address strategy = address(new StrategyModule(manager, address(volBand), engine));
        address views = address(new ViewModule(manager, address(volBand)));
        address league = address(new LeagueModule(manager, address(volBand), engine));
        _deployHook(ledger, strategy, league, views);

        h = ITenureHook(address(hook));
        _fundAndApprove(curator);
        _fundAndApprove(alice);
        _fundAndApprove(bob);
        _fundAndApprove(manager1);
        _fundAndApprove(address(this));
    }

    /// @dev Hook address with the required flag bits.
    function _deployHook(address ledger, address strategy, address league, address views) internal virtual {
        address hookAddr = address(uint160(FLAGS) | (uint160(0x4444) << 144));
        deployCodeTo(
            "TenureHook.sol:TenureHook",
            abi.encode(manager, address(volBand), ledger, strategy, league, views),
            hookAddr
        );
        hook = TenureHook(payable(hookAddr));
    }

    function _fundAndApprove(address who) internal {
        weth.mint(who, 1_000_000 * WETH_UNIT);
        usdc.mint(who, 1_000_000_000 * USDC_UNIT);
        vm.startPrank(who);
        weth.approve(address(hook), type(uint256).max);
        usdc.approve(address(hook), type(uint256).max);
        weth.approve(address(swapRouter), type(uint256).max);
        usdc.approve(address(swapRouter), type(uint256).max);
        vm.stopPrank();
    }

    // ------------------------------------------------------------------ params
    function defaultLadder() internal pure returns (Ladder memory l) {
        l = Ladder({
            n1: 24,
            n2: 12,
            t1: 2e18,
            t2: 1.5e18,
            d1: 300,
            d2: 400,
            c1: 5500,
            dKill: 600,
            wKill: 24,
            tKill: 0,
            dSlash: 1000,
            slashBps: 5000,
            mEarly: 12,
            bMin: 1000 * 1e6,
            bondReg: 25 * 1e6,
            maxShadows: 8,
            kDeflate: 5000,
            nMax: 96,
            bondCooldown: 3600
        });
    }

    function defaultPolicy() internal pure returns (Policy memory) {
        return Policy({minWidth: 20, maxWidth: 4000, maxOffset: 2000, minTargetInterval: 60});
    }

    /// @dev ETH ~ 2000 USDC. price = token1/token0 in raw units.
    function initTick() internal view returns (int24) {
        return quoteIs0 ? int24(200_280) : int24(-200_280);
    }

    function defaultParams() internal view returns (CreateParams memory c) {
        c = CreateParams({
            currency0: address(token0),
            currency1: address(token1),
            tickSpacing: 10,
            baseFee: 3000,
            sqrtPriceX96: TickMath.getSqrtPriceAtTick(initTick()),
            exclusive: true,
            quoteIsCurrency0: quoteIs0,
            epochLength: 600,
            kTwap: 16,
            benchmark: BenchmarkType.FullRange,
            bandWidth: 0,
            dirFeeMaxBps: 3000,
            maxFundedStrategies: 8,
            leagueCapBps: 4000,
            leagueTurnoverBps: 2500,
            perfFeeCapBps: 3000,
            curatorCutBps: 1000,
            shadowV0: 10_000 * 1e6,
            ladder: defaultLadder(),
            policy: defaultPolicy(),
            sensorReserve0: 0,
            sensorReserve1: 0,
            seed0: 0,
            seed1: 0
        });
        // sensor reserve: a handful of wei of each token is plenty for 1-wei sensors
        c.sensorReserve0 = 1e6;
        c.sensorReserve1 = 1e6;
    }

    function createDefaultPool() internal returns (bytes32) {
        return createPoolWith(defaultParams());
    }

    function createPoolWith(CreateParams memory c) internal returns (bytes32 id) {
        vm.prank(curator);
        id = h.createPool(c);
        pid = id;
        PoolConfig memory cfg = h.getPool(id);
        defaultId = cfg.defaultStrategyId;
        poolKey = cfg.key;
    }

    // ------------------------------------------------------------------ helpers
    function toQuote(uint256 a0, uint256 a1) internal view returns (uint256) {
        // helper for tests: value at the init price (approximate, price-independent of valuation ring)
        return quoteIs0 ? a0 : a1;
    }

    /// @dev Amounts of (token0, token1) worth `quoteUnits` of quote each side at the initial price (rough 50/50).
    function usdcWethAmounts(uint256 usdcAmt, uint256 wethAmt) internal view returns (uint256 a0, uint256 a1) {
        (a0, a1) = token0 == usdc ? (usdcAmt, wethAmt) : (wethAmt, usdcAmt);
    }

    function swapExactIn(bool zeroForOne, uint256 amountIn) internal {
        SwapParams memory sp = SwapParams({
            zeroForOne: zeroForOne,
            amountSpecified: -int256(amountIn),
            sqrtPriceLimitX96: zeroForOne ? TickMath.MIN_SQRT_PRICE + 1 : TickMath.MAX_SQRT_PRICE - 1
        });
        swapRouter.swap(poolKey, sp, PoolSwapTest.TestSettings({takeClaims: false, settleUsingBurn: false}), "");
    }

    function currentTick() internal view returns (int24 tick) {
        (, tick,,) = _slot0();
    }

    function _slot0() internal view returns (uint160 sqrtP, int24 tick, uint24 protocolFee, uint24 lpFee) {
        (sqrtP, tick, protocolFee, lpFee) = StateLibraryAccess.getSlot0(manager, PoolId.unwrap(poolKey.toId()));
    }
}

import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";

library StateLibraryAccess {
    function getSlot0(IPoolManager m, bytes32 id) internal view returns (uint160, int24, uint24, uint24) {
        return StateLibrary.getSlot0(m, PoolId.wrap(id));
    }
}
