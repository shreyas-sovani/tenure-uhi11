// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Stage, FreezeReason} from "./ITenureTypes.sol";

/// @title Tenure events (interface v1, PRD §7.17)
interface ITenureEvents {
    event PoolCreated(
        bytes32 indexed poolId,
        address indexed curator,
        address currency0,
        address currency1,
        int24 tickSpacing,
        uint24 baseFee,
        bool exclusive,
        uint256 defaultStrategyId
    );
    event StrategyRegistered(
        uint256 indexed id, bytes32 indexed poolId, address indexed manager, address program, uint16 perfFeeBps
    );
    event TargetApplied(uint256 indexed id, int24 lower, int24 upper, uint16 coreWeightBps, uint8 legs);
    event Settled(
        uint256 indexed id,
        uint32 epoch,
        uint256 S,
        uint256 B,
        int256 alpha,
        int256 t,
        uint32 ddBps,
        uint256 navS,
        uint256 navB
    );
    event Promoted(uint256 indexed id, Stage from, Stage to);
    event Frozen(uint256 indexed id, FreezeReason reason);
    event Slashed(uint256 indexed id, uint256 burned);
    event Retired(uint256 indexed id);
    event BondPosted(uint256 indexed id, address indexed manager, uint256 bondShares, uint256 valueQuote);
    event Unbonded(uint256 indexed id, address indexed manager, uint256 shares);
    event FeeCrystallized(uint256 indexed id, uint256 R, uint256 hwm, uint256 feeShares);
    event Deposit(uint256 indexed id, address indexed who, uint256 a0, uint256 a1, uint256 shares);
    event Withdraw(uint256 indexed id, address indexed who, uint256 shares, uint256 a0, uint256 a1);
    event Switched(uint256 indexed from, uint256 indexed to, address indexed who, uint256 shares, uint256 sharesOut);
    event LeagueDeposit(bytes32 indexed poolId, address indexed who, uint256 a0, uint256 a1, uint256 shares);
    event LeagueWithdraw(bytes32 indexed poolId, address indexed who, uint256 shares, uint256 a0, uint256 a1);
    event LeagueRebalanced(bytes32 indexed poolId, uint256[] ids, uint256[] weightsBps);
    event EpochRolled(bytes32 indexed poolId, uint32 epoch, int24 valTick);
    event SensorMoved(uint256 indexed id, uint8 leg, int24 lower, int24 upper);
    event OperatorSet(uint256 indexed id, address operator);
    event FeeSet(uint256 indexed id, uint16 feeBps, uint32 effectiveEpoch);
    event GateSet(uint256 indexed id, address gate);
    event DepositsPaused(bytes32 indexed poolId, bool paused);
    event SensorReserveToppedUp(bytes32 indexed poolId, address indexed from, uint256 a0, uint256 a1);
    event FastTracked(uint256 indexed id, address indexed curator);
    event BountyPaid(bytes32 indexed poolId, address indexed keeper, uint256 amount);
    event BountyFunded(bytes32 indexed poolId, address indexed from, uint256 amount);
}
