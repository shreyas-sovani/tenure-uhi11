// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolManager} from "@uniswap/v4-core/src/PoolManager.sol";
import {PoolSwapTest} from "@uniswap/v4-core/src/test/PoolSwapTest.sol";
import {PoolModifyLiquidityTest} from "@uniswap/v4-core/src/test/PoolModifyLiquidityTest.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookMiner} from "v4-periphery/test/shared/HookMiner.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {MockERC20} from "../src/mocks/MockERC20.sol";
import {TenureHook} from "../src/TenureHook.sol";
import {ITenureHook} from "../src/interfaces/ITenureHook.sol";
import {VolBandProgram} from "../src/programs/VolBandProgram.sol";
import {EngineModule} from "../src/modules/EngineModule.sol";
import {LedgerModule} from "../src/modules/LedgerModule.sol";
import {StrategyModule} from "../src/modules/StrategyModule.sol";
import {ViewModule} from "../src/modules/ViewModule.sol";
import {LeagueModule} from "../src/modules/LeagueModule.sol";
import {CreateParams, Ladder, Policy, BenchmarkType} from "../src/interfaces/ITenureTypes.sol";

/// @notice Local pipeline: `anvil & make local`. Deploys mocks, a fresh PoolManager, the v4 test routers and the
///         Tenure hook, creates the WETH/USDC demo pool and deposits from anvil accounts 0–4.
/// @dev Anvil's default private keys are public test keys. They are never used outside chain id 31337.
contract LocalDemo is Script {
    address internal constant CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;
    uint160 internal constant HOOK_FLAGS = uint160(
        Hooks.BEFORE_INITIALIZE_FLAG | Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG
    );

    struct Out {
        address poolManager;
        address poolSwapTest;
        address poolModifyLiquidityTest;
        address hook;
        address weth;
        address usdc;
        bytes32 defaultPoolId;
        uint256 defaultStrategyId;
    }

    /// @dev Public anvil accounts 0–4 (the same keys `anvil` prints on startup).
    function _keys() internal pure returns (uint256[5] memory keys) {
        keys[0] = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;
        keys[1] = 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d;
        keys[2] = 0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a;
        keys[3] = 0x7c852118294e51e653712a81e05800f419141751be58f605c371e15141b007a6;
        keys[4] = 0x47e179ec197488593b187f80a00eb0da91f1b9d0b13f8733639f19c30a34926a;
    }

    function run() external {
        uint256[5] memory keys = _keys();
        address[5] memory who;
        for (uint256 i; i < 5; ++i) {
            who[i] = vm.addr(keys[i]);
        }

        vm.startBroadcast(keys[0]);
        Out memory o;

        MockERC20 weth = new MockERC20("Mock WETH", "mWETH", 18);
        MockERC20 usdc = new MockERC20("Mock USDC", "mUSDC", 6);
        o.weth = address(weth);
        o.usdc = address(usdc);

        PoolManager pm = new PoolManager(who[0]);
        o.poolManager = address(pm);
        o.poolSwapTest = address(new PoolSwapTest(IPoolManager(address(pm))));
        o.poolModifyLiquidityTest = address(new PoolModifyLiquidityTest(IPoolManager(address(pm))));

        VolBandProgram volBand = new VolBandProgram();
        address engine = address(new EngineModule(IPoolManager(address(pm)), address(volBand)));
        address ledger = address(new LedgerModule(IPoolManager(address(pm)), address(volBand), engine));
        address strategy = address(new StrategyModule(IPoolManager(address(pm)), address(volBand), engine));
        address views = address(new ViewModule(IPoolManager(address(pm)), address(volBand)));
        address league = address(new LeagueModule(IPoolManager(address(pm)), address(volBand), engine));
        bytes memory args = abi.encode(address(pm), address(volBand), ledger, strategy, league, views);
        // Forge routes `new {salt}` through the canonical CREATE2 deployer.
        (address expected, bytes32 salt) =
            HookMiner.find(CREATE2_DEPLOYER, HOOK_FLAGS, type(TenureHook).creationCode, args);
        TenureHook hook =
            new TenureHook{salt: salt}(IPoolManager(address(pm)), address(volBand), ledger, strategy, league, views);
        require(address(hook) == expected, "hook address mismatch");
        o.hook = address(hook);

        for (uint256 i; i < 5; ++i) {
            weth.mint(who[i], 1000 ether);
            usdc.mint(who[i], 2_000_000e6);
        }
        vm.stopBroadcast();

        for (uint256 i; i < 5; ++i) {
            vm.startBroadcast(keys[i]);
            weth.approve(o.hook, type(uint256).max);
            usdc.approve(o.hook, type(uint256).max);
            vm.stopBroadcast();
        }

        (address c0, address c1) = o.weth < o.usdc ? (o.weth, o.usdc) : (o.usdc, o.weth);
        bool quoteIs0 = c0 == o.usdc;
        vm.startBroadcast(keys[0]);
        o.defaultPoolId = ITenureHook(o.hook).createPool(_params(c0, c1, quoteIs0));
        vm.stopBroadcast();
        o.defaultStrategyId = ITenureHook(o.hook).getPool(o.defaultPoolId).defaultStrategyId;

        (uint256 a0, uint256 a1) =
            c0 == o.usdc ? (uint256(10_000e6), uint256(5 ether)) : (uint256(5 ether), uint256(10_000e6));
        for (uint256 i; i < 5; ++i) {
            vm.startBroadcast(keys[i]);
            ITenureHook(o.hook).deposit(o.defaultStrategyId, a0, a1, 0);
            vm.stopBroadcast();
        }

        _write(o);
        console2.log("TenureHook", o.hook);
        console2.log("defaultStrategyId", o.defaultStrategyId);
    }

    function _params(address c0, address c1, bool quoteIs0) internal pure returns (CreateParams memory c) {
        int24 tick = quoteIs0 ? int24(200_280) : int24(-200_280);
        c = CreateParams({
            currency0: c0,
            currency1: c1,
            tickSpacing: 10,
            baseFee: 3000,
            sqrtPriceX96: TickMath.getSqrtPriceAtTick(tick),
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
            shadowV0: 10_000e6,
            ladder: Ladder({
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
                bMin: 1000e6,
                bondReg: 25e6,
                maxShadows: 8,
                kDeflate: 5000,
                nMax: 96,
                bondCooldown: 3600
            }),
            policy: Policy({minWidth: 20, maxWidth: 4000, maxOffset: 2000, minTargetInterval: 60}),
            sensorReserve0: 1e6,
            sensorReserve1: 1e6,
            seed0: 0,
            seed1: 0
        });
    }

    function _write(Out memory o) internal {
        string memory k = "local";
        vm.serializeUint(k, "chainId", block.chainid);
        vm.serializeAddress(k, "poolManager", o.poolManager);
        vm.serializeAddress(k, "poolSwapTest", o.poolSwapTest);
        vm.serializeAddress(k, "poolModifyLiquidityTest", o.poolModifyLiquidityTest);
        vm.serializeAddress(k, "hook", o.hook);
        vm.serializeAddress(k, "weth", o.weth);
        vm.serializeAddress(k, "usdc", o.usdc);
        vm.serializeBytes32(k, "defaultPoolId", o.defaultPoolId);
        vm.serializeUint(k, "defaultStrategyId", o.defaultStrategyId);
        string memory json = vm.serializeUint(k, "blockDeployed", block.number);
        vm.writeJson(json, "../deployments/local.json");
    }
}
