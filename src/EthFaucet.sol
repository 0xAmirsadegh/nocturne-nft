// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

/// @title EthFaucet
/// @notice Testnet gas station for the demo dApp. An approved relayer (the dApp's backend) pays the
///         transaction fee and sends a small amount of test ETH to a visitor, so a brand-new wallet can
///         take part in the sale without hunting for a faucet.
/// @dev - One drip per address per `cooldown`, enforced on-chain, so the backend cannot be used to bypass it.
///      - Wallets that already hold at least one drip are skipped, to stretch the budget.
///      - State is updated before ETH is sent, and the call is `nonReentrant`.
contract EthFaucet is Ownable2Step, ReentrancyGuard, Pausable {
    /// @notice ETH sent per drip.
    uint256 public dripAmount;
    /// @notice Seconds an address must wait between drips.
    uint256 public cooldown;

    mapping(address relayer => bool allowed) public isRelayer;
    mapping(address account => uint256 timestamp) public lastDripAt;

    event Dripped(address indexed recipient, address indexed relayer, uint256 amount);
    event RelayerUpdated(address indexed relayer, bool allowed);
    event ConfigUpdated(uint256 dripAmount, uint256 cooldown);
    event Funded(address indexed from, uint256 amount);
    event Withdrawn(address indexed to, uint256 amount);

    error ZeroAddress();
    error ZeroAmount();
    error NotRelayer(address caller);
    error CooldownActive(uint256 availableAt);
    error AlreadyHasGas();
    error EmptyFaucet();
    error EthTransferFailed();

    constructor(uint256 dripAmount_, uint256 cooldown_, address initialOwner) Ownable(initialOwner) {
        _setConfig(dripAmount_, cooldown_);
    }

    receive() external payable {
        emit Funded(msg.sender, msg.value);
    }

    /// @notice Relayer-only: send one drip of test ETH to `recipient`.
    function dripTo(address recipient) external nonReentrant whenNotPaused {
        if (!isRelayer[msg.sender]) revert NotRelayer(msg.sender);
        if (recipient == address(0)) revert ZeroAddress();

        uint256 availableAt = nextDripAt(recipient);
        if (block.timestamp < availableAt) revert CooldownActive(availableAt);

        uint256 amount = dripAmount;
        if (recipient.balance >= amount) revert AlreadyHasGas();
        if (address(this).balance < amount) revert EmptyFaucet();

        lastDripAt[recipient] = block.timestamp;

        (bool ok,) = recipient.call{value: amount}("");
        if (!ok) revert EthTransferFailed();

        emit Dripped(recipient, msg.sender, amount);
    }

    /// @notice Timestamp from which `account` may receive another drip (0 = now).
    function nextDripAt(address account) public view returns (uint256) {
        uint256 last = lastDripAt[account];
        return last == 0 ? 0 : last + cooldown;
    }

    // ----------------------------------------------------------------------
    // Owner
    // ----------------------------------------------------------------------

    function setRelayer(address relayer, bool allowed) external onlyOwner {
        if (relayer == address(0)) revert ZeroAddress();
        isRelayer[relayer] = allowed;
        emit RelayerUpdated(relayer, allowed);
    }

    function setConfig(uint256 dripAmount_, uint256 cooldown_) external onlyOwner {
        _setConfig(dripAmount_, cooldown_);
    }

    function withdraw(uint256 amount) external onlyOwner nonReentrant {
        (bool ok,) = owner().call{value: amount}("");
        if (!ok) revert EthTransferFailed();
        emit Withdrawn(owner(), amount);
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function _setConfig(uint256 dripAmount_, uint256 cooldown_) internal {
        if (dripAmount_ == 0) revert ZeroAmount();
        dripAmount = dripAmount_;
        cooldown = cooldown_;
        emit ConfigUpdated(dripAmount_, cooldown_);
    }
}
