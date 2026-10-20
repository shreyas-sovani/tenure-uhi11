// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {ECDSA} from "solady/utils/ECDSA.sol";
import {SignatureCheckerLib} from "solady/utils/SignatureCheckerLib.sol";

import {EngineClient} from "./EngineClient.sol";
import {Stage, Strategy, PoolConfig, Target} from "../interfaces/ITenureTypes.sol";
import {IntentLib} from "../libraries/IntentLib.sol";
import {PriceMemoryLib} from "../libraries/PriceMemoryLib.sol";

/// @title Strategy module: EIP-712 targets (A3.2). Programs, bonds, and the ladder land in later steps.
contract StrategyModule is EngineClient {
    constructor(IPoolManager pm, address program, address engine) EngineClient(pm, program, engine) {}

    function _execute(Action a, address, bytes calldata args) internal override returns (bytes memory) {
        if (a == Action.SubmitTarget) return _cbSubmit(args);
        revert UnknownAction();
    }

    /// @dev Anyone may relay. The signer must be the manager or the operator (ECDSA, or ERC-1271 if that address is a contract).
    function submitTarget(uint256 id, Target calldata t, uint64 nonce, uint64 deadline, bytes calldata sig)
        external
        onlyDelegated
    {
        Strategy storage s = _strategy(id);
        if (s.stage == Stage.Retired) revert WrongStage(s.stage);
        if (nonce != s.nonce + 1) revert BadNonce(s.nonce + 1, nonce);
        if (deadline < block.timestamp) revert Expired(deadline);
        bytes32 dig = _digest(id, t, nonce, deadline);
        if (!_signedBy(s.manager, s.operator, dig, sig)) revert InvalidSignature();
        IntentLib.enforce(
            t,
            pools[s.pool].key.tickSpacing,
            pools[s.pool].policy,
            PriceMemoryLib.valTick(headers[s.pool]),
            s.lastTargetAt,
            block.timestamp
        );
        _unlockAction(Action.SubmitTarget, abi.encode(id, t, nonce));
    }

    function DOMAIN_SEPARATOR() external view onlyDelegated returns (bytes32) {
        return IntentLib.domainSeparator(block.chainid, address(this));
    }

    function intentDigest(uint256 id, Target calldata t, uint64 nonce, uint64 deadline)
        external
        view
        onlyDelegated
        returns (bytes32)
    {
        _strategy(id);
        return _digest(id, t, nonce, deadline);
    }

    function poke(uint256) external view onlyDelegated {
        revert NotImplemented();
    }

    function postBond(uint256, uint256, uint256) external view onlyDelegated returns (uint256) {
        revert NotImplemented();
    }

    function reapply(uint256) external view onlyDelegated {
        revert NotImplemented();
    }

    function unbond(uint256) external view onlyDelegated {
        revert NotImplemented();
    }

    function fastTrack(uint256) external view onlyDelegated {
        revert NotImplemented();
    }

    function _digest(uint256 id, Target calldata t, uint64 nonce, uint64 deadline) internal view returns (bytes32) {
        return IntentLib.digest(block.chainid, address(this), id, t.lower, t.upper, t.coreWeightBps, nonce, deadline);
    }

    function _signedBy(address manager_, address operator_, bytes32 dig, bytes calldata sig)
        internal
        view
        returns (bool)
    {
        address recovered = ECDSA.tryRecoverCalldata(dig, sig);
        if (recovered != address(0) && (recovered == manager_ || recovered == operator_)) return true;
        if (manager_.code.length != 0 && SignatureCheckerLib.isValidERC1271SignatureNowCalldata(manager_, dig, sig)) {
            return true;
        }
        if (operator_.code.length != 0 && SignatureCheckerLib.isValidERC1271SignatureNowCalldata(operator_, dig, sig)) {
            return true;
        }
        return false;
    }

    /// @dev Stores the target, then reshapes. Shadow virtual capital and sensors are A3.4, so a Shadow with
    ///      empty inventory records the target and emits `legs = 0`.
    function _cbSubmit(bytes calldata args) internal returns (bytes memory) {
        (uint256 id, Target memory t, uint64 nonce) = abi.decode(args, (uint256, Target, uint64));
        Strategy storage s = strategies[id];
        s.target = t;
        s.nonce = nonce;
        s.lastTargetAt = uint64(block.timestamp);
        _engReshape(id);
        emit TargetApplied(id, t.lower, t.upper, t.coreWeightBps, s.legCount);
        _flush(pools[s.pool]);
        return "";
    }
}
