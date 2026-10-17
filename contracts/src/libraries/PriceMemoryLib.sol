// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Fixed} from "./Fixed.sol";

/// @title Oracle-free price memory + realized volatility (PRD §7.1, §7.12)
/// @notice A ring of the last K block-open ticks (the pool tick at the first swap of a block, which was set by the
///         previous block and cannot be changed by the current transaction). The valuation tick is the rounded mean.
///         Realized volatility is an EWMA of squared changes between consecutive block-open ticks (lambda = 0.97).
library PriceMemoryLib {
    uint256 internal constant LAMBDA = 0.97e18;
    uint256 internal constant ONE_MINUS_LAMBDA = 0.03e18;
    uint256 internal constant PER_WORD = 10; // 10 x int24 per 256-bit word

    /// @dev One storage slot: 40 + 8 + 8 + 24 + 32 + 128 = 240 bits.
    struct Header {
        uint40 lastBlock;
        uint8 head;
        uint8 k;
        int24 lastTick;
        int32 sum;
        uint128 ewmaVar; // ticks^2, WAD-scaled
    }

    function init(Header storage h, mapping(uint256 => uint256) storage ring, uint8 k, int24 tick) internal {
        uint256 word;
        for (uint256 i; i < PER_WORD; ++i) {
            word |= uint256(uint24(tick)) << (i * 24);
        }
        uint256 words = (uint256(k) + PER_WORD - 1) / PER_WORD;
        for (uint256 w; w < words; ++w) {
            ring[w] = word;
        }
        h.lastBlock = 0;
        h.head = 0;
        h.k = k;
        h.lastTick = tick;
        h.sum = int32(int256(tick) * int256(uint256(k)));
        h.ewmaVar = 0;
    }

    /// @dev Pushes `tick` as this block's open tick if the block has not been observed yet. Returns true if pushed.
    function observe(Header storage hs, mapping(uint256 => uint256) storage ring, int24 tick) internal returns (bool) {
        Header memory h = hs;
        if (h.lastBlock == uint40(block.number)) return false;

        uint256 w = h.head / PER_WORD;
        uint256 shift = (h.head % PER_WORD) * 24;
        uint256 word = ring[w];
        int24 old = int24(uint24(word >> shift));
        word = (word & ~(uint256(0xFFFFFF) << shift)) | (uint256(uint24(tick)) << shift);
        ring[w] = word;

        h.sum = int32(int256(h.sum) + int256(tick) - int256(old));
        h.head = uint8((uint256(h.head) + 1) % h.k);

        int256 d = int256(tick) - int256(h.lastTick);
        uint256 d2 = uint256(d * d);
        h.ewmaVar = uint128((LAMBDA * uint256(h.ewmaVar)) / Fixed.WAD + ONE_MINUS_LAMBDA * d2);
        h.lastTick = tick;
        h.lastBlock = uint40(block.number);
        hs.lastBlock = h.lastBlock;
        hs.head = h.head;
        hs.lastTick = h.lastTick;
        hs.sum = h.sum;
        hs.ewmaVar = h.ewmaVar;
        return true;
    }

    /// @dev round-half-up mean of the ring.
    function valTick(Header storage h) internal view returns (int24) {
        return int24(Fixed.divRoundHalfUp(int256(h.sum), int256(uint256(h.k))));
    }

    /// @dev Valuation tick as if `tick` were pushed for the current block (for views before the first swap of a block).
    function valTickWithCurrent(Header storage hs, mapping(uint256 => uint256) storage ring, int24 tick)
        internal
        view
        returns (int24)
    {
        Header memory h = hs;
        if (h.lastBlock == uint40(block.number)) {
            return int24(Fixed.divRoundHalfUp(int256(h.sum), int256(uint256(h.k))));
        }
        uint256 w = h.head / PER_WORD;
        uint256 shift = (h.head % PER_WORD) * 24;
        int24 old = int24(uint24(ring[w] >> shift));
        int256 s = int256(h.sum) + int256(tick) - int256(old);
        return int24(Fixed.divRoundHalfUp(s, int256(uint256(h.k))));
    }

    /// @dev sigma (ticks per observed block, WAD) = sqrt(ewmaVar * WAD).
    function sigmaWad(Header storage h) internal view returns (uint128) {
        return uint128(Fixed.sqrtWad(uint256(h.ewmaVar)));
    }
}
