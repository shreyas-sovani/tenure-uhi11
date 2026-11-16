// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookSalt} from "./HookSalt.sol";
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
import {ERC8004Sink} from "../src/sinks/ERC8004Sink.sol";
import {CreateParams, Ladder, Policy, BenchmarkType, RegisterParams, Target} from "../src/interfaces/ITenureTypes.sol";

/// @notice Base Sepolia stack for the ERC-8004 sink (A6.6). Does not touch the Ethereum Sepolia hook.
/// @dev `priv_key` is read from the environment and is never logged. The sender is an EIP-7702 account.
///      Base Sepolia rejects a gas limit near 20_000_000. Do not pass `--gas-estimate-multiplier 400`.
///      `run` deploys a new StrategyModule and hook. The earlier modules are already on chain.
///      Do not call `_deploy`: it would mint a second token pair.
contract BaseSepolia is Script {
    address internal constant POOL_MANAGER = 0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408;
    address internal constant REPUTATION = 0x8004B663056A597Dffe9eCcC1965A193B7388713;
    address internal constant CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;
    address internal constant WETH = 0x483F26FA0a2470B90f7cBe37D95Ae0223837D726;
    address internal constant USDC = 0x6719F298F544c688999819d13A34E871E723f4d9;
    address internal constant PROGRAM = 0x91C7d1f821B30B76e6E47fE51243B75fb2F5938e;
    address internal constant ENGINE = 0x144ABA252550ea7fbe7c487B8d153815097a1f15;
    address internal constant LEDGER = 0x7A1087753d33b928c2feA8efAFbC23BddCb4cc53;
    address internal constant VIEWS = 0x1D054cd08CD007748602B7C116042f4c0534E1dD;
    address internal constant LEAGUE = 0xD649E8AD90d12f91a55BEdc27405adBD7Bad4BE1;
    address internal constant SINK = 0x63634289880D5ab9D74f43FA7Dc196c1F0605989;
    /// @dev Registered with `register(string)` in tx 0xac0db2278315aec46aaac1fb22bfd902ab5c7e90d96461e2d448906afa54cc69.
    uint256 internal constant AGENT_ID = 10_730;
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
        address sink;
        bytes32 poolId;
        uint256 defaultId;
        uint256 agentId;
        uint256 feedbackId;
    }

    /// @dev Logs the CREATE2 salt for modules that are already on Base Sepolia.
    function mine() external view {
        address program = vm.envAddress("BASE_PROGRAM");
        address ledger = vm.envAddress("BASE_LEDGER");
        address strategy = vm.envAddress("BASE_STRATEGY");
        address league = vm.envAddress("BASE_LEAGUE");
        address views = vm.envAddress("BASE_VIEWS");
        bytes memory args = abi.encode(POOL_MANAGER, program, ledger, strategy, league, views);
        (address expected, bytes32 salt) =
            HookSalt.find(CREATE2_DEPLOYER, HOOK_FLAGS, type(TenureHook).creationCode, args);
        console2.log("hook", expected);
        console2.logBytes32(salt);
    }

    function run() external {
        uint256 pk = _pk();
        require(block.chainid == 84_532, "base sepolia only");
        address deployer = vm.addr(pk);

        vm.startBroadcast(pk);
        Out memory o = _finish(deployer);
        vm.stopBroadcast();

        _write(o);
        console2.log("TenureHook", o.hook);
        console2.log("strategy", o.strategy);
        console2.log("sink", o.sink);
        console2.log("pool", uint256(o.poolId));
        console2.log("feedback strategy", o.feedbackId);
    }

    /// @dev New StrategyModule and hook so `postBond` forwards 300_000 gas. Then one fast-tracked promotion.
    function _finish(address deployer) internal returns (Out memory o) {
        IPoolManager pm = IPoolManager(POOL_MANAGER);
        o.weth = WETH;
        o.usdc = USDC;
        o.program = PROGRAM;
        o.engine = ENGINE;
        o.ledger = LEDGER;
        o.views = VIEWS;
        o.league = LEAGUE;
        o.sink = SINK;
        o.agentId = AGENT_ID;

        o.strategy = address(new StrategyModule(pm, PROGRAM, ENGINE));
        bytes memory args = abi.encode(POOL_MANAGER, PROGRAM, LEDGER, o.strategy, LEAGUE, VIEWS);
        (address expected, bytes32 salt) =
            HookSalt.find(CREATE2_DEPLOYER, HOOK_FLAGS, type(TenureHook).creationCode, args);
        TenureHook hook = new TenureHook{salt: salt}(pm, PROGRAM, LEDGER, o.strategy, LEAGUE, VIEWS);
        require(address(hook) == expected, "hook address mismatch");
        o.hook = address(hook);

        MockERC20 weth = MockERC20(WETH);
        MockERC20 usdc = MockERC20(USDC);
        weth.mint(deployer, 1000 ether);
        usdc.mint(deployer, 2_000_000e6);
        weth.approve(o.hook, type(uint256).max);
        usdc.approve(o.hook, type(uint256).max);

        (address c0, address c1) = WETH < USDC ? (WETH, USDC) : (USDC, WETH);
        bool quoteIs0 = c0 == USDC;
        o.poolId = ITenureHook(o.hook).createPool(_params(c0, c1, quoteIs0));
        o.defaultId = ITenureHook(o.hook).getPool(o.poolId).defaultStrategyId;
        ITenureHook(o.hook).setReputationSink(SINK);

        (uint256 a0, uint256 a1) =
            c0 == USDC ? (uint256(10_000e6), uint256(5 ether)) : (uint256(5 ether), uint256(10_000e6));
        ITenureHook(o.hook).deposit(o.defaultId, a0, a1, 0);

        int24 mid = quoteIs0 ? int24(200_280) : int24(-200_280);
        o.feedbackId = ITenureHook(o.hook)
            .registerStrategy(
                RegisterParams({
                    pool: o.poolId,
                    manager: deployer,
                    operator: deployer,
                    program: address(0),
                    programParams: "",
                    initialTarget: Target({lower: mid - 600, upper: mid + 600, coreWeightBps: 10_000}),
                    perfFeeBps: 0,
                    gate: address(0),
                    backtestHash: bytes32(0),
                    claimedAlphaBps: 0,
                    claimedDDBps: 0,
                    agentId: AGENT_ID
                })
            );
        ITenureHook(o.hook).fastTrack(o.feedbackId);
        ITenureHook(o.hook).postBond(o.feedbackId, 2 ether, 5000e6);
    }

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
            HookSalt.find(CREATE2_DEPLOYER, HOOK_FLAGS, type(TenureHook).creationCode, args);
        TenureHook hook = new TenureHook{salt: salt}(pm, o.program, o.ledger, o.strategy, o.league, o.views);
        require(address(hook) == expected, "hook address mismatch");
        o.hook = address(hook);

        ERC8004Sink sink = new ERC8004Sink(REPUTATION);
        o.sink = address(sink);

        weth.mint(deployer, 1000 ether);
        usdc.mint(deployer, 2_000_000e6);
        weth.approve(o.hook, type(uint256).max);
        usdc.approve(o.hook, type(uint256).max);

        (address c0, address c1) = o.weth < o.usdc ? (o.weth, o.usdc) : (o.usdc, o.weth);
        bool quoteIs0 = c0 == o.usdc;
        o.poolId = ITenureHook(o.hook).createPool(_params(c0, c1, quoteIs0));
        o.defaultId = ITenureHook(o.hook).getPool(o.poolId).defaultStrategyId;
        ITenureHook(o.hook).setReputationSink(o.sink);

        (uint256 a0, uint256 a1) =
            c0 == o.usdc ? (uint256(10_000e6), uint256(5 ether)) : (uint256(5 ether), uint256(10_000e6));
        ITenureHook(o.hook).deposit(o.defaultId, a0, a1, 0);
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
            dirFeeMaxBps: 0,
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
        string memory k = "base";
        vm.serializeUint(k, "chainId", block.chainid);
        vm.serializeAddress(k, "poolManager", POOL_MANAGER);
        vm.serializeAddress(k, "reputationRegistry", REPUTATION);
        vm.serializeAddress(k, "deployer", vm.addr(_pk()));
        vm.serializeAddress(k, "program", o.program);
        vm.serializeAddress(k, "engine", o.engine);
        vm.serializeAddress(k, "ledger", o.ledger);
        vm.serializeAddress(k, "strategy", o.strategy);
        vm.serializeAddress(k, "views", o.views);
        vm.serializeAddress(k, "league", o.league);
        vm.serializeAddress(k, "hook", o.hook);
        vm.serializeAddress(k, "sink", o.sink);
        vm.serializeAddress(k, "weth", o.weth);
        vm.serializeAddress(k, "usdc", o.usdc);
        vm.serializeBytes32(k, "defaultPoolId", o.poolId);
        vm.serializeUint(k, "defaultStrategyId", o.defaultId);
        vm.serializeUint(k, "agentId", o.agentId);
        vm.serializeUint(k, "feedbackStrategyId", o.feedbackId);
        string memory json = vm.serializeUint(k, "blockDeployed", block.number);
        vm.writeJson(json, "../deployments/base-sepolia.json");
    }
}
