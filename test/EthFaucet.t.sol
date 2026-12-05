// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {EthFaucet} from "../src/EthFaucet.sol";

/// Recipient that re-enters the faucet while receiving ETH.
contract ReentrantRecipient {
    EthFaucet internal immutable faucet;

    constructor(EthFaucet faucet_) {
        faucet = faucet_;
    }

    receive() external payable {
        faucet.dripTo(address(this));
    }
}

contract EthFaucetTest is Test {
    EthFaucet internal faucet;

    address internal owner = makeAddr("owner");
    address internal relayer = makeAddr("relayer");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    uint256 internal constant DRIP = 0.0005 ether;
    uint256 internal constant COOLDOWN = 1 days;
    uint256 internal constant FUNDS = 1 ether;

    function setUp() public {
        vm.warp(1_700_000_000);
        faucet = new EthFaucet(DRIP, COOLDOWN, owner);
        vm.prank(owner);
        faucet.setRelayer(relayer, true);
        vm.deal(address(faucet), FUNDS);
    }

    function _drip(address to) internal {
        vm.prank(relayer);
        faucet.dripTo(to);
    }

    function test_RelayerDripsEth() public {
        _drip(alice);
        assertEq(alice.balance, DRIP);
        assertEq(address(faucet).balance, FUNDS - DRIP);
        assertEq(faucet.lastDripAt(alice), block.timestamp);
    }

    function test_RevertWhen_NotRelayer() public {
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(EthFaucet.NotRelayer.selector, bob));
        faucet.dripTo(alice);
    }

    function test_RevertWhen_DuringCooldown() public {
        _drip(alice);
        // Spend the drip so the "already has gas" rule doesn't mask the cooldown.
        vm.deal(alice, 0);

        vm.warp(block.timestamp + COOLDOWN - 1);
        uint256 availableAt = faucet.nextDripAt(alice);
        vm.prank(relayer);
        vm.expectRevert(abi.encodeWithSelector(EthFaucet.CooldownActive.selector, availableAt));
        faucet.dripTo(alice);
    }

    function test_CanDripAgainAfterCooldown() public {
        _drip(alice);
        vm.deal(alice, 0);

        vm.warp(block.timestamp + COOLDOWN);
        _drip(alice);
        assertEq(alice.balance, DRIP);
    }

    function test_RevertWhen_RecipientAlreadyHasGas() public {
        vm.deal(alice, DRIP);
        vm.prank(relayer);
        vm.expectRevert(EthFaucet.AlreadyHasGas.selector);
        faucet.dripTo(alice);
    }

    function test_RevertWhen_Empty() public {
        vm.deal(address(faucet), DRIP - 1);
        vm.prank(relayer);
        vm.expectRevert(EthFaucet.EmptyFaucet.selector);
        faucet.dripTo(alice);
    }

    function test_RevertWhen_RecipientIsZero() public {
        vm.prank(relayer);
        vm.expectRevert(EthFaucet.ZeroAddress.selector);
        faucet.dripTo(address(0));
    }

    function test_ReentrancyIsBlocked() public {
        ReentrantRecipient attacker = new ReentrantRecipient(faucet);
        vm.prank(owner);
        faucet.setRelayer(address(attacker), true); // even as a relayer it cannot re-enter

        vm.prank(relayer);
        vm.expectRevert(EthFaucet.EthTransferFailed.selector);
        faucet.dripTo(address(attacker));
        assertEq(address(faucet).balance, FUNDS);
    }

    function test_PauseBlocksDrips() public {
        vm.prank(owner);
        faucet.pause();
        vm.prank(relayer);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        faucet.dripTo(alice);
    }

    function test_OwnerUpdatesConfigAndWithdraws() public {
        vm.startPrank(owner);
        faucet.setConfig(0.001 ether, 12 hours);
        faucet.withdraw(0.5 ether);
        vm.stopPrank();

        assertEq(faucet.dripAmount(), 0.001 ether);
        assertEq(faucet.cooldown(), 12 hours);
        assertEq(owner.balance, 0.5 ether);
    }

    function test_RevertWhen_NonOwnerWithdraws() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        faucet.withdraw(1);
    }

    function test_AcceptsFunding() public {
        vm.deal(bob, 1 ether);
        vm.prank(bob);
        (bool ok,) = address(faucet).call{value: 0.3 ether}("");
        assertTrue(ok);
        assertEq(address(faucet).balance, FUNDS + 0.3 ether);
    }

    function testFuzz_EachUserGetsOneDripPerCooldown(uint8 users) public {
        uint256 n = bound(users, 1, 40);
        for (uint256 i = 0; i < n; i++) {
            address user = address(uint160(0x20000 + i));
            _drip(user);
            assertEq(user.balance, DRIP);
        }
        assertEq(address(faucet).balance, FUNDS - DRIP * n);
    }
}
