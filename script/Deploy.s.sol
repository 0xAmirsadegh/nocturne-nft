// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {NocturneRenderer} from "../src/NocturneRenderer.sol";
import {NocturneNFT} from "../src/NocturneNFT.sol";
import {NocturneMarket} from "../src/NocturneMarket.sol";
import {StardustToken} from "../src/StardustToken.sol";
import {NocturneStaking} from "../src/NocturneStaking.sol";
import {EthFaucet} from "../src/EthFaucet.sol";

/// @notice Deploys the Nocturne collection, marketplace, staking and gas faucet for the live demo.
/// @dev Required env: RELAYER_ADDRESS (backend wallet that pays visitors' gas).
///      Optional env (defaults in brackets): FAUCET_ETH [0.12 ether], SEED_DEMO [true].
///      With SEED_DEMO the deployer mints a small reserve, lists six pieces and stakes two, so the
///      marketplace and staking pages are never empty.
contract Deploy is Script {
    uint256 internal constant MAX_SUPPLY = 10_000;
    uint256 internal constant PER_WALLET = 5;
    uint96 internal constant ROYALTY_BPS = 500; // 5% to the creator
    uint16 internal constant FEE_BPS = 100; // 1% market fee
    uint256 internal constant DUST_PER_DAY = 10 ether;

    NocturneRenderer public renderer;
    NocturneNFT public nft;
    NocturneMarket public market;
    StardustToken public dust;
    NocturneStaking public staking;
    EthFaucet public faucet;

    function run() external {
        address deployer = msg.sender;
        address relayer = vm.envAddress("RELAYER_ADDRESS");
        uint256 faucetEth = vm.envOr("FAUCET_ETH", uint256(0.12 ether));
        bool seed = vm.envOr("SEED_DEMO", true);

        vm.startBroadcast();

        renderer = new NocturneRenderer();
        nft = new NocturneNFT(deployer, renderer, MAX_SUPPLY, PER_WALLET, deployer, ROYALTY_BPS);
        market = new NocturneMarket(deployer, nft, deployer, FEE_BPS);
        dust = new StardustToken();
        staking = new NocturneStaking(deployer, nft, dust, DUST_PER_DAY);
        dust.setMinter(address(staking));

        faucet = new EthFaucet(0.0005 ether, 1 days, deployer);
        faucet.setRelayer(relayer, true);
        (bool funded,) = address(faucet).call{value: faucetEth}("");
        require(funded, "faucet funding failed");

        if (seed) _seedDemo();

        vm.stopBroadcast();

        console2.log("NocturneRenderer:", address(renderer));
        console2.log("NocturneNFT     :", address(nft));
        console2.log("NocturneMarket  :", address(market));
        console2.log("StardustToken   :", address(dust));
        console2.log("NocturneStaking :", address(staking));
        console2.log("EthFaucet       :", address(faucet));
    }

    /// @dev Ids 1-8 go to the deployer: 1-6 are listed between 0.0001 and 0.0003 ETH, 7-8 are staked.
    function _seedDemo() internal {
        nft.reserveMint(msg.sender, 8);

        nft.setApprovalForAll(address(market), true);
        for (uint256 id = 1; id <= 6; ++id) {
            market.list(id, 0.0001 ether + ((id - 1) % 3) * 0.0001 ether);
        }

        nft.setApprovalForAll(address(staking), true);
        uint256[] memory ids = new uint256[](2);
        ids[0] = 7;
        ids[1] = 8;
        staking.stake(ids);
    }
}
