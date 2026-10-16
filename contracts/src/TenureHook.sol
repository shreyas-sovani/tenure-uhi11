// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IUnlockCallback} from "@uniswap/v4-core/src/interfaces/callback/IUnlockCallback.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {ModifyLiquidityParams, SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {ITenureHook} from "./interfaces/ITenureHook.sol";
import {
    PoolConfig,
    Strategy,
    CreateParams,
    RegisterParams,
    Target,
    Observation,
    LadderProgress,
    LeagueView
} from "./interfaces/ITenureTypes.sol";

/// @title Tenure hook (A0.2 interface-freeze STUB: every entry point reverts `NotImplemented`).
contract TenureHook is ITenureHook, IHooks, IUnlockCallback {
    IPoolManager public immutable manager;

    constructor(IPoolManager pm) {
        manager = pm;
    }

    // ---- IHooks
    function beforeInitialize(address, PoolKey calldata, uint160) external pure returns (bytes4) {
        revert NotImplemented();
    }

    function afterInitialize(address, PoolKey calldata, uint160, int24) external pure returns (bytes4) {
        revert NotImplemented();
    }

    function beforeAddLiquidity(address, PoolKey calldata, ModifyLiquidityParams calldata, bytes calldata)
        external
        pure
        returns (bytes4)
    {
        revert NotImplemented();
    }

    function afterAddLiquidity(
        address,
        PoolKey calldata,
        ModifyLiquidityParams calldata,
        BalanceDelta,
        BalanceDelta,
        bytes calldata
    ) external pure returns (bytes4, BalanceDelta) {
        revert NotImplemented();
    }

    function beforeRemoveLiquidity(address, PoolKey calldata, ModifyLiquidityParams calldata, bytes calldata)
        external
        pure
        returns (bytes4)
    {
        revert NotImplemented();
    }

    function afterRemoveLiquidity(
        address,
        PoolKey calldata,
        ModifyLiquidityParams calldata,
        BalanceDelta,
        BalanceDelta,
        bytes calldata
    ) external pure returns (bytes4, BalanceDelta) {
        revert NotImplemented();
    }

    function beforeSwap(address, PoolKey calldata, SwapParams calldata, bytes calldata)
        external
        pure
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        revert NotImplemented();
    }

    function afterSwap(address, PoolKey calldata, SwapParams calldata, BalanceDelta, bytes calldata)
        external
        pure
        returns (bytes4, int128)
    {
        revert NotImplemented();
    }

    function beforeDonate(address, PoolKey calldata, uint256, uint256, bytes calldata) external pure returns (bytes4) {
        revert NotImplemented();
    }

    function afterDonate(address, PoolKey calldata, uint256, uint256, bytes calldata) external pure returns (bytes4) {
        revert NotImplemented();
    }

    function unlockCallback(bytes calldata) external pure returns (bytes memory) {
        revert NotImplemented();
    }

    // ---- ITenureHook
    function createPool(CreateParams calldata) external pure returns (bytes32) {
        revert NotImplemented();
    }

    function registerStrategy(RegisterParams calldata) external pure returns (uint256) {
        revert NotImplemented();
    }

    function topUpSensorReserve(bytes32, uint256, uint256) external pure {
        revert NotImplemented();
    }

    function submitTarget(uint256, Target calldata, uint64, uint64, bytes calldata) external pure {
        revert NotImplemented();
    }

    function poke(uint256) external pure {
        revert NotImplemented();
    }

    function settle(uint256) external pure {
        revert NotImplemented();
    }

    function roll(bytes32) external pure {
        revert NotImplemented();
    }

    function postBond(uint256, uint256, uint256) external pure returns (uint256) {
        revert NotImplemented();
    }

    function reapply(uint256) external pure {
        revert NotImplemented();
    }

    function unbond(uint256) external pure {
        revert NotImplemented();
    }

    function retire(uint256) external pure {
        revert NotImplemented();
    }

    function fastTrack(uint256) external pure {
        revert NotImplemented();
    }

    function deposit(uint256, uint256, uint256, uint256) external pure returns (uint256) {
        revert NotImplemented();
    }

    function withdraw(uint256, uint256, uint256, uint256) external pure returns (uint256, uint256) {
        revert NotImplemented();
    }

    function switchStrategy(uint256, uint256, uint256, uint256) external pure returns (uint256) {
        revert NotImplemented();
    }

    function depositLeague(bytes32, uint256, uint256, uint256) external pure returns (uint256) {
        revert NotImplemented();
    }

    function withdrawLeague(bytes32, uint256, uint256, uint256) external pure returns (uint256, uint256) {
        revert NotImplemented();
    }

    function rebalanceLeague(bytes32) external pure {
        revert NotImplemented();
    }

    function setOperator(uint256, address) external pure {
        revert NotImplemented();
    }

    function setFee(uint256, uint16) external pure {
        revert NotImplemented();
    }

    function setGate(uint256, address) external pure {
        revert NotImplemented();
    }

    function pauseDeposits(bytes32, bool) external pure {
        revert NotImplemented();
    }

    // ---- views
    function poolManager() external view returns (address) {
        return address(manager);
    }

    function nextStrategyId() external pure returns (uint256) {
        revert NotImplemented();
    }

    function getPoolIds() external pure returns (bytes32[] memory) {
        revert NotImplemented();
    }

    function getPoolStrategies(bytes32) external pure returns (uint256[] memory) {
        revert NotImplemented();
    }

    function getPool(bytes32) external pure returns (PoolConfig memory) {
        revert NotImplemented();
    }

    function getStrategy(uint256) external pure returns (Strategy memory) {
        revert NotImplemented();
    }

    function getStrategyNAV(uint256) external pure returns (uint256, uint256, uint256, uint256) {
        revert NotImplemented();
    }

    function getLadderProgress(uint256) external pure returns (LadderProgress memory) {
        revert NotImplemented();
    }

    function getLeague(bytes32) external pure returns (LeagueView memory) {
        revert NotImplemented();
    }

    function getHistory(uint256, uint256, uint256) external pure returns (Observation[] memory) {
        revert NotImplemented();
    }

    function historyLength(uint256) external pure returns (uint256) {
        revert NotImplemented();
    }

    function getValuation(bytes32) external pure returns (int24, uint160) {
        revert NotImplemented();
    }

    function getVolatility(bytes32) external pure returns (uint64) {
        revert NotImplemented();
    }

    function previewDeposit(uint256, uint256, uint256) external pure returns (uint256) {
        revert NotImplemented();
    }

    function previewWithdraw(uint256, uint256) external pure returns (uint256, uint256) {
        revert NotImplemented();
    }

    function previewSwitch(uint256, uint256, uint256) external pure returns (uint256) {
        revert NotImplemented();
    }

    function previewDepositLeague(bytes32, uint256, uint256) external pure returns (uint256) {
        revert NotImplemented();
    }

    function sharesOf(uint256, address) external pure returns (uint256) {
        revert NotImplemented();
    }

    function leagueSharesOf(bytes32, address) external pure returns (uint256) {
        revert NotImplemented();
    }

    function isFastTracked(uint256) external pure returns (bool) {
        revert NotImplemented();
    }

    function DOMAIN_SEPARATOR() external pure returns (bytes32) {
        revert NotImplemented();
    }

    function intentDigest(uint256, Target calldata, uint64, uint64) external pure returns (bytes32) {
        revert NotImplemented();
    }
}
