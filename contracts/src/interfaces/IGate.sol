// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

/// @title Deposit gate (P1). Checked in deposit / switch destination only; withdrawals are never gated.
interface IGate {
    function canDeposit(address who, uint256 strategyId) external view returns (bool);
}
