// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {NocturneRenderer} from "../src/NocturneRenderer.sol";

contract NocturneRendererTest is Test {
    NocturneRenderer internal renderer;

    function setUp() public {
        renderer = new NocturneRenderer();
    }

    function test_TokenURI_Prefix() public view {
        string memory uri = renderer.tokenURI(1, keccak256("seed"));
        assertTrue(_startsWith(uri, "data:application/json;base64,"));
    }

    function test_Svg_IsWellFormed() public view {
        string memory image = renderer.svg(keccak256("seed"));
        assertTrue(_startsWith(image, "<svg xmlns=\"http://www.w3.org/2000/svg\""));
        assertTrue(_endsWith(image, "</svg>"));
    }

    function test_Svg_IsDeterministic() public view {
        bytes32 seed = keccak256("same");
        assertEq(renderer.svg(seed), renderer.svg(seed));
        assertEq(renderer.tokenURI(9, seed), renderer.tokenURI(9, seed));
    }

    function test_DifferentSeedsDifferentArt() public view {
        assertTrue(keccak256(bytes(renderer.svg(keccak256("a")))) != keccak256(bytes(renderer.svg(keccak256("b")))));
    }

    function test_TraitNames() public view {
        assertEq(renderer.paletteName(0), "Midnight");
        assertEq(renderer.paletteName(5), "Nebula");
        assertEq(renderer.moonName(0), "New Moon");
        assertEq(renderer.moonName(4), "Full Moon");
        assertEq(renderer.moonName(7), "Waning Crescent");
        assertEq(renderer.constellationName(0), "The Lantern");
        assertEq(renderer.constellationName(7), "The Wanderer");
        assertEq(renderer.horizonName(2), "Sea");
    }

    /// Public RPCs cap eth_call gas, so reading a token must stay cheap.
    function test_TokenURI_GasIsReasonable() public view {
        uint256 before = gasleft();
        renderer.tokenURI(1, keccak256("gas"));
        assertLt(before - gasleft(), 5_000_000);
    }

    function testFuzz_TraitsInRange(bytes32 seed) public view {
        NocturneRenderer.Traits memory t = renderer.traitsOf(seed);
        assertLt(t.palette, 6);
        assertLt(t.moon, 8);
        assertGe(t.stars, 24);
        assertLe(t.stars, 72);
        assertLt(t.constellation, 8);
        assertLt(t.horizon, 3);
    }

    function testFuzz_EverySeedRenders(bytes32 seed) public view {
        string memory image = renderer.svg(seed);
        assertTrue(_endsWith(image, "</svg>"));
        assertTrue(_startsWith(renderer.tokenURI(1, seed), "data:application/json;base64,"));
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

    function _endsWith(string memory s, string memory suffix) internal pure returns (bool) {
        bytes memory a = bytes(s);
        bytes memory b = bytes(suffix);
        if (a.length < b.length) return false;
        uint256 offset = a.length - b.length;
        for (uint256 i; i < b.length; ++i) {
            if (a[offset + i] != b[i]) return false;
        }
        return true;
    }
}
