// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Base64} from "@openzeppelin/contracts/utils/Base64.sol";
import {Strings} from "@openzeppelin/contracts/utils/Strings.sol";

/// @title NocturneRenderer
/// @notice Draws every Nocturne token as an SVG night sky, fully on-chain. Nothing is stored off-chain: the
///         artwork and metadata are rebuilt from the token's seed each time `tokenURI` is read.
/// @dev Kept separate from the NFT contract so the ERC-721 logic stays small and readable. All functions are
///      `pure`: the same seed always gives the same picture.
contract NocturneRenderer {
    using Strings for uint256;

    uint256 private constant SIZE = 600;
    uint256 private constant HORIZON = 470;

    struct Traits {
        uint256 palette;
        uint256 moon;
        uint256 stars;
        uint256 constellation;
        uint256 horizon;
        bool shootingStar;
    }

    struct Moon {
        uint256 x;
        uint256 y;
        uint256 r;
    }

    struct Colors {
        string skyTop;
        string skyBottom;
        string star;
        string moon;
        string land;
    }

    // ----------------------------------------------------------------------
    // Public API
    // ----------------------------------------------------------------------

    /// @notice ERC-721 metadata JSON for `tokenId`, as a base64 data URI.
    function tokenURI(uint256 tokenId, bytes32 seed) external pure returns (string memory) {
        string memory json = string.concat(
            '{"name":"Nocturne #',
            tokenId.toString(),
            '","description":"A night sky drawn entirely on-chain. No IPFS, no servers: the contract paints it from the token seed every time it is read.","image":"data:image/svg+xml;base64,',
            Base64.encode(bytes(svg(seed))),
            '","attributes":',
            _attributes(traitsOf(seed)),
            "}"
        );
        return string.concat("data:application/json;base64,", Base64.encode(bytes(json)));
    }

    /// @notice The traits a seed produces.
    function traitsOf(bytes32 seed) public pure returns (Traits memory t) {
        t.palette = _rand(seed, "palette") % 6;
        t.moon = _rand(seed, "moon") % 8;
        t.stars = 24 + (_rand(seed, "stars") % 49);
        t.constellation = _rand(seed, "constellation") % 8;
        t.horizon = _rand(seed, "horizon") % 3;
        t.shootingStar = _rand(seed, "shooting") % 10 == 0;
    }

    /// @notice The raw SVG for a seed.
    function svg(bytes32 seed) public pure returns (string memory) {
        Traits memory t = traitsOf(seed);
        Colors memory c = _colors(t.palette);
        Moon memory m = _moonPosition(seed);

        string memory comet;
        if (t.shootingStar) comet = _shootingStar(seed);
        string memory land = t.horizon == 2 ? _sea(c, m) : _ridge(seed, t.horizon, c.land);

        string memory back = string.concat(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 600" width="600" height="600">',
            _defs(c, t.moon, m),
            '<rect width="600" height="600" fill="url(#sky)"/>',
            _stars(seed, t.stars, c.star)
        );
        return string.concat(back, _constellation(seed, c.star), _moon(t.moon, c.moon, m), comet, land, "</svg>");
    }

    // ----------------------------------------------------------------------
    // Trait names
    // ----------------------------------------------------------------------

    function paletteName(uint256 i) public pure returns (string memory) {
        if (i == 0) return "Midnight";
        if (i == 1) return "Aurora";
        if (i == 2) return "Dusk";
        if (i == 3) return "Polar";
        if (i == 4) return "Ember";
        return "Nebula";
    }

    function moonName(uint256 i) public pure returns (string memory) {
        if (i == 0) return "New Moon";
        if (i == 1) return "Waxing Crescent";
        if (i == 2) return "First Quarter";
        if (i == 3) return "Waxing Gibbous";
        if (i == 4) return "Full Moon";
        if (i == 5) return "Waning Gibbous";
        if (i == 6) return "Last Quarter";
        return "Waning Crescent";
    }

    function constellationName(uint256 i) public pure returns (string memory) {
        if (i == 0) return "The Lantern";
        if (i == 1) return "The Heron";
        if (i == 2) return "The Key";
        if (i == 3) return "The Sail";
        if (i == 4) return "The Fox";
        if (i == 5) return "The Crown";
        if (i == 6) return "The Bridge";
        return "The Wanderer";
    }

    function horizonName(uint256 i) public pure returns (string memory) {
        if (i == 0) return "Peaks";
        if (i == 1) return "Hills";
        return "Sea";
    }

    // ----------------------------------------------------------------------
    // Drawing
    // ----------------------------------------------------------------------

    function _moonPosition(bytes32 seed) private pure returns (Moon memory m) {
        uint256 r = _rand(seed, "moonpos");
        m.x = 120 + (r % 360);
        m.y = 90 + ((r >> 32) % 120);
        m.r = 34 + ((r >> 64) % 22);
    }

    function _defs(Colors memory c, uint256 phase, Moon memory m) private pure returns (string memory) {
        // The moon's shadow is a dark disc slid sideways: waxing phases light the right side, waning the left.
        uint256 shadowX = m.x;
        if (phase == 1) shadowX = m.x - (m.r * 11) / 20;
        else if (phase == 2) shadowX = m.x - m.r;
        else if (phase == 3) shadowX = m.x - (m.r * 3) / 2;
        else if (phase == 5) shadowX = m.x + (m.r * 3) / 2;
        else if (phase == 6) shadowX = m.x + m.r;
        else if (phase == 7) shadowX = m.x + (m.r * 11) / 20;

        string memory sky = string.concat(
            '<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="',
            c.skyTop,
            '"/><stop offset="1" stop-color="',
            c.skyBottom,
            '"/></linearGradient>'
        );
        string memory glow = string.concat(
            '<radialGradient id="glow"><stop offset="0" stop-color="',
            c.moon,
            '" stop-opacity="0.35"/><stop offset="1" stop-color="',
            c.moon,
            '" stop-opacity="0"/></radialGradient>'
        );
        string memory mask = string.concat(
            '<mask id="phase"><rect width="600" height="600" fill="#fff"/>',
            _circleOpen(shadowX, m.y, m.r),
            ' fill="#000"/></mask></defs>'
        );
        return string.concat(sky, glow, mask);
    }

    function _stars(bytes32 seed, uint256 count, string memory color) private pure returns (string memory out) {
        out = string.concat('<g fill="', color, '">');
        for (uint256 i; i < count; ++i) {
            out = string.concat(out, _star(uint256(keccak256(abi.encode(seed, "star", i)))));
        }
        out = string.concat(out, "</g>");
    }

    function _star(uint256 r) private pure returns (string memory) {
        string memory head =
            string.concat('<circle cx="', (r % SIZE).toString(), '" cy="', ((r >> 16) % HORIZON).toString(), '" r="');
        // radius 0.6 - 2.1, opacity 0.4 - 0.9
        return string.concat(
            head, _decimal(6 + ((r >> 32) % 16)), '" fill-opacity="0.', (4 + ((r >> 48) % 6)).toString(), '"/>'
        );
    }

    function _constellation(bytes32 seed, string memory color) private pure returns (string memory) {
        uint256 points = 4 + (_rand(seed, "points") % 4);
        string memory line;
        string memory dots;
        for (uint256 i; i < points; ++i) {
            (string memory point, string memory dot) = _vertex(seed, i);
            line = i == 0 ? point : string.concat(line, " ", point);
            dots = string.concat(dots, dot);
        }
        string memory open = string.concat('<g stroke="', color, '" fill="', color, '">');
        return string.concat(
            open, '<polyline points="', line, '" fill="none" stroke-width="1.2" stroke-opacity="0.45"/>', dots, "</g>"
        );
    }

    function _vertex(bytes32 seed, uint256 i) private pure returns (string memory point, string memory dot) {
        uint256 r = uint256(keccak256(abi.encode(seed, "vertex", i)));
        uint256 x = 60 + (r % 480);
        uint256 y = 60 + ((r >> 16) % 320);
        point = string.concat(x.toString(), ",", y.toString());
        dot = string.concat(_circleOpen(x, y, 3), "/>");
    }

    function _moon(uint256 phase, string memory color, Moon memory m) private pure returns (string memory) {
        string memory ring =
            string.concat(_circleOpen(m.x, m.y, m.r), ' fill="none" stroke="', color, '" stroke-opacity="0.3"/>');
        if (phase == 0) return ring; // new moon: only the outline shows

        string memory glow = string.concat(_circleOpen(m.x, m.y, (m.r * 22) / 10), ' fill="url(#glow)"/>');
        // A full moon needs no shadow; every other phase is cut by the mask.
        string memory ending = '" mask="url(#phase)"/>';
        if (phase == 4) ending = '"/>';
        string memory disc = string.concat(_circleOpen(m.x, m.y, m.r), ' fill="', color, ending);
        return string.concat(glow, ring, disc);
    }

    function _shootingStar(bytes32 seed) private pure returns (string memory) {
        uint256 r = _rand(seed, "comet");
        string memory coords = _segment(60 + (r % 300), 60 + ((r >> 16) % 150));
        return string.concat(
            '<linearGradient id="trail" gradientUnits="userSpaceOnUse" ',
            coords,
            '><stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#fff"/></linearGradient><line ',
            coords,
            ' stroke="url(#trail)" stroke-width="2" stroke-linecap="round"/>'
        );
    }

    /// @dev Peaks rise higher and sharper than hills.
    function _ridge(bytes32 seed, uint256 kind, string memory land) private pure returns (string memory) {
        uint256 base = 495;
        uint256 range = 45;
        if (kind == 0) (base, range) = (440, 110);
        string memory path = "M0 600";
        for (uint256 i; i <= 8; ++i) {
            uint256 y = base + (uint256(keccak256(abi.encode(seed, "ridge", i))) % range);
            path = string.concat(path, " L", (i * 75).toString(), " ", y.toString());
        }
        return string.concat('<path d="', path, ' L600 600 Z" fill="', land, '"/>');
    }

    /// @dev A flat horizon with the moon's reflection on the water.
    function _sea(Colors memory c, Moon memory m) private pure returns (string memory) {
        string memory x = (m.x - m.r).toString();
        string memory w = (m.r * 2).toString();
        string memory reflection = string.concat(_bar(x, "522", w), _bar(x, "540", w), _bar(x, "560", w));
        return string.concat(
            '<rect y="505" width="600" height="95" fill="',
            c.land,
            '"/><g fill="',
            c.moon,
            '" fill-opacity="0.45">',
            reflection,
            "</g>"
        );
    }

    // ----------------------------------------------------------------------
    // Helpers
    // ----------------------------------------------------------------------

    function _attributes(Traits memory t) private pure returns (string memory) {
        string memory a = string.concat(
            '[{"trait_type":"Palette","value":"',
            paletteName(t.palette),
            '"},{"trait_type":"Moon","value":"',
            moonName(t.moon),
            '"},'
        );
        string memory b = string.concat(
            '{"trait_type":"Stars","value":',
            t.stars.toString(),
            '},{"trait_type":"Constellation","value":"',
            constellationName(t.constellation),
            '"},'
        );
        string memory shooting = "No";
        if (t.shootingStar) shooting = "Yes";
        string memory c = string.concat(
            '{"trait_type":"Horizon","value":"',
            horizonName(t.horizon),
            '"},{"trait_type":"Shooting Star","value":"',
            shooting,
            '"}]'
        );
        return string.concat(a, b, c);
    }

    /// @dev `<circle cx=".." cy=".." r=".."` without the closing, so callers can add attributes.
    function _circleOpen(uint256 x, uint256 y, uint256 r) private pure returns (string memory) {
        return string.concat('<circle cx="', x.toString(), '" cy="', y.toString(), '" r="', r.toString(), '"');
    }

    function _segment(uint256 x1, uint256 y1) private pure returns (string memory) {
        return string.concat(
            'x1="',
            x1.toString(),
            '" y1="',
            y1.toString(),
            '" x2="',
            (x1 + 140).toString(),
            '" y2="',
            (y1 + 60).toString(),
            '"'
        );
    }

    function _bar(string memory x, string memory y, string memory w) private pure returns (string memory) {
        return string.concat('<rect x="', x, '" y="', y, '" width="', w, '" height="2"/>');
    }

    function _colors(uint256 palette) private pure returns (Colors memory) {
        if (palette == 0) return Colors("#0B1026", "#1B2A5A", "#E8ECFF", "#F4E3B5", "#070A18");
        if (palette == 1) return Colors("#04161A", "#0E3B3A", "#E6FFF8", "#C9F7E4", "#021012");
        if (palette == 2) return Colors("#1A0F2E", "#6B3B5E", "#FFE9F0", "#FFD6A5", "#120A1F");
        if (palette == 3) return Colors("#0A1A2F", "#3E6A8C", "#FFFFFF", "#F1F7FF", "#06111F");
        if (palette == 4) return Colors("#1C0B0B", "#5A1F14", "#FFE8D6", "#FFB86B", "#100505");
        return Colors("#0E0A24", "#3B1F6B", "#F3E8FF", "#E9D5FF", "#080517");
    }

    function _rand(bytes32 seed, string memory salt) private pure returns (uint256) {
        return uint256(keccak256(abi.encodePacked(seed, salt)));
    }

    /// @dev 14 -> "1.4"
    function _decimal(uint256 tenths) private pure returns (string memory) {
        return string.concat((tenths / 10).toString(), ".", (tenths % 10).toString());
    }
}
