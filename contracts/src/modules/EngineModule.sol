// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {TenureModule} from "./TenureModule.sol";
import {Stage, Strategy, PoolConfig} from "../interfaces/ITenureTypes.sol";
import {ValueLib} from "../libraries/ValueLib.sol";

/// @title Engine module: the heavy shared ledger operations, compiled once
/// @dev Other modules call these through `EngineClient` (delegatecall), so reshape / accrue / deposit / withdraw code
///      is not duplicated in every module. All functions run inside an open PoolManager unlock.
contract EngineModule is TenureModule {
    constructor(IPoolManager pm, address program) TenureModule(pm, program) {}

    function _execute(Action, address, bytes calldata) internal pure override returns (bytes memory) {
        revert UnknownAction();
    }

    /// @dev Mints shares for tokens already credited to the hook, adds them to idle and reshapes.
    ///      Accrue / reshape / checkpoint are separate delegatecalls so via-IR does not inline them into one frame.
    function depositCore(uint256 id, address to, uint256 a0, uint256 a1) external onlyDelegated returns (uint256 sh) {
        _reenter(abi.encodeCall(this.accrue, (id)));
        Strategy storage s = strategies[id];
        bool boot = s.totalShares == 0 && s.manager == address(0);
        sh = _depositCore(id, s, pools[s.pool], s.pool, to, a0, a1);
        _reenter(abi.encodeCall(this.reshape, (id)));
        if (boot) _reenter(abi.encodeCall(this.initCheckpoint, (id)));
    }

    function _reenter(bytes memory data) private {
        (bool ok, bytes memory ret) = SELF.delegatecall(data);
        if (!ok) {
            assembly ("memory-safe") {
                revert(add(ret, 0x20), mload(ret))
            }
        }
    }

    /// @dev Pro-rata exit; tokens remain as transient credit for the caller to take or redeploy.
    ///      Withdraw does not reshape, so the directional skew is refreshed here.
    function withdrawCore(uint256 id, address holder, uint256 sh) external onlyDelegated returns (uint256, uint256) {
        Strategy storage s = strategies[id];
        (uint256 o0, uint256 o1) = _withdrawCore(id, s, pools[s.pool], holder, sh);
        _cacheSkew(s.pool);
        return (o0, o1);
    }

    /// @dev Re-applies the stored target (burn legs, recompute, mint). Real legs or Shadow virtual legs + sensors.
    function reshape(uint256 id) external onlyDelegated {
        Strategy storage s = strategies[id];
        PoolConfig storage p = pools[s.pool];
        (uint160 sqrtP, int24 tick) = _spot(s.pool);
        if (s.stage == Stage.Shadow) _reshapeShadow(id, s, p, sqrtP, tick);
        else _reshapeReal(id, s, p, sqrtP, tick);
        _cacheSkew(s.pool);
    }

    /// @dev Pool-level skew scan. `applyLadder` delegatecalls this so the loop is not compiled into the hook.
    function cacheSkew(bytes32 pid) external onlyDelegated {
        _cacheSkew(pid);
    }

    function accrue(uint256 id) external onlyDelegated {
        Strategy storage s = strategies[id];
        _accrue(id, s, pools[s.pool]);
    }

    /// @dev Burns Shadow sensors + virtual legs (virtual amounts returned to idle).
    function sensorBurn(uint256 id) external onlyDelegated {
        Strategy storage s = strategies[id];
        (uint160 sqrtP,) = _spot(s.pool);
        _sensorBurn(id, s, pools[s.pool], sqrtP);
    }

    /// @dev Shadow registration: virtual inventory is `shadowV0` split 50/50 at the valuation price, then reshape
    ///      (virtual legs + 1-wei sensors) and open the checkpoint. One virtual share stands for the whole NAV.
    function seedShadow(uint256 id) external onlyDelegated {
        _seedIdle(id);
        _reenter(abi.encodeCall(this.reshape, (id)));
        _reenter(abi.encodeCall(this.initCheckpoint, (id)));
    }

    function _seedIdle(uint256 id) internal {
        Strategy storage s = strategies[id];
        PoolConfig storage p = pools[s.pool];
        _observe(s.pool);
        (, uint160 sqrtVal) = _val(s.pool);
        uint256 half = p.shadowV0 / 2;
        if (p.quoteIsCurrency0) {
            s.idle0 = half;
            s.idle1 = ValueLib.token0ToToken1(half, sqrtVal);
        } else {
            s.idle1 = half;
            s.idle0 = ValueLib.token1ToToken0(half, sqrtVal);
        }
        s.totalShares = 1;
    }

    /// @dev Starts / restarts the evaluation window (S, benchmark, stats) at the current valuation price.
    function initCheckpoint(uint256 id) external onlyDelegated {
        Strategy storage s = strategies[id];
        _observe(s.pool);
        (int24 valTick, uint160 sqrtVal) = _val(s.pool);
        _initCheckpoint(id, s, pools[s.pool], valTick, sqrtVal);
    }
}
