// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {EnumerableSet} from "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";
import {StardustToken} from "./StardustToken.sol";

/// @title NocturneStaking
/// @notice Stake Nocturne NFTs to earn Stardust (DUST). Each staked NFT earns the same fixed amount per day,
///         accrued every second.
/// @dev - Rewards are minted on claim, so the pool can never run dry.
///      - Per-wallet accounting (count x rate x time) keeps every action O(1) in rewards, however many NFTs
///        are staked.
///      - Unstaking is never paused or blocked: owners can always take their NFTs back.
contract NocturneStaking is Ownable2Step, ReentrancyGuard {
    using EnumerableSet for EnumerableSet.UintSet;

    struct Account {
        uint128 staked;
        uint64 lastUpdate;
        uint256 accrued;
    }

    IERC721 public immutable nft;
    StardustToken public immutable dust;
    /// @notice DUST earned per staked NFT per day (18 decimals).
    uint256 public immutable rewardPerDay;

    mapping(uint256 tokenId => address owner) public stakerOf;
    mapping(address owner => Account) public accounts;
    mapping(address owner => EnumerableSet.UintSet) private _stakedTokens;
    uint256 public totalStaked;

    event Staked(address indexed owner, uint256 indexed tokenId);
    event Unstaked(address indexed owner, uint256 indexed tokenId);
    event Claimed(address indexed owner, uint256 amount);
    event Rescued(uint256 indexed tokenId, address indexed to);

    error EmptyList();
    error NotStaker();
    error NothingToClaim();
    error TokenIsStaked();
    error ZeroAddress();
    error InvalidConfig();

    constructor(address initialOwner, IERC721 nft_, StardustToken dust_, uint256 rewardPerDay_) Ownable(initialOwner) {
        if (address(nft_) == address(0) || address(dust_) == address(0)) revert ZeroAddress();
        if (rewardPerDay_ == 0) revert InvalidConfig();
        nft = nft_;
        dust = dust_;
        rewardPerDay = rewardPerDay_;
    }

    // ----------------------------------------------------------------------
    // Staking
    // ----------------------------------------------------------------------

    /// @notice Stake NFTs. Call `setApprovalForAll(staking, true)` on the NFT first.
    function stake(uint256[] calldata tokenIds) external nonReentrant {
        uint256 n = tokenIds.length;
        if (n == 0) revert EmptyList();
        _accrue(msg.sender);

        for (uint256 i; i < n; ++i) {
            uint256 id = tokenIds[i];
            // transferFrom reverts unless msg.sender owns the token and this contract is approved.
            nft.transferFrom(msg.sender, address(this), id);
            stakerOf[id] = msg.sender;
            _stakedTokens[msg.sender].add(id);
            emit Staked(msg.sender, id);
        }
        accounts[msg.sender].staked += uint128(n);
        totalStaked += n;
    }

    /// @notice Take NFTs back. Earned DUST stays claimable.
    function unstake(uint256[] calldata tokenIds) external nonReentrant {
        uint256 n = tokenIds.length;
        if (n == 0) revert EmptyList();
        _accrue(msg.sender);

        for (uint256 i; i < n; ++i) {
            uint256 id = tokenIds[i];
            if (stakerOf[id] != msg.sender) revert NotStaker();
            delete stakerOf[id];
            _stakedTokens[msg.sender].remove(id);
            nft.transferFrom(address(this), msg.sender, id);
            emit Unstaked(msg.sender, id);
        }
        accounts[msg.sender].staked -= uint128(n);
        totalStaked -= n;
    }

    /// @notice Mint all DUST earned so far to the caller.
    function claim() external nonReentrant {
        _accrue(msg.sender);
        uint256 amount = accounts[msg.sender].accrued;
        if (amount == 0) revert NothingToClaim();
        accounts[msg.sender].accrued = 0;
        dust.mint(msg.sender, amount);
        emit Claimed(msg.sender, amount);
    }

    // ----------------------------------------------------------------------
    // Views
    // ----------------------------------------------------------------------

    /// @notice DUST `owner` could claim right now.
    function pendingRewards(address owner_) public view returns (uint256) {
        Account memory a = accounts[owner_];
        return a.accrued + _earned(a);
    }

    function stakedTokensOf(address owner_) external view returns (uint256[] memory) {
        return _stakedTokens[owner_].values();
    }

    // ----------------------------------------------------------------------
    // Admin
    // ----------------------------------------------------------------------

    /// @notice Return an NFT sent here directly by mistake (with transferFrom, outside `stake`).
    ///         Staked NFTs can never be touched by the owner.
    function rescue(uint256 tokenId, address to) external onlyOwner {
        if (stakerOf[tokenId] != address(0)) revert TokenIsStaked();
        if (to == address(0)) revert ZeroAddress();
        nft.transferFrom(address(this), to, tokenId);
        emit Rescued(tokenId, to);
    }

    // ----------------------------------------------------------------------
    // Internal
    // ----------------------------------------------------------------------

    function _accrue(address owner_) private {
        Account storage a = accounts[owner_];
        a.accrued += _earned(a);
        a.lastUpdate = uint64(block.timestamp);
    }

    function _earned(Account memory a) private view returns (uint256) {
        if (a.staked == 0) return 0;
        return (uint256(a.staked) * rewardPerDay * (block.timestamp - a.lastUpdate)) / 1 days;
    }
}
