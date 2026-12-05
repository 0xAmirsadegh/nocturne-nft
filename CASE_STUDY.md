# Case Study: Nocturne

*Portfolio demo project: a fully on-chain NFT collection with a marketplace and staking, on an EVM Layer 2*

## The problem

Most NFT projects keep their artwork on a server or a pinning service. When that service goes away, the token points at nothing. On top of that, teams often bolt on a marketplace that skips creator royalties, takes custody of users' NFTs, or can be blocked by a single failed payment, and a staking pool that runs out of rewards.

## The solution

Four contracts designed to work together:

- **Art that lives on-chain.** Every token stores a random seed. A renderer contract turns that seed into an SVG night sky (palette, moon phase, stars, constellation, horizon and a rare shooting star) and builds the metadata on the fly. No IPFS, no server.
- **Fair, free mint.** A capped supply and a per-wallet limit, both enforced on-chain, with protection against re-entrant mints pushing past the cap.
- **Royalty-aware marketplace.** Listings are non-custodial: the NFT stays in the seller's wallet until it sells. Each sale pays the creator royalty (ERC-2981), a small market fee and the seller in one transaction. If any payee rejects ETH, the sale still completes and that share waits safely for withdrawal.
- **Staking that can't run dry.** Staked NFTs earn a fixed amount of the DUST reward token per day, accrued every second. Rewards are minted on claim, and unstaking is never blocked.
- **Try-it-yourself demo.** A relayer sends test ETH to new visitors, so anyone can mint, buy, list and stake with a brand-new, empty wallet.

## Results

- 6 contracts, fully commented with NatSpec
- 93 unit and fuzz tests, including attack scenarios (re-entrant mint, re-entrant buyer, a seller wallet that rejects ETH) and fuzzed properties (every seed renders valid art, every sale pays out exactly the price)
- CI pipeline on every commit: formatting, build, tests, gas report
- Deployed and verified on Base Sepolia: [NocturneNFT](https://sepolia.basescan.org/address/0x63eb590D9fcbeb5Cf5dD89044d7805D0E8480d95#code) · [NocturneRenderer](https://sepolia.basescan.org/address/0x3FdD9c5fB1Fb51e09d782cd4C28231d2ff4f9826#code) · [NocturneMarket](https://sepolia.basescan.org/address/0x7cE8433404764a710Ef278fD348878dAF034d051#code) · [NocturneStaking](https://sepolia.basescan.org/address/0xe4CB07Ad83DA353c53d6abD43C3f2CE680795aBB#code)
- Live dApp at https://nocturne-nft.netlify.app: every image on the site is read straight from the renderer contract

## Tech stack

Solidity 0.8.28 · OpenZeppelin Contracts 5 · ERC-721 · ERC-2981 · ERC-20 · Foundry (forge, cast) · on-chain SVG · React · TypeScript · wagmi · viem · Netlify Functions · GitHub Actions · Base Sepolia (EVM Layer 2)

## What a client gets from this kind of work

- NFTs whose artwork and metadata can't disappear
- A marketplace that respects creator royalties and never holds users' assets
- A tested codebase, deployment scripts and documentation the client's own team can maintain

**Links:** Live demo: https://nocturne-nft.netlify.app · Source code: https://github.com/0xAmirsadegh/nocturne-nft
