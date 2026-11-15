// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {TenureModule} from "./TenureModule.sol";
import {EngineModule} from "./EngineModule.sol";

/// @title Client of the shared engine: forwards heavy ledger operations to `ENGINE` via delegatecall
abstract contract EngineClient is TenureModule {
    address internal immutable ENGINE;

    constructor(IPoolManager pm, address program, address engine) TenureModule(pm, program) {
        ENGINE = engine;
    }

    function _eng(bytes memory data) private returns (bytes memory) {
        (bool ok, bytes memory ret) = ENGINE.delegatecall(data);
        if (!ok) {
            assembly ("memory-safe") {
                revert(add(ret, 0x20), mload(ret))
            }
        }
        return ret;
    }

    function _engDeposit(uint256 id, address to, uint256 a0, uint256 a1) internal returns (uint256) {
        return abi.decode(_eng(abi.encodeCall(EngineModule.depositCore, (id, to, a0, a1))), (uint256));
    }

    function _engWithdraw(uint256 id, address holder, uint256 sh) internal returns (uint256 o0, uint256 o1) {
        return abi.decode(_eng(abi.encodeCall(EngineModule.withdrawCore, (id, holder, sh))), (uint256, uint256));
    }

    function _engReshape(uint256 id) internal {
        _eng(abi.encodeCall(EngineModule.reshape, (id)));
    }

    function _engAccrue(uint256 id) internal {
        _eng(abi.encodeCall(EngineModule.accrue, (id)));
    }

    function _engSensorBurn(uint256 id) internal {
        _eng(abi.encodeCall(EngineModule.sensorBurn, (id)));
    }

    function _engInitCheckpoint(uint256 id) internal {
        _eng(abi.encodeCall(EngineModule.initCheckpoint, (id)));
    }

    function _engSeedShadow(uint256 id) internal {
        _eng(abi.encodeCall(EngineModule.seedShadow, (id)));
    }

    function _engCacheSkew(bytes32 pid) internal {
        _eng(abi.encodeCall(EngineModule.cacheSkew, (pid)));
    }
}
