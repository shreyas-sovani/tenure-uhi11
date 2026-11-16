// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {
    Stage,
    Strategy,
    PoolConfig,
    CreateParams,
    RegisterParams,
    Target,
    Observation,
    LadderProgress,
    LeagueView
} from "./ITenureTypes.sol";
import {ITenureEvents} from "./ITenureEvents.sol";
import {ITenureErrors} from "./ITenureErrors.sol";

/// @title Tenure hook external interface (v1, frozen at S0)
/// @dev Pool ids are `bytes32` (PoolId). Strategy ids are global `uint256` counters starting at 1.
interface ITenureHook is ITenureEvents, ITenureErrors {
    // ---------------------------------------------------------------- pool & registry
    function createPool(CreateParams calldata p) external returns (bytes32 poolId);
    function registerStrategy(RegisterParams calldata p) external returns (uint256 id);
    function topUpSensorReserve(bytes32 poolId, uint256 a0, uint256 a1) external;

    // ---------------------------------------------------------------- targets
    function submitTarget(uint256 id, Target calldata t, uint64 nonce, uint64 deadline, bytes calldata sig) external;
    function queueTarget(uint256 id, Target calldata t, uint64 nonce, uint64 deadline, bytes calldata sig) external;
    function poke(uint256 id) external;

    // ---------------------------------------------------------------- measurement & ladder
    function settle(uint256 id) external;
    function roll(bytes32 poolId) external;
    function postBond(uint256 id, uint256 amt0, uint256 amt1) external returns (uint256 bondShares);
    function reapply(uint256 id) external;
    function unbond(uint256 id) external;
    function retire(uint256 id) external;
    function fastTrack(uint256 id) external;

    // ---------------------------------------------------------------- depositors
    function deposit(uint256 id, uint256 amt0, uint256 amt1, uint256 minShares) external returns (uint256 shares);
    function withdraw(uint256 id, uint256 shares, uint256 min0, uint256 min1) external returns (uint256 a0, uint256 a1);
    function switchStrategy(uint256 fromId, uint256 toId, uint256 shares, uint256 minSharesOut)
        external
        returns (uint256 sharesOut);

    // ---------------------------------------------------------------- league
    function depositLeague(bytes32 poolId, uint256 amt0, uint256 amt1, uint256 minShares)
        external
        returns (uint256 shares);
    function withdrawLeague(bytes32 poolId, uint256 shares, uint256 min0, uint256 min1)
        external
        returns (uint256 a0, uint256 a1);
    function rebalanceLeague(bytes32 poolId) external;

    // ---------------------------------------------------------------- manager / curator config
    function setOperator(uint256 id, address operator) external;
    function setFee(uint256 id, uint16 bps) external;
    function setGate(uint256 id, address gate) external;
    function setReputationSink(address sink) external;
    function pauseDeposits(bytes32 poolId, bool paused) external;
    /// @notice That pool's curator. `cap` is quote-token units paid at most once per direct `settle` or `roll`.
    function setBountyCap(bytes32 poolId, uint256 cap) external;
    /// @notice Anyone. Pulls `amount` of the quote token into `bountyReserve`. Zero reverts `ZeroAmount`.
    function fundBounty(bytes32 poolId, uint256 amount) external;

    // ---------------------------------------------------------------- views
    function poolManager() external view returns (address);
    function nextStrategyId() external view returns (uint256);
    function getPoolIds() external view returns (bytes32[] memory);
    function getPoolStrategies(bytes32 poolId) external view returns (uint256[] memory);
    function getPool(bytes32 poolId) external view returns (PoolConfig memory);
    /// @return reserve quote-token units still available to pay keepers
    /// @return cap maximum quote-token units of one direct `settle` or `roll`
    function getBounty(bytes32 poolId) external view returns (uint256 reserve, uint256 cap);
    function getStrategy(uint256 id) external view returns (Strategy memory);
    /// @return nav strategy NAV (quote units, incl. unaccrued fees) at the valuation price
    /// @return navPerShare per-share NAV (WAD)
    /// @return benchNav benchmark NAV (quote units) at the valuation price
    /// @return hodlNav HODL NAV of the benchmark's starting inventory
    function getStrategyNAV(uint256 id)
        external
        view
        returns (uint256 nav, uint256 navPerShare, uint256 benchNav, uint256 hodlNav);
    /// @return raw0 cumulative raw token0 fees measured at shadow accrue
    /// @return raw1 cumulative raw token1 fees measured at shadow accrue
    /// @return adj0 cumulative capacity-adjusted token0 fees credited to idle
    /// @return adj1 cumulative capacity-adjusted token1 fees credited to idle
    function getShadowFees(uint256 id) external view returns (uint256 raw0, uint256 raw1, uint256 adj0, uint256 adj1);
    function getLadderProgress(uint256 id) external view returns (LadderProgress memory);
    function getLeague(bytes32 poolId) external view returns (LeagueView memory);
    function getHistory(uint256 id, uint256 from, uint256 n) external view returns (Observation[] memory);
    function historyLength(uint256 id) external view returns (uint256);
    function getValuation(bytes32 poolId) external view returns (int24 valTick, uint160 sqrtPriceVal);
    function getVolatility(bytes32 poolId) external view returns (uint128 sigmaTicksWad);
    function previewDeposit(uint256 id, uint256 amt0, uint256 amt1) external view returns (uint256 shares);
    function previewWithdraw(uint256 id, uint256 shares) external view returns (uint256 a0, uint256 a1);
    function previewSwitch(uint256 fromId, uint256 toId, uint256 shares) external view returns (uint256 sharesOut);
    function previewDepositLeague(bytes32 poolId, uint256 amt0, uint256 amt1) external view returns (uint256 shares);
    function sharesOf(uint256 id, address holder) external view returns (uint256);
    function leagueSharesOf(bytes32 poolId, address holder) external view returns (uint256);
    function isFastTracked(uint256 id) external view returns (bool);

    // ---------------------------------------------------------------- EIP-712
    function DOMAIN_SEPARATOR() external view returns (bytes32);
    function intentDigest(uint256 id, Target calldata t, uint64 nonce, uint64 deadline) external view returns (bytes32);
}
