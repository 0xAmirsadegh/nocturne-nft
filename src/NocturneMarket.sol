// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {IERC2981} from "@openzeppelin/contracts/interfaces/IERC2981.sol";
import {IERC165} from "@openzeppelin/contracts/utils/introspection/IERC165.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {EnumerableSet} from "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";

/// @title NocturneMarket
/// @notice Fixed-price marketplace for one collection. Listings are non-custodial: the NFT stays in the
///         seller's wallet until it sells. Every sale pays the creator royalty (ERC-2981), a small market fee
///         and the seller, in one transaction.
/// @dev - A listing is only valid while the seller still owns the token and the market is approved; stale
///        listings revert on purchase and anyone can clear them.
///      - Payments are pushed, but a recipient that rejects ETH can't block a sale: its share is kept in
///        `proceeds` and withdrawn later.
///      - The buyer must send the exact price, so nothing is ever overpaid.
contract NocturneMarket is Ownable2Step, ReentrancyGuard {
    using EnumerableSet for EnumerableSet.UintSet;

    struct Listing {
        address seller;
        uint96 price;
    }

    /// @notice The collection traded here.
    IERC721 public immutable nft;
    /// @notice Market fee, in basis points of the price.
    uint16 public feeBps;
    /// @notice Receives the market fee.
    address public feeRecipient;

    /// @notice The market fee can never exceed 5%.
    uint16 public constant MAX_FEE_BPS = 500;
    uint256 private constant BPS = 10_000;
    /// @dev Gas forwarded to each payee. Enough for a smart wallet, too little to grief the buyer.
    uint256 private constant PAYMENT_GAS = 50_000;

    mapping(uint256 tokenId => Listing) public listings;
    /// @notice ETH owed to addresses whose direct payment failed.
    mapping(address account => uint256 amount) public proceeds;
    EnumerableSet.UintSet private _listed;

    event Listed(uint256 indexed tokenId, address indexed seller, uint256 price);
    event PriceUpdated(uint256 indexed tokenId, uint256 price);
    event Cancelled(uint256 indexed tokenId, address indexed seller);
    event Sold(
        uint256 indexed tokenId,
        address indexed seller,
        address indexed buyer,
        uint256 price,
        uint256 royalty,
        uint256 fee
    );
    event PaymentDeferred(address indexed account, uint256 amount);
    event ProceedsWithdrawn(address indexed account, uint256 amount);
    event FeeUpdated(address indexed recipient, uint16 bps);

    error NotTokenOwner();
    error NotApproved();
    error InvalidPrice();
    error NotListed();
    error NotSeller();
    error WrongPayment(uint256 expected, uint256 sent);
    error StaleListing();
    error ListingStillValid();
    error FeeTooHigh();
    error ZeroAddress();
    error NothingToWithdraw();
    error TransferFailed();

    constructor(address initialOwner, IERC721 nft_, address feeRecipient_, uint16 feeBps_) Ownable(initialOwner) {
        if (address(nft_) == address(0) || feeRecipient_ == address(0)) revert ZeroAddress();
        if (feeBps_ > MAX_FEE_BPS) revert FeeTooHigh();
        nft = nft_;
        feeRecipient = feeRecipient_;
        feeBps = feeBps_;
    }

    // ----------------------------------------------------------------------
    // Sellers
    // ----------------------------------------------------------------------

    /// @notice List `tokenId` for `price` wei. Approve this contract on the NFT first.
    function list(uint256 tokenId, uint256 price) external {
        if (nft.ownerOf(tokenId) != msg.sender) revert NotTokenOwner();
        if (!_isApproved(msg.sender, tokenId)) revert NotApproved();
        if (price == 0 || price > type(uint96).max) revert InvalidPrice();

        listings[tokenId] = Listing(msg.sender, uint96(price));
        _listed.add(tokenId);
        emit Listed(tokenId, msg.sender, price);
    }

    function updatePrice(uint256 tokenId, uint256 price) external {
        Listing storage l = listings[tokenId];
        if (l.seller == address(0)) revert NotListed();
        if (l.seller != msg.sender) revert NotSeller();
        if (price == 0 || price > type(uint96).max) revert InvalidPrice();
        l.price = uint96(price);
        emit PriceUpdated(tokenId, price);
    }

    function cancel(uint256 tokenId) external {
        address seller = listings[tokenId].seller;
        if (seller == address(0)) revert NotListed();
        if (seller != msg.sender) revert NotSeller();
        _remove(tokenId);
        emit Cancelled(tokenId, seller);
    }

    /// @notice Anyone can clear a listing that can no longer be filled: the seller sold or moved the token,
    ///         or revoked the market's approval.
    function clearStale(uint256 tokenId) external {
        address seller = listings[tokenId].seller;
        if (seller == address(0)) revert NotListed();
        if (_isValid(tokenId, seller)) revert ListingStillValid();
        _remove(tokenId);
        emit Cancelled(tokenId, seller);
    }

    // ----------------------------------------------------------------------
    // Buyers
    // ----------------------------------------------------------------------

    /// @notice Buy `tokenId` by sending exactly its price.
    function buy(uint256 tokenId) external payable nonReentrant {
        Listing memory l = listings[tokenId];
        if (l.seller == address(0)) revert NotListed();
        if (msg.value != l.price) revert WrongPayment(l.price, msg.value);
        if (!_isValid(tokenId, l.seller)) revert StaleListing();

        _remove(tokenId);

        (address royaltyReceiver, uint256 royalty) = _royalty(tokenId, l.price);
        uint256 fee = (uint256(l.price) * feeBps) / BPS;
        // Royalty is capped by the NFT contract and the fee by MAX_FEE_BPS, so this never underflows
        // for this collection; the check keeps the market safe for any ERC-2981 value.
        if (royalty + fee > l.price) royalty = l.price - fee;
        uint256 sellerAmount = l.price - royalty - fee;

        nft.safeTransferFrom(l.seller, msg.sender, tokenId);

        _pay(royaltyReceiver, royalty);
        _pay(feeRecipient, fee);
        _pay(l.seller, sellerAmount);

        emit Sold(tokenId, l.seller, msg.sender, l.price, royalty, fee);
    }

    /// @notice Withdraw ETH whose direct payment failed earlier.
    function withdrawProceeds() external nonReentrant {
        uint256 amount = proceeds[msg.sender];
        if (amount == 0) revert NothingToWithdraw();
        proceeds[msg.sender] = 0;
        (bool ok,) = msg.sender.call{value: amount}("");
        if (!ok) revert TransferFailed();
        emit ProceedsWithdrawn(msg.sender, amount);
    }

    // ----------------------------------------------------------------------
    // Views
    // ----------------------------------------------------------------------

    function listedCount() external view returns (uint256) {
        return _listed.length();
    }

    /// @notice A page of active listings, newest last. `valid` is false for listings that can't be filled.
    function getListings(uint256 offset, uint256 limit)
        external
        view
        returns (uint256[] memory tokenIds, Listing[] memory items, bool[] memory valid)
    {
        uint256 total = _listed.length();
        uint256 end = offset + limit > total ? total : offset + limit;
        uint256 size = end > offset ? end - offset : 0;

        tokenIds = new uint256[](size);
        items = new Listing[](size);
        valid = new bool[](size);
        for (uint256 i; i < size; ++i) {
            uint256 id = _listed.at(offset + i);
            tokenIds[i] = id;
            items[i] = listings[id];
            valid[i] = _isValid(id, items[i].seller);
        }
    }

    /// @notice How a sale at `price` would be split.
    function quote(uint256 tokenId, uint256 price)
        external
        view
        returns (uint256 royalty, uint256 fee, uint256 sellerAmount)
    {
        (, royalty) = _royalty(tokenId, price);
        fee = (price * feeBps) / BPS;
        if (royalty + fee > price) royalty = price - fee;
        sellerAmount = price - royalty - fee;
    }

    // ----------------------------------------------------------------------
    // Admin
    // ----------------------------------------------------------------------

    function setFee(address recipient, uint16 bps) external onlyOwner {
        if (recipient == address(0)) revert ZeroAddress();
        if (bps > MAX_FEE_BPS) revert FeeTooHigh();
        feeRecipient = recipient;
        feeBps = bps;
        emit FeeUpdated(recipient, bps);
    }

    // ----------------------------------------------------------------------
    // Internal
    // ----------------------------------------------------------------------

    function _remove(uint256 tokenId) private {
        delete listings[tokenId];
        _listed.remove(tokenId);
    }

    function _isApproved(address owner_, uint256 tokenId) private view returns (bool) {
        return nft.getApproved(tokenId) == address(this) || nft.isApprovedForAll(owner_, address(this));
    }

    function _isValid(uint256 tokenId, address seller) private view returns (bool) {
        try nft.ownerOf(tokenId) returns (address currentOwner) {
            return currentOwner == seller && _isApproved(seller, tokenId);
        } catch {
            return false;
        }
    }

    function _royalty(uint256 tokenId, uint256 price) private view returns (address receiver, uint256 amount) {
        if (IERC165(address(nft)).supportsInterface(type(IERC2981).interfaceId)) {
            (receiver, amount) = IERC2981(address(nft)).royaltyInfo(tokenId, price);
            if (receiver == address(0)) amount = 0;
        }
    }

    /// @dev Push the payment; if the recipient rejects it, credit it to `proceeds` instead of reverting.
    function _pay(address to, uint256 amount) private {
        if (amount == 0) return;
        (bool ok,) = to.call{value: amount, gas: PAYMENT_GAS}("");
        if (!ok) {
            proceeds[to] += amount;
            emit PaymentDeferred(to, amount);
        }
    }
}
