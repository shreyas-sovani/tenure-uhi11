// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {ProgramCtx, Target} from "./ITenureTypes.sol";

/// @title On-chain strategy program (view-only; called by the hook with a gas cap, failures are no-ops)
interface IStrategyProgram {
    function computeTarget(PoolId pool, ProgramCtx calldata ctx, bytes calldata params)
        external
        view
        returns (Target memory t, bool shouldUpdate);
}
