// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Ownable} from "solady/auth/Ownable.sol";
import {IGate} from "../interfaces/IGate.sol";

/// @title Allowlist deposit gate. `strategyId` is ignored, so one gate can be shared.
contract AllowlistGate is IGate, Ownable {
    mapping(address => bool) public allowed;

    constructor() {
        _initializeOwner(msg.sender);
    }

    function allow(address who, bool ok) external onlyOwner {
        allowed[who] = ok;
    }

    /// @dev `strategyId` is unused. The hook still passes it.
    function canDeposit(address who, uint256) external view returns (bool) {
        return allowed[who];
    }
}
