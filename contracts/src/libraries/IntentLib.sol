// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Target, Policy} from "../interfaces/ITenureTypes.sol";
import {ITenureErrors} from "../interfaces/ITenureErrors.sol";

/// @title EIP-712 target intents (PRD §7.14)
/// @dev Domain `{name: "Tenure", version: "1", chainId, verifyingContract}`. The signed struct is
///      `Target(uint256 strategyId,int24 tickLower,int24 tickUpper,uint16 coreWeightBps,uint64 nonce,uint64 deadline)`.
///      Digest matches viem `hashTypedData` (`keccak256(0x1901 ‖ domainSeparator ‖ structHash)`).
library IntentLib {
    bytes32 internal constant TARGET_TYPEHASH = keccak256(
        "Target(uint256 strategyId,int24 tickLower,int24 tickUpper,uint16 coreWeightBps,uint64 nonce,uint64 deadline)"
    );
    bytes32 internal constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 internal constant NAME_HASH = keccak256("Tenure");
    bytes32 internal constant VERSION_HASH = keccak256("1");

    function domainSeparator(uint256 chainId, address verifyingContract) internal pure returns (bytes32) {
        return keccak256(abi.encode(DOMAIN_TYPEHASH, NAME_HASH, VERSION_HASH, chainId, verifyingContract));
    }

    function structHash(
        uint256 strategyId,
        int24 tickLower,
        int24 tickUpper,
        uint16 coreWeightBps,
        uint64 nonce,
        uint64 deadline
    ) internal pure returns (bytes32) {
        return keccak256(abi.encode(TARGET_TYPEHASH, strategyId, tickLower, tickUpper, coreWeightBps, nonce, deadline));
    }

    function digest(
        uint256 chainId,
        address verifyingContract,
        uint256 strategyId,
        int24 tickLower,
        int24 tickUpper,
        uint16 coreWeightBps,
        uint64 nonce,
        uint64 deadline
    ) internal pure returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                hex"1901",
                domainSeparator(chainId, verifyingContract),
                structHash(strategyId, tickLower, tickUpper, coreWeightBps, nonce, deadline)
            )
        );
    }

    /// @dev Width, alignment, core weight, offset from `valTick`, and the minimum interval since the last target.
    ///      The first target (`lastTargetAt == 0`) skips the cooldown.
    function enforce(
        Target memory t,
        int24 spacing,
        Policy memory po,
        int24 valTick,
        uint64 lastTargetAt,
        uint256 nowTs
    ) internal pure {
        if (spacing == 0 || t.lower >= t.upper || t.lower % spacing != 0 || t.upper % spacing != 0) {
            revert ITenureErrors.MisalignedTicks();
        }
        int24 w = t.upper - t.lower;
        if (w < po.minWidth || w > po.maxWidth) revert ITenureErrors.PolicyWidth(w);
        if (t.coreWeightBps > 10_000) revert ITenureErrors.InvalidTarget();

        int256 mid = (int256(t.lower) + int256(t.upper)) / 2;
        int256 off = mid - int256(valTick);
        if (off < 0) off = -off;
        if (off > int256(po.maxOffset)) {
            revert ITenureErrors.PolicyOffset(off > type(int24).max ? type(int24).max : int24(off));
        }

        if (lastTargetAt != 0 && po.minTargetInterval != 0) {
            uint256 ready = uint256(lastTargetAt) + po.minTargetInterval;
            if (nowTs < ready) revert ITenureErrors.PolicyCooldown(uint64(ready));
        }
    }

    /// @dev Geometric policy only (alignment, width, core weight, offset). No cooldown.
    ///      `poke` uses this and skips the update when it is false, instead of reverting.
    function fits(Target memory t, int24 spacing, Policy memory po, int24 valTick) internal pure returns (bool) {
        if (spacing == 0 || t.lower >= t.upper || t.lower % spacing != 0 || t.upper % spacing != 0) return false;
        int256 w = int256(t.upper) - int256(t.lower);
        if (w < int256(po.minWidth) || w > int256(po.maxWidth) || t.coreWeightBps > 10_000) return false;
        int256 off = (int256(t.lower) + int256(t.upper)) / 2 - int256(valTick);
        if (off < 0) off = -off;
        return off <= int256(po.maxOffset);
    }
}
