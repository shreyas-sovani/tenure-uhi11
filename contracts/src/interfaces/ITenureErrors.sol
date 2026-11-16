// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Stage} from "./ITenureTypes.sol";

/// @title Tenure typed errors (interface v1)
interface ITenureErrors {
    error NotImplemented();
    error NotDelegated(); // module called directly instead of through the hook
    error NotPoolManager();
    error NotCreatedViaHook(); // direct PoolManager.initialize with this hook
    error ExclusivePool(); // third-party addLiquidity on an exclusive pool
    error Reentrancy();
    error UnknownAction();
    error UnknownPool();
    error UnknownStrategy();
    error PoolExists();
    error ParamOutOfBounds(bytes32 param);
    error MisalignedTicks();
    error InvalidTarget();
    error NotManager();
    error NotOperatorOrManager();
    error NotCurator();
    error WrongStage(Stage actual);
    error DepositsPausedError();
    error GateDenied();
    error ZeroAmount();
    error ZeroShares();
    error SlippageShares(uint256 got, uint256 min);
    error SlippageOut(uint256 got, uint256 min);
    // intents
    error InvalidSignature();
    error BadNonce(uint64 expected, uint64 got);
    error Expired(uint64 deadline);
    error PolicyWidth(int24 width);
    error PolicyOffset(int24 offset);
    error PolicyCooldown(uint64 readyAt);
    error NothingQueued();
    // registry / ladder
    error TooManyShadows();
    error TooManyFunded();
    error FeeAboveCap(uint16 bps);
    error NotEligible();
    error BondLocked();
    error BelowMinBond(uint256 value, uint256 min);
    error NotFrozen();
    error CooldownActive(uint64 unbondAt);
    error AlreadyObserved(); // settle() twice in one epoch
    error EpochNotDue();
    error InsufficientSensorReserve();
    // league
    error LeagueNotReady();
    error LeagueAlreadyRebalanced();
    error InsufficientShares();
    error PriceDeviation(int24 tick, int24 valTick);
    error TokenNotSupported();
}
