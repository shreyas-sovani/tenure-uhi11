// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {Deployers} from "@uniswap/v4-core/test/utils/Deployers.sol";
import {PROJECT_NAME} from "../src/Constants.sol";

/// @title Toolchain smoke test: PoolManager + routers deploy, project constant is wired.
contract SampleTest is Test, Deployers {
    function setUp() public {
        deployFreshManagerAndRouters();
    }

    function test_Toolchain_ManagerDeployed() public view {
        assertGt(address(manager).code.length, 0);
        assertEq(keccak256(bytes(PROJECT_NAME)), keccak256("Tenure"));
    }
}
