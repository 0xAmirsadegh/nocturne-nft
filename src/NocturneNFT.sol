// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC721Enumerable} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721Enumerable.sol";
import {ERC2981} from "@openzeppelin/contracts/token/common/ERC2981.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {NocturneRenderer} from "./NocturneRenderer.sol";

/// @title NocturneNFT
/// @notice A generative collection of night skies whose artwork lives entirely on-chain. Minting is free and
///         limited per wallet; each token gets a random seed at mint, and the renderer turns that seed into SVG.
/// @dev - Supply, wallet limit and renderer are fixed at deployment.
///      - ERC-2981 royalties let marketplaces pay the creator on every resale.
///      - Seeds mix block data with the minter and token id. That is unpredictable enough for art, not for
///        anything of monetary value.
contract NocturneNFT is ERC721Enumerable, ERC2981, Ownable2Step {
    /// @notice Contract that draws the artwork.
    NocturneRenderer public immutable renderer;
    /// @notice Hard cap on the number of tokens.
    uint256 public immutable maxSupply;
    /// @notice Public mints allowed per wallet.
    uint256 public immutable maxPerWallet;

    /// @notice Royalty share is capped at 10%.
    uint96 public constant MAX_ROYALTY_BPS = 1_000;

    /// @notice Tokens minted so far. Token ids run from 1 to `totalMinted`.
    uint256 public totalMinted;
    /// @notice Whether public minting is open.
    bool public mintOpen = true;

    mapping(uint256 tokenId => bytes32 seed) public seedOf;
    mapping(address account => uint256 count) public mintedBy;

    event Minted(address indexed to, uint256 indexed tokenId, bytes32 seed);
    event MintOpenUpdated(bool open);
    event RoyaltyUpdated(address indexed receiver, uint96 bps);

    error MintClosed();
    error SoldOut();
    error WalletLimitReached();
    error InvalidQuantity();
    error InvalidConfig();
    error RoyaltyTooHigh();

    constructor(
        address initialOwner,
        NocturneRenderer renderer_,
        uint256 maxSupply_,
        uint256 maxPerWallet_,
        address royaltyReceiver,
        uint96 royaltyBps
    ) ERC721("Nocturne", "NOCT") Ownable(initialOwner) {
        if (address(renderer_) == address(0) || maxSupply_ == 0 || maxPerWallet_ == 0) {
            revert InvalidConfig();
        }
        if (royaltyBps > MAX_ROYALTY_BPS) revert RoyaltyTooHigh();
        renderer = renderer_;
        maxSupply = maxSupply_;
        maxPerWallet = maxPerWallet_;
        _setDefaultRoyalty(royaltyReceiver, royaltyBps);
    }

    // ----------------------------------------------------------------------
    // Minting
    // ----------------------------------------------------------------------

    /// @notice Mint `quantity` tokens for free (gas only).
    function mint(uint256 quantity) external {
        if (!mintOpen) revert MintClosed();
        if (quantity == 0) revert InvalidQuantity();
        if (mintedBy[msg.sender] + quantity > maxPerWallet) revert WalletLimitReached();
        mintedBy[msg.sender] += quantity;
        _mintBatch(msg.sender, quantity);
    }

    /// @notice Team reserve: mint outside the per-wallet limit, still within the supply cap.
    function reserveMint(address to, uint256 quantity) external onlyOwner {
        if (quantity == 0) revert InvalidQuantity();
        _mintBatch(to, quantity);
    }

    /// @notice Number of public mints `account` can still make.
    function mintsLeft(address account) external view returns (uint256) {
        uint256 used = mintedBy[account];
        uint256 walletLeft = used >= maxPerWallet ? 0 : maxPerWallet - used;
        uint256 supplyLeft = maxSupply - totalMinted;
        return walletLeft < supplyLeft ? walletLeft : supplyLeft;
    }

    // ----------------------------------------------------------------------
    // Metadata
    // ----------------------------------------------------------------------

    /// @notice Fully on-chain metadata and SVG artwork.
    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        _requireOwned(tokenId);
        return renderer.tokenURI(tokenId, seedOf[tokenId]);
    }

    /// @notice Every token id held by `account`, for wallets and dApps.
    function tokensOfOwner(address account) external view returns (uint256[] memory ids) {
        uint256 count = balanceOf(account);
        ids = new uint256[](count);
        for (uint256 i; i < count; ++i) {
            ids[i] = tokenOfOwnerByIndex(account, i);
        }
    }

    // ----------------------------------------------------------------------
    // Admin
    // ----------------------------------------------------------------------

    function setMintOpen(bool open) external onlyOwner {
        mintOpen = open;
        emit MintOpenUpdated(open);
    }

    function setRoyalty(address receiver, uint96 bps) external onlyOwner {
        if (bps > MAX_ROYALTY_BPS) revert RoyaltyTooHigh();
        _setDefaultRoyalty(receiver, bps);
        emit RoyaltyUpdated(receiver, bps);
    }

    // ----------------------------------------------------------------------
    // Internal
    // ----------------------------------------------------------------------

    /// @dev Ids are reserved before any `onERC721Received` callback runs, so a re-entrant mint can't push
    ///      the supply past the cap.
    function _mintBatch(address to, uint256 quantity) private {
        uint256 first = totalMinted + 1;
        if (totalMinted + quantity > maxSupply) revert SoldOut();
        totalMinted += quantity;

        for (uint256 id = first; id < first + quantity; ++id) {
            bytes32 seed = keccak256(abi.encode(id, to, block.prevrandao, blockhash(block.number - 1)));
            seedOf[id] = seed;
            _safeMint(to, id);
            emit Minted(to, id, seed);
        }
    }

    function supportsInterface(bytes4 interfaceId) public view override(ERC721Enumerable, ERC2981) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}
