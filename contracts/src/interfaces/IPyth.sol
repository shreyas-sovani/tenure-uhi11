// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

/// @title Minimum Pyth read interface used by strategy programs.
/// @notice `PythPrice` is named so it does not collide with Uniswap's `Price` types.
///         Field names match Pyth: `price`, `conf`, `expo`, `publishTime`.
interface IPyth {
    struct PythPrice {
        int64 price;
        uint64 conf;
        int32 expo;
        uint256 publishTime;
    }

    /// @dev Reverts when `id` has no price or `block.timestamp > publishTime + age`.
    function getPriceNoOlderThan(bytes32 id, uint256 age) external view returns (PythPrice memory);

    /// @dev Keeper entry point. The strategy program does not call this.
    function updatePriceFeeds(bytes[] calldata updateData) external payable;
}
