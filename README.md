# Nocturne

**A fully on-chain generative NFT collection with a royalty-aware marketplace and NFT staking, plus a live dApp anyone can try with an empty wallet.**

![CI](https://github.com/0xAmirsadegh/nocturne-nft/actions/workflows/test.yml/badge.svg)
![Solidity](https://img.shields.io/badge/Solidity-0.8.28-363636)
![License](https://img.shields.io/badge/license-MIT-green)

**Live demo: [nocturne-nft.netlify.app](https://nocturne-nft.netlify.app)**. Connect any browser wallet, get free test ETH (we pay the fee), mint a sky, trade it and stake it. Short version for non-developers: [CASE_STUDY.md](CASE_STUDY.md).

> Demo project. Nocturne is a fictional collection deployed on Base Sepolia testnet for demonstration only. Not audited; do not use with real funds without an independent security review.

<p align="center">
  <img src="docs/art/nocturne-1.svg" width="24%" alt="Nocturne #1: Polar palette, waxing gibbous moon, hills" />
  <img src="docs/art/nocturne-3.svg" width="24%" alt="Nocturne #3: Dusk palette, waning crescent, sea with the moon's reflection" />
  <img src="docs/art/nocturne-6.svg" width="24%" alt="Nocturne #6: Ember palette, waning crescent, hills" />
  <img src="docs/art/nocturne-9.svg" width="24%" alt="Nocturne #9: Aurora palette, waxing crescent, peaks" />
</p>
<p align="center"><sub>Real tokens, read straight from the contract with <a href="script/export-art.sh"><code>script/export-art.sh</code></a>.</sub></p>

---

## What it does

| Contract | Purpose | Key features |
|---|---|---|
| [`NocturneNFT`](src/NocturneNFT.sol) | The collection (NOCT) | ERC-721 + Enumerable · free mint with supply cap and per-wallet limit · random seed per token · ERC-2981 royalties (capped at 10%) · team reserve |
| [`NocturneRenderer`](src/NocturneRenderer.sol) | On-chain artwork | Turns each seed into an SVG night sky and JSON metadata: palette, moon phase, stars, constellation, horizon, rare shooting star. No IPFS, no server |
| [`NocturneMarket`](src/NocturneMarket.sol) | Fixed-price marketplace | Non-custodial listings · exact-price buys · royalty + fee + seller paid in one transaction · stale listings can't be bought and anyone can clear them · failed payments are kept for withdrawal |
| [`NocturneStaking`](src/NocturneStaking.sol) | NFT staking | Stake any number of NFTs · fixed DUST per NFT per day, accrued every second · O(1) reward accounting · unstake any time |
| [`StardustToken`](src/StardustToken.sol) | Reward token (DUST) | ERC-20 + EIP-2612 permit · no initial supply · minter set once, then only staking can mint |
| [`EthFaucet`](src/EthFaucet.sol) | Gas station for the demo | A backend relayer sends visitors a little test ETH, one drip per wallet per day, enforced on-chain |

## How a sky is drawn

Each token stores one 32-byte seed, set at mint. `tokenURI` asks the renderer to rebuild the artwork from that seed every time it's read:

```
seed ──► traits ──► SVG ──► base64 JSON metadata
          │
          ├─ palette        Midnight · Aurora · Dusk · Polar · Ember · Nebula
          ├─ moon phase     8 phases, drawn with an SVG mask
          ├─ stars          24 to 72, each with its own size and brightness
          ├─ constellation  4 to 7 linked stars, one of 8 named shapes
          ├─ horizon        Peaks · Hills · Sea (with the moon's reflection)
          └─ shooting star  1 in 10
```

Because nothing lives off-chain, the art can't disappear when a server or pinning service goes away.

## Live demo dApp

The [`app/`](app) folder holds the front-end, deployed on Netlify.

- **Stack:** React, TypeScript, Vite, wagmi and viem. Browser wallets are discovered automatically through EIP-6963.
- **Art straight from the chain:** every image on the site is the SVG returned by `NocturneRenderer`, cached for the visit since it never changes.
- **Gasless onboarding:** a Netlify Function ([`app/netlify/functions/drip.ts`](app/netlify/functions/drip.ts)) acts as the relayer and calls `EthFaucet.dripTo`, so a brand-new wallet gets enough test ETH to mint and buy. The relayer key lives only in Netlify's environment variables.
- **One-click flows:** listing or staking sends the approval first when needed, waits for it, then sends the action.
- **Live rewards:** pending DUST ticks up every fraction of a second using the same formula as the contract.
- **Resilient RPC:** reads, gas estimation and the relayer use a fallback list of public Base Sepolia RPCs.

```bash
cd app && npm install && npm run dev
```

## Design decisions

- **Renderer split from the token.** The ERC-721 contract stays small and readable, and the art code can be reviewed and tested on its own. The renderer address is immutable, so the art can't be swapped later.
- **Supply reserved before callbacks.** Token ids are reserved before `onERC721Received` runs, so a re-entrant mint can't push the supply past the cap.
- **Non-custodial market.** Sellers keep their NFTs until a sale, and every listing is re-checked (owner and approval) at purchase time.
- **Payments that can't be blocked.** Royalty, fee and seller are paid with a gas-limited call; if one rejects ETH, the sale still completes and that share is credited to `proceeds`.
- **Rewards minted, not pre-funded.** Staking can't become insolvent, and per-wallet accounting keeps reward math O(1) however many NFTs are staked.
- **No admin over user assets.** The owner can toggle minting, set royalty (max 10%) and market fee (max 5%), and return NFTs sent to staking by mistake. The owner can never move a listed or staked NFT.

## Testing

```bash
forge test            # unit + fuzz tests
forge test --gas-report
```

93 tests, including:

- **NFT:** mint limits, supply cap, re-entrant mint attack, team reserve, seeds, on-chain `tokenURI`, royalties, access control
- **Renderer:** well-formed SVG and JSON for any seed (fuzzed), traits always in range, deterministic output, gas cost of reading a token
- **Market:** listing rules, exact payment, royalty + fee + seller split, stale listings after a transfer or revoked approval, seller that rejects ETH, re-entrant buyer, pagination
- **Staking:** per-second rewards, multiple NFTs, claim and unstake, rescue of NFTs sent by mistake, direct `safeTransferFrom` rejected
- **Fuzz properties:** every sale pays out exactly the price and leaves the market empty · rewards always equal count × rate × time

## Quick start

```bash
git clone https://github.com/0xAmirsadegh/nocturne-nft.git
cd nocturne-nft
forge install OpenZeppelin/openzeppelin-contracts@v5.1.0 foundry-rs/forge-std
forge build && forge test
```

## Deploy

```bash
cp .env.example .env && source .env
export RELAYER_ADDRESS=0x...        # backend wallet that pays visitors' gas
forge script script/Deploy.s.sol --rpc-url base_sepolia \
  --account deployer --sender <YOUR_ADDRESS> --broadcast --verify
```

With `SEED_DEMO=true` (the default) the script mints eight pieces to the deployer, lists six and stakes two, so the market and staking pages are never empty.

## Deployments (Base Sepolia)

| Contract | Address |
|---|---|
| NocturneNFT | [`0x63eb590D9fcbeb5Cf5dD89044d7805D0E8480d95`](https://sepolia.basescan.org/address/0x63eb590D9fcbeb5Cf5dD89044d7805D0E8480d95#code) |
| NocturneRenderer | [`0x3FdD9c5fB1Fb51e09d782cd4C28231d2ff4f9826`](https://sepolia.basescan.org/address/0x3FdD9c5fB1Fb51e09d782cd4C28231d2ff4f9826#code) |
| NocturneMarket | [`0x7cE8433404764a710Ef278fD348878dAF034d051`](https://sepolia.basescan.org/address/0x7cE8433404764a710Ef278fD348878dAF034d051#code) |
| NocturneStaking | [`0xe4CB07Ad83DA353c53d6abD43C3f2CE680795aBB`](https://sepolia.basescan.org/address/0xe4CB07Ad83DA353c53d6abD43C3f2CE680795aBB#code) |
| StardustToken | [`0x45d9361A4AaCA0CD72D45782Bd438A4db5dC8313`](https://sepolia.basescan.org/address/0x45d9361A4AaCA0CD72D45782Bd438A4db5dC8313#code) |
| EthFaucet | [`0xde586CD2613846132F2F6396DC8514B118f079FC`](https://sepolia.basescan.org/address/0xde586CD2613846132F2F6396DC8514B118f079FC#code) |

## Security notes

- Built on audited OpenZeppelin 5 primitives (`ERC721Enumerable`, `ERC2981`, `ERC20Permit`, `ReentrancyGuard`, `Ownable2Step`, `EnumerableSet`).
- Seeds mix block data with the token id and minter. That's unpredictable enough for art, but not a source of randomness for anything with monetary value.

## License

MIT
