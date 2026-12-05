// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";

/// @title StardustToken
/// @notice Reward token (DUST) earned by staking Nocturne NFTs.
/// @dev No initial supply and no owner mint. The deployer names the minter once (the staking contract);
///      after that, no one can change it and only the staking contract can create new DUST.
contract StardustToken is ERC20, ERC20Permit {
    /// @notice Address allowed to mint. Set once.
    address public minter;
    address private immutable _deployer;

    event MinterSet(address indexed minter);

    error NotMinter();
    error NotDeployer();
    error MinterAlreadySet();
    error ZeroAddress();

    constructor() ERC20("Stardust", "DUST") ERC20Permit("Stardust") {
        _deployer = msg.sender;
    }

    /// @notice One-time hand-over of minting rights.
    function setMinter(address minter_) external {
        if (msg.sender != _deployer) revert NotDeployer();
        if (minter != address(0)) revert MinterAlreadySet();
        if (minter_ == address(0)) revert ZeroAddress();
        minter = minter_;
        emit MinterSet(minter_);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != minter) revert NotMinter();
        _mint(to, amount);
    }
}
