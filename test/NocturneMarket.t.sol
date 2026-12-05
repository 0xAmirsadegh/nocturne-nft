// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {NocturneNFT} from "../src/NocturneNFT.sol";
import {NocturneRenderer} from "../src/NocturneRenderer.sol";
import {NocturneMarket} from "../src/NocturneMarket.sol";

/// A seller whose wallet refuses ETH until told otherwise.
contract PickySeller {
    bool public acceptEth;

    function mint(NocturneNFT nft) external {
        nft.mint(1);
    }

    function approveAndList(NocturneNFT nft, NocturneMarket market, uint256 id, uint256 price) external {
        nft.setApprovalForAll(address(market), true);
        market.list(id, price);
    }

    function setAcceptEth(bool accept) external {
        acceptEth = accept;
    }

    function withdraw(NocturneMarket market) external {
        market.withdrawProceeds();
    }

    function onERC721Received(address, address, uint256, bytes calldata) external pure returns (bytes4) {
        return this.onERC721Received.selector;
    }

    receive() external payable {
        require(acceptEth, "no thanks");
    }
}

/// A buyer that tries to buy a second listing while receiving the first NFT.
contract ReentrantBuyer {
    NocturneMarket internal immutable market;
    uint256 internal secondId;
    uint256 internal secondPrice;

    constructor(NocturneMarket market_) {
        market = market_;
    }

    function buyTwo(uint256 firstId, uint256 firstPrice, uint256 id2, uint256 price2) external payable {
        secondId = id2;
        secondPrice = price2;
        market.buy{value: firstPrice}(firstId);
    }

    function onERC721Received(address, address, uint256, bytes calldata) external returns (bytes4) {
        if (secondId != 0) {
            uint256 id = secondId;
            secondId = 0;
            market.buy{value: secondPrice}(id);
        }
        return this.onERC721Received.selector;
    }
}

