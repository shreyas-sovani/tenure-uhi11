// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IReputationRegistry} from "../interfaces/IReputationRegistry.sol";
import {IReputationSink} from "../interfaces/IReputationSink.sol";
import {RepEvent} from "../interfaces/ITenureTypes.sol";

/// @title Forwards ladder events to an ERC-8004 reputation registry.
/// @dev `value` is the WAD evidence score clamped into `int128`. `valueDecimals` is 18.
///      `tag1` is `tenure`. `tag2` is `promoted`, `frozen`, or `slashed`.
contract ERC8004Sink is IReputationSink {
    IReputationRegistry public immutable registry;

    constructor(address registry_) {
        registry = IReputationRegistry(registry_);
    }

    /// @dev `agentId` is the id passed to `record`, not `strategyId`.
    function record(uint256, uint256 agentId, RepEvent kind, int256 score) external {
        registry.giveFeedback(agentId, _clamp(score), 18, "tenure", _tag2(kind), "", "", bytes32(0));
    }

    function _clamp(int256 v) internal pure returns (int128) {
        if (v > type(int128).max) return type(int128).max;
        if (v < type(int128).min) return type(int128).min;
        return int128(v);
    }

    function _tag2(RepEvent kind) internal pure returns (string memory) {
        if (kind == RepEvent.Frozen) return "frozen";
        if (kind == RepEvent.Slashed) return "slashed";
        return "promoted";
    }
}
