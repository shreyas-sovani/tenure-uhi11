// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPyth} from "../interfaces/IPyth.sol";

/// @title Mock Pyth core. Tests write a price directly. `updatePriceFeeds` is a payable no-op.
contract MockPyth is IPyth {
    struct Stored {
        int64 price;
        int32 expo;
        uint256 publishTime;
        bool exists;
    }

    mapping(bytes32 => Stored) internal prices;

    error PriceNotSet(bytes32 id);
    error StalePrice(bytes32 id, uint256 publishTime, uint256 age);

    function setPrice(bytes32 id, int64 price, int32 expo, uint256 publishTime) external {
        prices[id] = Stored({price: price, expo: expo, publishTime: publishTime, exists: true});
    }

    function getPriceNoOlderThan(bytes32 id, uint256 age) external view returns (PythPrice memory) {
        Stored memory s = prices[id];
        if (!s.exists) revert PriceNotSet(id);
        if (block.timestamp > s.publishTime + age) revert StalePrice(id, s.publishTime, age);
        return PythPrice({price: s.price, conf: 0, expo: s.expo, publishTime: s.publishTime});
    }

    function updatePriceFeeds(bytes[] calldata) external payable {}
}
