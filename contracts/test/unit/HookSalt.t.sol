// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookSalt} from "../../script/HookSalt.sol";
import {TenureHook} from "../../src/TenureHook.sol";

contract HookSaltTest is Test {
    uint160 internal constant FLAGS = uint160(
        Hooks.BEFORE_INITIALIZE_FLAG | Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG
    );

    function test_HookSalt_MatchesFlags() public view {
        bytes memory args = abi.encode(address(1), address(2), address(3), address(4), address(5), address(6));
        (address mined, bytes32 salt) = HookSalt.find(address(this), FLAGS, type(TenureHook).creationCode, args);
        assertEq(uint160(mined) & Hooks.ALL_HOOK_MASK, FLAGS);
        assertEq(mined.code.length, 0);

        bytes32 initHash = keccak256(abi.encodePacked(type(TenureHook).creationCode, args));
        address again =
            address(uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), address(this), salt, initHash)))));
        assertEq(again, mined);
    }
}
