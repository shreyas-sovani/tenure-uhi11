// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {ERC20} from "solady/tokens/ERC20.sol";

/// @title Tenure demo token: mintable through a public, capped `faucet` (testnet / local only).
contract MockERC20 is ERC20 {
    string private _name;
    string private _symbol;
    uint8 private immutable _decimals;
    /// @notice Max tokens (in whole units) mintable per `faucet` call.
    uint256 public constant FAUCET_MAX_UNITS = 1_000_000;

    constructor(string memory name_, string memory symbol_, uint8 decimals_) {
        _name = name_;
        _symbol = symbol_;
        _decimals = decimals_;
    }

    function name() public view override returns (string memory) {
        return _name;
    }

    function symbol() public view override returns (string memory) {
        return _symbol;
    }

    function decimals() public view override returns (uint8) {
        return _decimals;
    }

    /// @notice Public faucet: mints `amount` (raw units) to the caller, capped per call.
    function faucet(uint256 amount) external {
        require(amount <= FAUCET_MAX_UNITS * 10 ** _decimals, "faucet cap");
        _mint(msg.sender, amount);
    }

    /// @notice Unrestricted mint for local tests and scripts.
    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}
