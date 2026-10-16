// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolManager} from "@uniswap/v4-core/src/PoolManager.sol";
import {PoolSwapTest} from "@uniswap/v4-core/src/test/PoolSwapTest.sol";
import {PoolModifyLiquidityTest} from "@uniswap/v4-core/src/test/PoolModifyLiquidityTest.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookMiner} from "v4-periphery/test/shared/HookMiner.sol";
import {MockERC20} from "../src/mocks/MockERC20.sol";
import {TenureHook} from "../src/TenureHook.sol";

/// @notice Local pipeline: `anvil & make local`. Deploys mocks, a fresh PoolManager, the v4 test routers and the
///         Tenure hook, then writes ../deployments/local.json.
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

    function run() external {
        vm.startBroadcast();
        Out memory o;

        MockERC20 weth = new MockERC20("Mock WETH", "mWETH", 18);
        MockERC20 usdc = new MockERC20("Mock USDC", "mUSDC", 6);
        o.weth = address(weth);
        o.usdc = address(usdc);

        PoolManager pm = new PoolManager(msg.sender);
        o.poolManager = address(pm);
        o.poolSwapTest = address(new PoolSwapTest(IPoolManager(address(pm))));
        o.poolModifyLiquidityTest = address(new PoolModifyLiquidityTest(IPoolManager(address(pm))));

        bytes memory args = abi.encode(address(pm));
        (address expected, bytes32 salt) =
            HookMiner.find(CREATE2_DEPLOYER, HOOK_FLAGS, type(TenureHook).creationCode, args);
        TenureHook hook = new TenureHook{salt: salt}(IPoolManager(address(pm)));
        require(address(hook) == expected, "hook address mismatch");
        o.hook = address(hook);
        vm.stopBroadcast();

        _write(o);
        console2.log("TenureHook", o.hook);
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
