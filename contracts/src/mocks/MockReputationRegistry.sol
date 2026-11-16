// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IReputationRegistry} from "../interfaces/IReputationRegistry.sol";

/// @title Mock ERC-8004 reputation registry.
/// @dev The last call is packed into two slots. Five cold `SSTORE`s for a public string struct do not fit in the
///      hook's 300_000 gas stipend. `last()` returns that call. `count` is how many times `giveFeedback` ran.
contract MockReputationRegistry is IReputationRegistry {
    struct Call {
        uint256 agentId;
        int128 value;
        uint8 valueDecimals;
        string tag1;
        string tag2;
    }

    /// @dev Emitted with the strings `giveFeedback` received, including calls that `last()` later overwrites.
    event Recorded(uint256 agentId, int128 value, uint8 valueDecimals, string tag1, string tag2);

    uint256 internal constant _DEC_SHIFT = 128;
    uint256 internal constant _TAG1_SHIFT = 136;
    uint256 internal constant _TAG2_SHIFT = 144;
    uint256 internal constant _COUNT_SHIFT = 152;

    uint256 internal _agentId;
    uint256 internal _packed;

    function count() public view returns (uint256) {
        return (_packed >> _COUNT_SHIFT) & type(uint64).max;
    }

    function last() public view returns (Call memory) {
        return Call({
            agentId: _agentId,
            value: int128(uint128(_packed)),
            valueDecimals: uint8(_packed >> _DEC_SHIFT),
            tag1: _word(uint8(_packed >> _TAG1_SHIFT)),
            tag2: _word(uint8(_packed >> _TAG2_SHIFT))
        });
    }

    function giveFeedback(
        uint256 agentId,
        int128 value,
        uint8 valueDecimals,
        string calldata tag1,
        string calldata tag2,
        string calldata,
        string calldata,
        bytes32
    ) external {
        uint256 c = count() + 1;
        _agentId = agentId;
        _packed = uint256(uint128(value)) | (uint256(valueDecimals) << _DEC_SHIFT)
            | (uint256(_code(tag1)) << _TAG1_SHIFT) | (uint256(_code(tag2)) << _TAG2_SHIFT)
            | ((c & type(uint64).max) << _COUNT_SHIFT);
        emit Recorded(agentId, value, valueDecimals, tag1, tag2);
    }

    function _code(string calldata s) internal pure returns (uint8) {
        bytes32 h = keccak256(bytes(s));
        if (h == keccak256("tenure")) return 1;
        if (h == keccak256("promoted")) return 2;
        if (h == keccak256("frozen")) return 3;
        if (h == keccak256("slashed")) return 4;
        return 0;
    }

    function _word(uint8 code) internal pure returns (string memory) {
        if (code == 1) return "tenure";
        if (code == 2) return "promoted";
        if (code == 3) return "frozen";
        if (code == 4) return "slashed";
        return "";
    }
}
