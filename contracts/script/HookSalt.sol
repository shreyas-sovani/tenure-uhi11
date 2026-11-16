// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";

/// @notice CREATE2 salt search for the Tenure hook.
/// @dev `HookMiner.find` hashes the full creation code on every iteration. That copy grows until the script
///      reverts `MemoryOOG` once the hook bytecode is large. This search hashes the init code once.
library HookSalt {
    uint256 internal constant MAX_LOOP = 160_444;

    function find(address deployer, uint160 flags, bytes memory creationCode, bytes memory constructorArgs)
        internal
        view
        returns (address, bytes32)
    {
        flags = flags & Hooks.ALL_HOOK_MASK;
        bytes32 initHash = keccak256(abi.encodePacked(creationCode, constructorArgs));
        for (uint256 salt; salt < MAX_LOOP; ++salt) {
            address hookAddress =
                address(uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), deployer, bytes32(salt), initHash)))));
            if (uint160(hookAddress) & Hooks.ALL_HOOK_MASK == flags && hookAddress.code.length == 0) {
                return (hookAddress, bytes32(salt));
            }
        }
        revert("HookSalt: could not find salt");
    }
}
