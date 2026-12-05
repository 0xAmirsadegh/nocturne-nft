// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC721Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {NocturneNFT} from "../src/NocturneNFT.sol";
import {NocturneRenderer} from "../src/NocturneRenderer.sol";
import {NocturneStaking} from "../src/NocturneStaking.sol";
import {StardustToken} from "../src/StardustToken.sol";

contract NocturneStakingTest is Test {
    NocturneNFT internal nft;
    StardustToken internal dust;
    NocturneStaking internal staking;

    address internal owner = makeAddr("owner");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    uint256 internal constant RATE = 10 ether; // 10 DUST per NFT per day

    function setUp() public {
        vm.warp(1_700_000_000);
        NocturneRenderer renderer = new NocturneRenderer();
        nft = new NocturneNFT(owner, renderer, 1_000, 5, owner, 500);

        vm.startPrank(owner);
        dust = new StardustToken();
        staking = new NocturneStaking(owner, nft, dust, RATE);
        dust.setMinter(address(staking));
        vm.stopPrank();

        vm.startPrank(alice);
        nft.mint(3); // ids 1, 2, 3
        nft.setApprovalForAll(address(staking), true);
        vm.stopPrank();

        vm.startPrank(bob);
        nft.mint(1); // id 4
        nft.setApprovalForAll(address(staking), true);
        vm.stopPrank();
    }

    function _ids(uint256 a) internal pure returns (uint256[] memory ids) {
        ids = new uint256[](1);
        ids[0] = a;
    }

    function _ids(uint256 a, uint256 b) internal pure returns (uint256[] memory ids) {
        ids = new uint256[](2);
        ids[0] = a;
        ids[1] = b;
    }

    // ----------------------------------------------------------------------
    // Staking
    // ----------------------------------------------------------------------

    function test_Stake() public {
        vm.prank(alice);
        staking.stake(_ids(1, 2));

        assertEq(nft.ownerOf(1), address(staking));
        assertEq(staking.stakerOf(1), alice);
        assertEq(staking.totalStaked(), 2);
        uint256[] memory staked = staking.stakedTokensOf(alice);
        assertEq(staked.length, 2);
        (uint128 count,,) = staking.accounts(alice);
        assertEq(count, 2);
    }

    function test_RevertWhen_StakeWithoutApproval() public {
        vm.startPrank(alice);
        nft.setApprovalForAll(address(staking), false);
        vm.expectRevert(abi.encodeWithSelector(IERC721Errors.ERC721InsufficientApproval.selector, address(staking), 1));
        staking.stake(_ids(1));
        vm.stopPrank();
    }

    function test_RevertWhen_StakeSomeoneElsesToken() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IERC721Errors.ERC721IncorrectOwner.selector, alice, 4, bob));
        staking.stake(_ids(4));
    }

    function test_RevertWhen_EmptyList() public {
        vm.startPrank(alice);
        vm.expectRevert(NocturneStaking.EmptyList.selector);
        staking.stake(new uint256[](0));
        vm.expectRevert(NocturneStaking.EmptyList.selector);
        staking.unstake(new uint256[](0));
        vm.stopPrank();
    }

    // ----------------------------------------------------------------------
    // Rewards
    // ----------------------------------------------------------------------

    function test_RewardsAccruePerSecond() public {
        vm.prank(alice);
        staking.stake(_ids(1));

        vm.warp(block.timestamp + 1 days);
        assertEq(staking.pendingRewards(alice), RATE);

        vm.warp(block.timestamp + 12 hours);
        assertEq(staking.pendingRewards(alice), RATE + RATE / 2);
    }

    function test_RewardsScaleWithCount() public {
        vm.prank(alice);
        staking.stake(_ids(1, 2));
        vm.warp(block.timestamp + 1 days);
        assertEq(staking.pendingRewards(alice), 2 * RATE);
        assertEq(staking.pendingRewards(bob), 0);
    }

    function test_StakingMoreKeepsEarnedRewards() public {
        vm.prank(alice);
        staking.stake(_ids(1));
        vm.warp(block.timestamp + 1 days);

        vm.prank(alice);
        staking.stake(_ids(2)); // 1 day with one NFT, then 1 day with two
        vm.warp(block.timestamp + 1 days);

        assertEq(staking.pendingRewards(alice), 3 * RATE);
    }

    function test_Claim() public {
        vm.prank(alice);
        staking.stake(_ids(1));
        vm.warp(block.timestamp + 2 days);

        vm.prank(alice);
        staking.claim();

        assertEq(dust.balanceOf(alice), 2 * RATE);
        assertEq(staking.pendingRewards(alice), 0);
        assertEq(dust.totalSupply(), 2 * RATE);
    }

    function test_RevertWhen_NothingToClaim() public {
        vm.prank(alice);
        vm.expectRevert(NocturneStaking.NothingToClaim.selector);
        staking.claim();
    }

    // ----------------------------------------------------------------------
    // Unstaking
    // ----------------------------------------------------------------------

    function test_Unstake_KeepsRewards() public {
        vm.prank(alice);
        staking.stake(_ids(1, 2));
        vm.warp(block.timestamp + 1 days);

        vm.prank(alice);
        staking.unstake(_ids(1));
        assertEq(nft.ownerOf(1), alice);
        assertEq(staking.stakerOf(1), address(0));
        assertEq(staking.totalStaked(), 1);

        vm.warp(block.timestamp + 1 days); // only id 2 earns now
        assertEq(staking.pendingRewards(alice), 3 * RATE);

        vm.prank(alice);
        staking.claim();
        assertEq(dust.balanceOf(alice), 3 * RATE);
    }

    function test_RevertWhen_UnstakeNotStaker() public {
        vm.prank(alice);
        staking.stake(_ids(1));
        vm.prank(bob);
        vm.expectRevert(NocturneStaking.NotStaker.selector);
        staking.unstake(_ids(1));
    }

    function test_UnstakeAll_ThenNoMoreRewards() public {
        vm.prank(alice);
        staking.stake(_ids(1));
        vm.warp(block.timestamp + 1 days);
        vm.prank(alice);
        staking.unstake(_ids(1));

        vm.warp(block.timestamp + 10 days);
        assertEq(staking.pendingRewards(alice), RATE);
        assertEq(staking.stakedTokensOf(alice).length, 0);
    }

    // ----------------------------------------------------------------------
    // Rescue
    // ----------------------------------------------------------------------

    function test_Rescue_TokenSentByMistake() public {
        vm.prank(bob);
        nft.transferFrom(bob, address(staking), 4); // not staked, just sent

        vm.prank(owner);
        staking.rescue(4, bob);
        assertEq(nft.ownerOf(4), bob);
    }

    function test_RevertWhen_RescueStakedToken() public {
        vm.prank(alice);
        staking.stake(_ids(1));
        vm.prank(owner);
        vm.expectRevert(NocturneStaking.TokenIsStaked.selector);
        staking.rescue(1, owner);
    }

    function test_RevertWhen_RescueNotOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        staking.rescue(1, alice);
    }

    function test_SafeTransferToStakingIsRejected() public {
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(IERC721Errors.ERC721InvalidReceiver.selector, address(staking)));
        nft.safeTransferFrom(bob, address(staking), 4);
    }

    // ----------------------------------------------------------------------
    // Fuzz
    // ----------------------------------------------------------------------

    function testFuzz_RewardFormula(uint32 elapsed, uint8 rawCount) public {
        uint256 count = bound(uint256(rawCount), 1, 3);
        uint256[] memory ids = new uint256[](count);
        for (uint256 i; i < count; ++i) {
            ids[i] = i + 1;
        }
        vm.prank(alice);
        staking.stake(ids);

        vm.warp(block.timestamp + elapsed);
        assertEq(staking.pendingRewards(alice), (count * RATE * elapsed) / 1 days);

        if (staking.pendingRewards(alice) > 0) {
            vm.prank(alice);
            staking.claim();
            assertEq(dust.balanceOf(alice), (count * RATE * elapsed) / 1 days);
        }
    }
}
