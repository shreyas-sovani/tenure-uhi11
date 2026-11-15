// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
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
import {CreateParams, RegisterParams, Target, Ladder, Policy, BenchmarkType} from "../src/interfaces/ITenureTypes.sol";

/// @notice Ethereum Sepolia deploy (A5.1). One broadcast sequence so the hook salt sees the module addresses.
/// @dev Steps, in order: tokens and modules, CREATE2 hook, pool, DEFAULT seed, six strategies.
///      Uses the canonical PoolManager. Does not deploy a new one. `priv_key` is read from the environment
///      and is never logged.
contract SepoliaDemo is Script {
    address internal constant POOL_MANAGER = 0xE03A1074c86CFeDd5C142C4F04F1a1536e203543;
    address internal constant CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;
    uint160 internal constant HOOK_FLAGS = uint160(
        Hooks.BEFORE_INITIALIZE_FLAG | Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG
    );

    struct Out {
        address weth;
        address usdc;
        address program;
        address engine;
        address ledger;
        address strategy;
        address views;
        address league;
        address hook;
        bytes32 poolId;
        uint256 defaultId;
        uint256[6] strategies;
    }

    function run() external {
        uint256 pk = _pk();
        require(block.chainid == 11_155_111, "sepolia only");
        address deployer = vm.addr(pk);

        vm.startBroadcast(pk);
        Out memory o = _deploy(deployer);
        vm.stopBroadcast();

        _write(o);
        console2.log("TenureHook", o.hook);
        console2.log("pool", uint256(o.poolId));
        console2.log("defaultStrategy", o.defaultId);
    }

    /// @dev Resume after the mock tokens and VolBandProgram are already on Sepolia.
    ///      Module constructors need more than 15M gas, so the sender must use a higher limit.
    function runContinue() external {
        uint256 pk = _pk();
        require(block.chainid == 11_155_111, "sepolia only");
        address deployer = vm.addr(pk);
        vm.startBroadcast(pk);
        Out memory o = _continue(deployer);
        vm.stopBroadcast();
        _write(o);
        console2.log("TenureHook", o.hook);
        console2.log("pool", uint256(o.poolId));
        console2.log("defaultStrategy", o.defaultId);
    }

    /// @dev Accepts a 32-byte hex key with or without a 0x prefix. The value is never logged.
    function _pk() internal view returns (uint256) {
        string memory raw = vm.envString("priv_key");
        bytes memory b = bytes(raw);
        if (b.length >= 2 && b[0] == "0" && (b[1] == "x" || b[1] == "X")) return vm.parseUint(raw);
        return vm.parseUint(string.concat("0x", raw));
    }

    function _deploy(address deployer) internal returns (Out memory o) {
        MockERC20 weth = new MockERC20("Mock WETH", "mWETH", 18);
        MockERC20 usdc = new MockERC20("Mock USDC", "mUSDC", 6);
        o.weth = address(weth);
        o.usdc = address(usdc);

        IPoolManager pm = IPoolManager(POOL_MANAGER);
        VolBandProgram volBand = new VolBandProgram();
        o.program = address(volBand);
        o.engine = address(new EngineModule(pm, o.program));
        o.ledger = address(new LedgerModule(pm, o.program, o.engine));
        o.strategy = address(new StrategyModule(pm, o.program, o.engine));
        o.views = address(new ViewModule(pm, o.program));
        o.league = address(new LeagueModule(pm, o.program, o.engine));

        bytes memory args = abi.encode(POOL_MANAGER, o.program, o.ledger, o.strategy, o.league, o.views);
        (address expected, bytes32 salt) =
            HookMiner.find(CREATE2_DEPLOYER, HOOK_FLAGS, type(TenureHook).creationCode, args);
        TenureHook hook = new TenureHook{salt: salt}(pm, o.program, o.ledger, o.strategy, o.league, o.views);
        require(address(hook) == expected, "hook address mismatch");
        o.hook = address(hook);

        weth.mint(deployer, 1000 ether);
        usdc.mint(deployer, 2_000_000e6);
        weth.approve(o.hook, type(uint256).max);
        usdc.approve(o.hook, type(uint256).max);

        (address c0, address c1) = o.weth < o.usdc ? (o.weth, o.usdc) : (o.usdc, o.weth);
        bool quoteIs0 = c0 == o.usdc;
        o.poolId = ITenureHook(o.hook).createPool(_params(c0, c1, quoteIs0));
        o.defaultId = ITenureHook(o.hook).getPool(o.poolId).defaultStrategyId;

        (uint256 a0, uint256 a1) =
            c0 == o.usdc ? (uint256(10_000e6), uint256(5 ether)) : (uint256(5 ether), uint256(10_000e6));
        ITenureHook(o.hook).deposit(o.defaultId, a0, a1, 0);

        int24 tick = quoteIs0 ? int24(200_280) : int24(-200_280);
        o.strategies = _register(o, deployer, tick);
    }

    function _continue(address deployer) internal returns (Out memory o) {
        o.weth = vm.envAddress("SEPOLIA_WETH");
        o.usdc = vm.envAddress("SEPOLIA_USDC");
        o.program = vm.envAddress("SEPOLIA_PROGRAM");
        IPoolManager pm = IPoolManager(POOL_MANAGER);
        o.engine = address(new EngineModule(pm, o.program));
        o.ledger = address(new LedgerModule(pm, o.program, o.engine));
        o.strategy = address(new StrategyModule(pm, o.program, o.engine));
        o.views = address(new ViewModule(pm, o.program));
        o.league = address(new LeagueModule(pm, o.program, o.engine));

        bytes memory args = abi.encode(POOL_MANAGER, o.program, o.ledger, o.strategy, o.league, o.views);
        (address expected, bytes32 salt) =
            HookMiner.find(CREATE2_DEPLOYER, HOOK_FLAGS, type(TenureHook).creationCode, args);
        TenureHook hook = new TenureHook{salt: salt}(pm, o.program, o.ledger, o.strategy, o.league, o.views);
        require(address(hook) == expected, "hook address mismatch");
        o.hook = address(hook);

        MockERC20(o.weth).mint(deployer, 1000 ether);
        MockERC20(o.usdc).mint(deployer, 2_000_000e6);
        MockERC20(o.weth).approve(o.hook, type(uint256).max);
        MockERC20(o.usdc).approve(o.hook, type(uint256).max);

        (address c0, address c1) = o.weth < o.usdc ? (o.weth, o.usdc) : (o.usdc, o.weth);
        bool quoteIs0 = c0 == o.usdc;
        o.poolId = ITenureHook(o.hook).createPool(_params(c0, c1, quoteIs0));
        o.defaultId = ITenureHook(o.hook).getPool(o.poolId).defaultStrategyId;
        (uint256 a0, uint256 a1) =
            c0 == o.usdc ? (uint256(10_000e6), uint256(5 ether)) : (uint256(5 ether), uint256(10_000e6));
        ITenureHook(o.hook).deposit(o.defaultId, a0, a1, 0);
        int24 tick = quoteIs0 ? int24(200_280) : int24(-200_280);
        o.strategies = _register(o, deployer, tick);
    }

    function _register(Out memory o, address deployer, int24 tick) internal returns (uint256[6] memory ids) {
        ITenureHook hook = ITenureHook(o.hook);
        ids[0] = hook.registerStrategy(
            _reg(o, deployer, o.program, _band(2e18, 3600, 0.3e18, 200, 2000, 10_000), _around(tick, 0, 600), 1500)
        );
        ids[1] = hook.registerStrategy(
            _reg(o, deployer, o.program, _band(3e18, 3600, 0.5e18, 600, 6000, 10_000), _around(tick, 0, 1200), 2000)
        );
        ids[2] = hook.registerStrategy(
            _reg(o, deployer, o.program, _band(5e18, 7200, 0.8e18, 1000, 8000, 8000), _around(tick, 0, 2000), 1000)
        );
        ids[3] = hook.registerStrategy(_reg(o, deployer, address(0), "", _around(tick, 0, 400), 2000));
        ids[4] = hook.registerStrategy(_reg(o, deployer, address(0), "", _around(tick, 200, 800), 0));
        ids[5] = hook.registerStrategy(_reg(o, deployer, address(0), "", _around(tick, 2000, 400), 2500));
    }

    function _reg(Out memory o, address manager, address program, bytes memory params, Target memory target, uint16 fee)
        internal
        pure
        returns (RegisterParams memory)
    {
        return RegisterParams({
            pool: o.poolId,
            manager: manager,
            operator: manager,
            program: program,
            programParams: params,
            initialTarget: target,
            perfFeeBps: fee,
            gate: address(0),
            backtestHash: bytes32(0),
            claimedAlphaBps: 0,
            claimedDDBps: 0,
            agentId: 0
        });
    }

    function _band(uint256 k, uint256 horizon, uint256 tau, int24 minHalf, int24 maxHalf, uint16 core)
        internal
        pure
        returns (bytes memory)
    {
        return abi.encode(k, horizon, tau, minHalf, maxHalf, core);
    }

    /// @dev Width `width` centered `offset` ticks above the start price. Both edges stay on the spacing grid.
    function _around(int24 tick, int24 offset, int24 width) internal pure returns (Target memory) {
        int24 mid = tick + offset;
        int24 lower = mid - width / 2;
        return Target({lower: lower, upper: lower + width, coreWeightBps: 10_000});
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
        string memory k = "sepolia";
        vm.serializeUint(k, "chainId", block.chainid);
        vm.serializeAddress(k, "poolManager", POOL_MANAGER);
        vm.serializeAddress(k, "deployer", vm.addr(_pk()));
        vm.serializeAddress(k, "program", o.program);
        vm.serializeAddress(k, "engine", o.engine);
        vm.serializeAddress(k, "ledger", o.ledger);
        vm.serializeAddress(k, "strategy", o.strategy);
        vm.serializeAddress(k, "views", o.views);
        vm.serializeAddress(k, "league", o.league);
        vm.serializeAddress(k, "hook", o.hook);
        vm.serializeAddress(k, "weth", o.weth);
        vm.serializeAddress(k, "usdc", o.usdc);
        vm.serializeBytes32(k, "defaultPoolId", o.poolId);
        vm.serializeUint(k, "defaultStrategyId", o.defaultId);
        uint256[] memory ids = new uint256[](6);
        for (uint256 i; i < 6; ++i) {
            ids[i] = o.strategies[i];
        }
        vm.serializeUint(k, "strategies", ids);
        string memory json = vm.serializeUint(k, "blockDeployed", block.number);
        vm.writeJson(json, "../deployments/ethereum-sepolia.json");
    }
}
