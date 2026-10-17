// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Vm} from "forge-std/Vm.sol";

/// @notice JSON fixture helpers. B's fixtures encode every number (amounts, ticks, bps, counts) as decimal strings.
library Fx {
    Vm internal constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    function load(string memory file) internal view returns (string memory) {
        string memory path = string.concat(vm.projectRoot(), "/../fixtures/", file);
        return vm.readFile(path);
    }

    function exists(string memory file) internal view returns (bool) {
        return vm.exists(string.concat(vm.projectRoot(), "/../fixtures/", file));
    }

    function count(string memory json) internal pure returns (uint256) {
        return abi.decode(vm.parseJson(json, ".cases[*].name"), (string[])).length;
    }

    function u(string memory json, string memory path) internal pure returns (uint256) {
        return vm.parseUint(vm.parseJsonString(json, path));
    }

    function i(string memory json, string memory path) internal pure returns (int256) {
        return vm.parseInt(vm.parseJsonString(json, path));
    }

    function s(string memory json, string memory path) internal pure returns (string memory) {
        return vm.parseJsonString(json, path);
    }

    function b(string memory json, string memory path) internal pure returns (bool) {
        return vm.parseJsonBool(json, path);
    }

    function has(string memory json, string memory path) internal view returns (bool) {
        return vm.keyExistsJson(json, path);
    }

    function p(uint256 idx, string memory tail) internal pure returns (string memory) {
        return string.concat(".cases[", vm.toString(idx), "]", tail);
    }

    function p2(uint256 idx, string memory mid, uint256 j, string memory tail) internal pure returns (string memory) {
        return string.concat(".cases[", vm.toString(idx), "]", mid, "[", vm.toString(j), "]", tail);
    }
}
