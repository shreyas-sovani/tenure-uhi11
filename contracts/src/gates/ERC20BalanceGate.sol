// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IGate} from "../interfaces/IGate.sol";

/// @dev Balance read only. Any token with this signature qualifies, including `MockERC20`.
interface IBalanceOf {
    function balanceOf(address account) external view returns (uint256);
}

/// @title Minimum ERC-20 balance gate. `strategyId` is ignored, so one gate can be shared.
contract ERC20BalanceGate is IGate {
    address public immutable token;
    uint256 public immutable minimum;

    constructor(address token_, uint256 minimum_) {
        token = token_;
        minimum = minimum_;
    }

    /// @dev `strategyId` is unused. A reverting `balanceOf` denies, because the hook treats a failed staticcall as deny.
    function canDeposit(address who, uint256) external view returns (bool) {
        return IBalanceOf(token).balanceOf(who) >= minimum;
    }
}