contract NocturneMarketTest is Test {
    NocturneNFT internal nft;
    NocturneMarket internal market;

    address internal owner = makeAddr("owner");
    address internal creator = makeAddr("creator");
    address internal treasury = makeAddr("treasury");
    address internal alice = makeAddr("alice"); // seller
    address internal bob = makeAddr("bob"); // buyer
    address internal carol = makeAddr("carol");

    uint96 internal constant ROYALTY_BPS = 500; // 5%
    uint16 internal constant FEE_BPS = 100; // 1%
    uint256 internal constant PRICE = 1 ether;

    event Sold(
        uint256 indexed tokenId,
        address indexed seller,
        address indexed buyer,
        uint256 price,
        uint256 royalty,
        uint256 fee
    );

    function setUp() public {
        NocturneRenderer renderer = new NocturneRenderer();
        nft = new NocturneNFT(owner, renderer, 1_000, 5, creator, ROYALTY_BPS);
        market = new NocturneMarket(owner, nft, treasury, FEE_BPS);

        vm.startPrank(alice);
        nft.mint(3); // ids 1, 2, 3
        nft.setApprovalForAll(address(market), true);
        vm.stopPrank();

        vm.deal(bob, 10 ether);
        vm.deal(carol, 10 ether);
    }

    // ----------------------------------------------------------------------
    // Listing
    // ----------------------------------------------------------------------

    function test_List() public {
        vm.prank(alice);
        market.list(1, PRICE);

        (address seller, uint96 price) = market.listings(1);
        assertEq(seller, alice);
        assertEq(price, PRICE);
        assertEq(market.listedCount(), 1);
        assertEq(nft.ownerOf(1), alice); // non-custodial
    }

    function test_List_WithSingleTokenApproval() public {
        vm.startPrank(alice);
        nft.setApprovalForAll(address(market), false);
        nft.approve(address(market), 2);
        market.list(2, PRICE);
        vm.stopPrank();
        assertEq(market.listedCount(), 1);
    }

    function test_RevertWhen_ListNotOwner() public {
        vm.prank(bob);
        vm.expectRevert(NocturneMarket.NotTokenOwner.selector);
        market.list(1, PRICE);
    }

    function test_RevertWhen_ListNotApproved() public {
        vm.startPrank(alice);
        nft.setApprovalForAll(address(market), false);
        vm.expectRevert(NocturneMarket.NotApproved.selector);
        market.list(1, PRICE);
        vm.stopPrank();
    }

    function test_RevertWhen_ListBadPrice() public {
        vm.startPrank(alice);
        vm.expectRevert(NocturneMarket.InvalidPrice.selector);
        market.list(1, 0);
        vm.expectRevert(NocturneMarket.InvalidPrice.selector);
        market.list(1, uint256(type(uint96).max) + 1);
        vm.stopPrank();
    }

    function test_UpdatePrice() public {
        vm.startPrank(alice);
        market.list(1, PRICE);
        market.updatePrice(1, 2 ether);
        vm.stopPrank();
        (, uint96 price) = market.listings(1);
        assertEq(price, 2 ether);
    }

    function test_RevertWhen_UpdatePriceNotSeller() public {
        vm.prank(alice);
        market.list(1, PRICE);
        vm.prank(bob);
        vm.expectRevert(NocturneMarket.NotSeller.selector);
        market.updatePrice(1, 1);
    }

    function test_Cancel() public {
        vm.startPrank(alice);
        market.list(1, PRICE);
        market.cancel(1);
        vm.stopPrank();
        (address seller,) = market.listings(1);
        assertEq(seller, address(0));
        assertEq(market.listedCount(), 0);
    }

    function test_RevertWhen_CancelNotSeller() public {
        vm.prank(alice);
        market.list(1, PRICE);
        vm.prank(bob);
        vm.expectRevert(NocturneMarket.NotSeller.selector);
        market.cancel(1);
    }

    function test_RevertWhen_CancelNotListed() public {
        vm.prank(alice);
        vm.expectRevert(NocturneMarket.NotListed.selector);
        market.cancel(1);
    }

    // ----------------------------------------------------------------------
    // Buying
    // ----------------------------------------------------------------------

    function test_Buy_SplitsPayment() public {
        vm.prank(alice);
        market.list(1, PRICE);

        uint256 aliceBefore = alice.balance;
        vm.expectEmit(true, true, true, true);
        emit Sold(1, alice, bob, PRICE, 0.05 ether, 0.01 ether);
        vm.prank(bob);
        market.buy{value: PRICE}(1);

        assertEq(nft.ownerOf(1), bob);
        assertEq(creator.balance, 0.05 ether); // 5% royalty
        assertEq(treasury.balance, 0.01 ether); // 1% fee
        assertEq(alice.balance - aliceBefore, 0.94 ether);
        assertEq(address(market).balance, 0);
        assertEq(market.listedCount(), 0);
    }

    function test_RevertWhen_WrongPayment() public {
        vm.prank(alice);
        market.list(1, PRICE);

        vm.startPrank(bob);
        vm.expectRevert(abi.encodeWithSelector(NocturneMarket.WrongPayment.selector, PRICE, PRICE - 1));
        market.buy{value: PRICE - 1}(1);
        vm.expectRevert(abi.encodeWithSelector(NocturneMarket.WrongPayment.selector, PRICE, PRICE + 1));
        market.buy{value: PRICE + 1}(1);
        vm.stopPrank();
    }

    function test_RevertWhen_BuyNotListed() public {
        vm.prank(bob);
        vm.expectRevert(NocturneMarket.NotListed.selector);
        market.buy{value: PRICE}(1);
    }

    function test_RevertWhen_BuyTwice() public {
        vm.prank(alice);
        market.list(1, PRICE);
        vm.prank(bob);
        market.buy{value: PRICE}(1);

        vm.prank(carol);
        vm.expectRevert(NocturneMarket.NotListed.selector);
        market.buy{value: PRICE}(1);
    }

    function test_StaleListing_AfterTransfer() public {
        vm.startPrank(alice);
        market.list(1, PRICE);
        nft.transferFrom(alice, carol, 1);
        vm.stopPrank();

        vm.prank(bob);
        vm.expectRevert(NocturneMarket.StaleListing.selector);
        market.buy{value: PRICE}(1);

        (,, bool[] memory valid) = market.getListings(0, 10);
        assertFalse(valid[0]);

        vm.prank(bob); // anyone can clear it
        market.clearStale(1);
        assertEq(market.listedCount(), 0);
    }

    function test_StaleListing_AfterApprovalRevoked() public {
        vm.startPrank(alice);
        market.list(1, PRICE);
        nft.setApprovalForAll(address(market), false);
        vm.stopPrank();

        vm.prank(bob);
        vm.expectRevert(NocturneMarket.StaleListing.selector);
        market.buy{value: PRICE}(1);
    }

    function test_RevertWhen_ClearValidListing() public {
        vm.prank(alice);
        market.list(1, PRICE);
        vm.prank(bob);
        vm.expectRevert(NocturneMarket.ListingStillValid.selector);
        market.clearStale(1);
    }

    function test_SellerRejectingEth_GetsProceedsLater() public {
        PickySeller seller = new PickySeller();
        seller.mint(nft); // id 4
        seller.approveAndList(nft, market, 4, PRICE);

        vm.prank(bob);
        market.buy{value: PRICE}(4); // the sale still goes through

        assertEq(nft.ownerOf(4), bob);
        assertEq(market.proceeds(address(seller)), 0.94 ether);
        assertEq(address(market).balance, 0.94 ether);

        seller.setAcceptEth(true);
        seller.withdraw(market);
        assertEq(address(seller).balance, 0.94 ether);
        assertEq(market.proceeds(address(seller)), 0);
    }

    function test_RevertWhen_NothingToWithdraw() public {
        vm.prank(alice);
        vm.expectRevert(NocturneMarket.NothingToWithdraw.selector);
        market.withdrawProceeds();
    }

    function test_RevertWhen_ReentrantBuy() public {
        vm.startPrank(alice);
        market.list(1, PRICE);
        market.list(2, PRICE);
        vm.stopPrank();

        ReentrantBuyer attacker = new ReentrantBuyer(market);
        vm.deal(address(attacker), 2 ether);
        vm.expectRevert(ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        attacker.buyTwo(1, PRICE, 2, PRICE);
        assertEq(nft.ownerOf(1), alice);
    }

    // ----------------------------------------------------------------------
    // Views
    // ----------------------------------------------------------------------

    function test_GetListings_Pagination() public {
        vm.startPrank(alice);
        market.list(1, 1 ether);
        market.list(2, 2 ether);
        market.list(3, 3 ether);
        vm.stopPrank();

        (uint256[] memory ids, NocturneMarket.Listing[] memory items, bool[] memory valid) = market.getListings(1, 5);
        assertEq(ids.length, 2);
        assertEq(ids[0], 2);
        assertEq(items[1].price, 3 ether);
        assertTrue(valid[0]);

        (ids,,) = market.getListings(5, 5);
        assertEq(ids.length, 0);
    }

    function test_Quote() public view {
        (uint256 royalty, uint256 fee, uint256 sellerAmount) = market.quote(1, PRICE);
        assertEq(royalty, 0.05 ether);
        assertEq(fee, 0.01 ether);
        assertEq(sellerAmount, 0.94 ether);
    }

    // ----------------------------------------------------------------------
    // Admin
    // ----------------------------------------------------------------------

    function test_SetFee() public {
        vm.prank(owner);
        market.setFee(carol, 250);
        assertEq(market.feeRecipient(), carol);
        assertEq(market.feeBps(), 250);
    }

    function test_RevertWhen_FeeTooHigh() public {
        vm.prank(owner);
        vm.expectRevert(NocturneMarket.FeeTooHigh.selector);
        market.setFee(carol, 501);
    }

    function test_RevertWhen_SetFeeNotOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        market.setFee(alice, 0);
    }

    // ----------------------------------------------------------------------
    // Fuzz
    // ----------------------------------------------------------------------

    function testFuzz_PaymentAlwaysAddsUp(uint96 rawPrice) public {
        uint256 price = bound(uint256(rawPrice), 1, 5 ether);
        vm.prank(alice);
        market.list(1, price);

        uint256 aliceBefore = alice.balance;
        vm.prank(bob);
        market.buy{value: price}(1);

        uint256 paid = creator.balance + treasury.balance + (alice.balance - aliceBefore);
        assertEq(paid, price);
        assertEq(address(market).balance, 0);
    }
}
