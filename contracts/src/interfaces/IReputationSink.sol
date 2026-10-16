// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {RepEvent} from "./ITenureTypes.sol";

/// @title Reputation sink (P1): receives ladder events for portable reputation (e.g. ERC-8004).
interface IReputationSink {
    /// @param score evidence score (WAD) at the time of the event
    function record(uint256 strategyId, uint256 agentId, RepEvent kind, int256 score) external;
}
