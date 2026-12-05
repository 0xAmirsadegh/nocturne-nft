// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {IERC721Enumerable} from "@openzeppelin/contracts/token/ERC721/extensions/IERC721Enumerable.sol";
import {IERC2981} from "@openzeppelin/contracts/interfaces/IERC2981.sol";
import {IERC721Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {NocturneNFT} from "../src/NocturneNFT.sol";
import {NocturneRenderer} from "../src/NocturneRenderer.sol";

/// Minter contract that tries to mint again from inside the ERC-721 receive hook.
contract ReentrantMinter {
    NocturneNFT internal immutable nft;
    bool internal entered;

    constructor(NocturneNFT nft_) {
        nft = nft_;
    }

    function start(uint256 quantity) external {
        nft.mint(quantity);
    }

    function onERC721Received(address, address, uint256, bytes calldata) external returns (bytes4) {
        if (!entered) {
            entered = true;
            nft.mint(2);
        }
        return this.onERC721Received.selector;
    }
}

contract NocturneNFTTest is Test {
    NocturneRenderer internal renderer;
    NocturneNFT internal nft;

    address internal owner = makeAddr("owner");
    address internal creator = makeAddr("creator");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    uint256 internal constant MAX_SUPPLY = 100;
    uint256 internal constant PER_WALLET = 5;
    uint96 internal constant ROYALTY_BPS = 500;

    event Minted(address indexed to, uint256 indexed tokenId, bytes32 seed);

    function setUp() public {
        vm.warp(1_700_000_000);
        vm.roll(100);
        renderer = new NocturneRenderer();
        nft = new NocturneNFT(owner, renderer, MAX_SUPPLY, PER_WALLET, creator, ROYALTY_BPS);
    }

    // ----------------------------------------------------------------------
    // Deployment
    // ----------------------------------------------------------------------

    function test_Deployment() public view {
        assertEq(nft.name(), "Nocturne");
        assertEq(nft.symbol(), "NOCT");
        assertEq(nft.owner(), owner);
        assertEq(address(nft.renderer()), address(renderer));
        assertEq(nft.maxSupply(), MAX_SUPPLY);
        assertEq(nft.maxPerWallet(), PER_WALLET);
        assertTrue(nft.mintOpen());
        assertEq(nft.totalMinted(), 0);
    }

    function test_RevertWhen_InvalidConfig() public {
        vm.expectRevert(NocturneNFT.InvalidConfig.selector);
        new NocturneNFT(owner, NocturneRenderer(address(0)), MAX_SUPPLY, PER_WALLET, creator, ROYALTY_BPS);

        vm.expectRevert(NocturneNFT.InvalidConfig.selector);
        new NocturneNFT(owner, renderer, 0, PER_WALLET, creator, ROYALTY_BPS);

        vm.expectRevert(NocturneNFT.RoyaltyTooHigh.selector);
        new NocturneNFT(owner, renderer, MAX_SUPPLY, PER_WALLET, creator, 1_001);
    }

    function test_SupportsInterfaces() public view {
        assertTrue(nft.supportsInterface(type(IERC721).interfaceId));
        assertTrue(nft.supportsInterface(type(IERC721Enumerable).interfaceId));
        assertTrue(nft.supportsInterface(type(IERC2981).interfaceId));
    }

    // ----------------------------------------------------------------------
    // Minting
    // ----------------------------------------------------------------------

    function test_Mint() public {
        vm.prank(alice);
        nft.mint(3);

        assertEq(nft.balanceOf(alice), 3);
        assertEq(nft.ownerOf(1), alice);
        assertEq(nft.ownerOf(3), alice);
        assertEq(nft.totalMinted(), 3);
        assertEq(nft.totalSupply(), 3);
        assertEq(nft.mintedBy(alice), 3);
        assertEq(nft.mintsLeft(alice), 2);
    }

    function test_Mint_EmitsSeed() public {
        bytes32 expected = keccak256(abi.encode(uint256(1), alice, block.prevrandao, blockhash(block.number - 1)));
        vm.expectEmit(true, true, false, true);
        emit Minted(alice, 1, expected);
        vm.prank(alice);
        nft.mint(1);
        assertEq(nft.seedOf(1), expected);
    }

    function test_Mint_SeedsDiffer() public {
        vm.prank(alice);
        nft.mint(2);
        assertTrue(nft.seedOf(1) != nft.seedOf(2));
        assertTrue(nft.seedOf(1) != bytes32(0));
    }

    function test_RevertWhen_ZeroQuantity() public {
        vm.prank(alice);
        vm.expectRevert(NocturneNFT.InvalidQuantity.selector);
        nft.mint(0);
    }

    function test_RevertWhen_WalletLimit() public {
        vm.startPrank(alice);
        nft.mint(4);
        vm.expectRevert(NocturneNFT.WalletLimitReached.selector);
        nft.mint(2);
        nft.mint(1); // exactly at the limit is fine
        vm.expectRevert(NocturneNFT.WalletLimitReached.selector);
        nft.mint(1);
        vm.stopPrank();
        assertEq(nft.mintsLeft(alice), 0);
    }

    function test_WalletLimitFollowsMinterNotHolder() public {
        vm.startPrank(alice);
        nft.mint(5);
        nft.transferFrom(alice, bob, 1);
        vm.expectRevert(NocturneNFT.WalletLimitReached.selector);
        nft.mint(1);
        vm.stopPrank();
    }

    function test_RevertWhen_MintClosed() public {
        vm.prank(owner);
        nft.setMintOpen(false);

        vm.prank(alice);
        vm.expectRevert(NocturneNFT.MintClosed.selector);
        nft.mint(1);

        vm.prank(owner);
        nft.setMintOpen(true);
        vm.prank(alice);
        nft.mint(1);
        assertEq(nft.balanceOf(alice), 1);
    }

    function test_RevertWhen_SoldOut() public {
        NocturneNFT small = new NocturneNFT(owner, renderer, 3, PER_WALLET, creator, ROYALTY_BPS);
        vm.prank(alice);
        small.mint(2);

        vm.prank(bob);
        vm.expectRevert(NocturneNFT.SoldOut.selector);
        small.mint(2);

        vm.prank(bob);
        small.mint(1);
        assertEq(small.totalMinted(), 3);
        assertEq(small.mintsLeft(alice), 0);
    }

    function test_ReentrantMintCannotExceedSupply() public {
        NocturneNFT small = new NocturneNFT(owner, renderer, 3, PER_WALLET, creator, ROYALTY_BPS);
        ReentrantMinter attacker = new ReentrantMinter(small);

        // 2 + 2 re-entrant would make 4 tokens out of 3: the inner mint must fail and undo everything.
        vm.expectRevert(NocturneNFT.SoldOut.selector);
        attacker.start(2);
        assertEq(small.totalMinted(), 0);
    }

    function test_ReserveMint() public {
        vm.prank(owner);
        nft.reserveMint(bob, 20);
        assertEq(nft.balanceOf(bob), 20);
        assertEq(nft.mintedBy(bob), 0); // reserve doesn't use up the public allowance
    }

    function test_RevertWhen_ReserveMintNotOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        nft.reserveMint(alice, 1);
    }

    function test_RevertWhen_ReserveMintBeyondSupply() public {
        vm.prank(owner);
        vm.expectRevert(NocturneNFT.SoldOut.selector);
        nft.reserveMint(bob, MAX_SUPPLY + 1);
    }

    function test_RevertWhen_SetMintOpenNotOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        nft.setMintOpen(false);
    }

    // ----------------------------------------------------------------------
    // Metadata
    // ----------------------------------------------------------------------

    function test_TokenURI_IsOnChainJson() public {
        vm.prank(alice);
        nft.mint(1);
        string memory uri = nft.tokenURI(1);
        assertTrue(_startsWith(uri, "data:application/json;base64,"));
        assertEq(uri, renderer.tokenURI(1, nft.seedOf(1)));
    }

    function test_RevertWhen_TokenURIForMissingToken() public {
        vm.expectRevert(abi.encodeWithSelector(IERC721Errors.ERC721NonexistentToken.selector, 7));
        nft.tokenURI(7);
    }

    function test_TokensOfOwner() public {
        vm.prank(alice);
        nft.mint(2);
        vm.prank(bob);
        nft.mint(1);
        vm.prank(alice);
        nft.mint(1);

        uint256[] memory ids = nft.tokensOfOwner(alice);
        assertEq(ids.length, 3);
        assertEq(ids[0], 1);
        assertEq(ids[1], 2);
        assertEq(ids[2], 4);
        assertEq(nft.tokensOfOwner(owner).length, 0);
    }

    // ----------------------------------------------------------------------
    // Royalties
    // ----------------------------------------------------------------------

    function test_RoyaltyInfo() public {
        vm.prank(alice);
        nft.mint(1);
        (address receiver, uint256 amount) = nft.royaltyInfo(1, 1 ether);
        assertEq(receiver, creator);
        assertEq(amount, 0.05 ether);
    }

    function test_SetRoyalty() public {
        vm.prank(owner);
        nft.setRoyalty(bob, 250);
        (address receiver, uint256 amount) = nft.royaltyInfo(1, 1 ether);
        assertEq(receiver, bob);
        assertEq(amount, 0.025 ether);
    }

    function test_RevertWhen_RoyaltyTooHigh() public {
        vm.prank(owner);
        vm.expectRevert(NocturneNFT.RoyaltyTooHigh.selector);
        nft.setRoyalty(bob, 1_001);
    }

    function test_RevertWhen_SetRoyaltyNotOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        nft.setRoyalty(alice, 100);
    }

    // ----------------------------------------------------------------------
    // Fuzz
    // ----------------------------------------------------------------------

    function testFuzz_MintNeverExceedsLimits(uint8 a, uint8 b) public {
        uint256 qa = bound(a, 1, PER_WALLET);
        uint256 qb = bound(b, 1, PER_WALLET);
        vm.prank(alice);
        nft.mint(qa);
        vm.prank(bob);
        nft.mint(qb);

        assertEq(nft.totalMinted(), qa + qb);
        assertEq(nft.balanceOf(alice) + nft.balanceOf(bob), qa + qb);
        assertLe(nft.mintedBy(alice), PER_WALLET);
        assertEq(nft.mintsLeft(alice), PER_WALLET - qa);
    }

    function _startsWith(string memory s, string memory prefix) internal pure returns (bool) {
        bytes memory a = bytes(s);
        bytes memory b = bytes(prefix);
        if (a.length < b.length) return false;
        for (uint256 i; i < b.length; ++i) {
            if (a[i] != b[i]) return false;
        }
        return true;
    }
}
