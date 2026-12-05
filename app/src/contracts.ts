import { parseAbi } from "viem";

export const CHAIN_ID = 84532; // Base Sepolia
export const EXPLORER = "https://sepolia.basescan.org";
export const REPO_URL = "https://github.com/0xAmirsadegh/nocturne-nft";

/** Base Sepolia deployment (see the README's Deployments table). */
export const ADDRESSES = {
  renderer: "0x3FdD9c5fB1Fb51e09d782cd4C28231d2ff4f9826",
  nft: "0x63eb590D9fcbeb5Cf5dD89044d7805D0E8480d95",
  market: "0x7cE8433404764a710Ef278fD348878dAF034d051",
  dust: "0x45d9361A4AaCA0CD72D45782Bd438A4db5dC8313",
  staking: "0xe4CB07Ad83DA353c53d6abD43C3f2CE680795aBB",
  faucet: "0xde586CD2613846132F2F6396DC8514B118f079FC",
} as const;

export const nftAbi = parseAbi([
  "function totalMinted() view returns (uint256)",
  "function maxSupply() view returns (uint256)",
  "function maxPerWallet() view returns (uint256)",
  "function mintOpen() view returns (bool)",
  "function mintsLeft(address account) view returns (uint256)",
  "function seedOf(uint256 tokenId) view returns (bytes32)",
  "function ownerOf(uint256 tokenId) view returns (address)",
  "function tokensOfOwner(address account) view returns (uint256[])",
  "function isApprovedForAll(address owner, address operator) view returns (bool)",
  "function royaltyInfo(uint256 tokenId, uint256 salePrice) view returns (address, uint256)",
  "function mint(uint256 quantity)",
  "function setApprovalForAll(address operator, bool approved)",
]);

export const rendererAbi = parseAbi([
  "function svg(bytes32 seed) pure returns (string)",
  "struct Traits { uint256 palette; uint256 moon; uint256 stars; uint256 constellation; uint256 horizon; bool shootingStar; }",
  "function traitsOf(bytes32 seed) pure returns (Traits)",
]);

export const marketAbi = parseAbi([
  "struct Listing { address seller; uint96 price; }",
  "function listedCount() view returns (uint256)",
  "function getListings(uint256 offset, uint256 limit) view returns (uint256[] tokenIds, Listing[] items, bool[] valid)",
  "function feeBps() view returns (uint16)",
  "function list(uint256 tokenId, uint256 price)",
  "function cancel(uint256 tokenId)",
  "function buy(uint256 tokenId) payable",
]);

export const stakingAbi = parseAbi([
  "function totalStaked() view returns (uint256)",
  "function rewardPerDay() view returns (uint256)",
  "function accounts(address owner) view returns (uint128 staked, uint64 lastUpdate, uint256 accrued)",
  "function stakedTokensOf(address owner) view returns (uint256[])",
  "function stake(uint256[] tokenIds)",
  "function unstake(uint256[] tokenIds)",
  "function claim()",
]);

export const dustAbi = parseAbi(["function balanceOf(address account) view returns (uint256)"]);

export const faucetAbi = parseAbi([
  "function dripAmount() view returns (uint256)",
  "function cooldown() view returns (uint256)",
  "function nextDripAt(address account) view returns (uint256)",
  "function dripTo(address recipient)",
]);

export const nft = { address: ADDRESSES.nft, abi: nftAbi } as const;
export const renderer = { address: ADDRESSES.renderer, abi: rendererAbi } as const;
export const market = { address: ADDRESSES.market, abi: marketAbi } as const;
export const staking = { address: ADDRESSES.staking, abi: stakingAbi } as const;
export const dust = { address: ADDRESSES.dust, abi: dustAbi } as const;
export const faucet = { address: ADDRESSES.faucet, abi: faucetAbi } as const;

export const DEPLOYED = (ADDRESSES.nft as string) !== "0x0000000000000000000000000000000000000000";

/** Mirrors NocturneRenderer's trait names. */
export const TRAITS = {
  palette: ["Midnight", "Aurora", "Dusk", "Polar", "Ember", "Nebula"],
  moon: [
    "New Moon",
    "Waxing Crescent",
    "First Quarter",
    "Waxing Gibbous",
    "Full Moon",
    "Waning Gibbous",
    "Last Quarter",
    "Waning Crescent",
  ],
  constellation: ["The Lantern", "The Heron", "The Key", "The Sail", "The Fox", "The Crown", "The Bridge", "The Wanderer"],
  horizon: ["Peaks", "Hills", "Sea"],
};
