// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {TenureBase} from "../TenureBase.sol";

/// @title Base of every Tenure module
/// @dev Modules share `TenureBase`'s storage layout and are executed through `delegatecall` from the hook, which
///      keeps the hook below the 24 KB limit while exposing one address and one ABI. Calling a module directly
///      reverts `NotDelegated`.
abstract contract TenureModule is TenureBase {
    address internal immutable SELF = address(this);

    constructor(IPoolManager pm, address program) TenureBase(pm, program) {}

    modifier onlyDelegated() {
        if (address(this) == SELF) revert NotDelegated();
        _;
    }

    /// @dev Unlock-callback entry (`Action` as uint8). Called by the hook's `unlockCallback` via delegatecall.
    function executeAction(uint8 a, address who, bytes calldata args) external onlyDelegated returns (bytes memory) {
        return _execute(Action(a), who, args);
    }

    function _execute(Action a, address who, bytes calldata args) internal virtual returns (bytes memory);
}
