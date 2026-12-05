// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {StardustToken} from "../src/StardustToken.sol";

contract StardustTokenTest is Test {
    StardustToken internal dust;

    address internal deployer = makeAddr("deployer");
    address internal minter = makeAddr("minter");
    address internal alice = makeAddr("alice");

    function setUp() public {
        vm.prank(deployer);
        dust = new StardustToken();
    }

    function test_Metadata() public view {
        assertEq(dust.name(), "Stardust");
        assertEq(dust.symbol(), "DUST");
        assertEq(dust.totalSupply(), 0);
        assertEq(dust.minter(), address(0));
    }

    function test_SetMinterOnce() public {
        vm.prank(deployer);
        dust.setMinter(minter);
        assertEq(dust.minter(), minter);

        vm.prank(deployer);
        vm.expectRevert(StardustToken.MinterAlreadySet.selector);
        dust.setMinter(alice);
    }

    function test_RevertWhen_SetMinterNotDeployer() public {
        vm.prank(alice);
        vm.expectRevert(StardustToken.NotDeployer.selector);
        dust.setMinter(alice);
    }

    function test_RevertWhen_SetMinterZero() public {
        vm.prank(deployer);
        vm.expectRevert(StardustToken.ZeroAddress.selector);
        dust.setMinter(address(0));
    }

    function test_OnlyMinterMints() public {
        vm.prank(deployer);
        dust.setMinter(minter);

        vm.prank(minter);
        dust.mint(alice, 5 ether);
        assertEq(dust.balanceOf(alice), 5 ether);

        vm.prank(deployer);
        vm.expectRevert(StardustToken.NotMinter.selector);
        dust.mint(deployer, 1);
    }
}
