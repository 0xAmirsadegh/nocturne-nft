import { useAccount } from "wagmi";
import { ADDRESSES, CHAIN_ID, DEPLOYED, REPO_URL } from "./contracts";
import { addressUrl, shortAddress } from "./format";
import { useStats } from "./useNocturne";
import { Header } from "./components/Header";
import { Artwork } from "./components/Artwork";
import { MintCard } from "./components/MintCard";
import { Collection } from "./components/Collection";
import { Market } from "./components/Market";
import { StakePanel } from "./components/StakePanel";

const FEATURES = [
  {
    title: "Art that lives on-chain",
    text: "Every sky is an SVG drawn by the contract from the token's seed. No IPFS, no server: if the chain exists, the art exists.",
  },
  {
    title: "Royalties on every sale",
    text: "The market reads the collection's ERC-2981 royalty and pays the creator in the same transaction as the seller.",
  },
  {
    title: "Your NFT stays with you",
    text: "Listings are non-custodial. The token leaves your wallet only when it sells, and stale listings can't be bought.",
  },
  {
    title: "No stuck payments",
    text: "If a payee's wallet rejects ETH, the sale still completes and their share waits safely for withdrawal.",
  },
  {
    title: "Staking that can't run dry",
    text: "Rewards are minted on claim at a fixed rate per NFT, and unstaking is never paused or blocked.",
  },
  {
    title: "Fair, free mint",
    text: "Capped supply and a per-wallet limit, enforced on-chain. Re-entrant mints can't push past the cap.",
  },
];

const CONTRACTS = [
  { name: "NocturneNFT", address: ADDRESSES.nft, role: "ERC-721 collection with ERC-2981 royalties" },
  { name: "NocturneRenderer", address: ADDRESSES.renderer, role: "Draws each sky as on-chain SVG" },
  { name: "NocturneMarket", address: ADDRESSES.market, role: "Fixed-price, non-custodial marketplace" },
  { name: "NocturneStaking", address: ADDRESSES.staking, role: "Stake NFTs, earn DUST every second" },
  { name: "StardustToken", address: ADDRESSES.dust, role: "Reward token (DUST), minted only by staking" },
  { name: "EthFaucet", address: ADDRESSES.faucet, role: "Sponsored test ETH for visitors" },
];

export default function App() {
  const { isConnected, chainId } = useAccount();
  const ready = isConnected && chainId === CHAIN_ID;
  const stats = useStats();
  const heroIds: (bigint | undefined)[] = stats.totalMinted >= 4n ? [1n, 2n, 3n, 4n] : [undefined, undefined, undefined, undefined];

  return (
    <div className="page">
      <Header />

      <main>
        <section className="hero">
          <div className="hero-copy">
            <p className="eyebrow">NFT collection · Live demo on Base Sepolia</p>
            <h1>
              Night skies,
              <br />
              <em>painted by the chain.</em>
            </h1>
            <p className="lead">
              Nocturne is a generative collection whose artwork lives entirely in a smart contract. Mint one for free,
              trade it on a royalty-aware market, or stake it to earn Stardust. Join with a brand-new wallet: we
              cover the gas.
            </p>
            <div className="hero-actions">
              <a className="btn btn-primary" href="#mint">
                Mint a sky
              </a>
              <a className="btn btn-ghost" href={REPO_URL} target="_blank" rel="noreferrer">
                Source code
              </a>
            </div>
            <dl className="hero-stats">
              <div>
                <dt>Minted</dt>
                <dd>{stats.totalMinted.toLocaleString("en-US")}</dd>
              </div>
              <div>
                <dt>Listed</dt>
                <dd>{stats.listedCount.toString()}</dd>
              </div>
              <div>
                <dt>Staked</dt>
                <dd>{stats.totalStaked.toString()}</dd>
              </div>
              <div>
                <dt>Royalty</dt>
                <dd>{stats.royaltyBps / 100}%</dd>
              </div>
            </dl>
          </div>
          <div className="mosaic" aria-label="Recent Nocturne skies">
            {heroIds.map((id, i) => (
              <Artwork key={i} tokenId={id} className={`mosaic-${i}`} />
            ))}
          </div>
        </section>

        {!DEPLOYED && <p className="notice">Contracts are being deployed. Check back soon.</p>}

        <section className="section mint-section" id="mint" aria-labelledby="mint-title">
          <div className="section-head">
            <p className="eyebrow">Step 1</p>
            <h2 id="mint-title">Mint</h2>
          </div>
          <MintCard stats={stats} ready={ready} />
        </section>

        {ready && (
          <section className="section" id="collection" aria-labelledby="collection-title">
            <div className="section-head">
              <p className="eyebrow">Your wallet</p>
              <h2 id="collection-title">Your collection</h2>
              <p className="muted">Sell a sky on the market or stake it to earn DUST. Listing never takes it from your wallet.</p>
            </div>
            <Collection />
          </section>
        )}

        <section className="section" id="market" aria-labelledby="market-title">
          <div className="section-head">
            <p className="eyebrow">Step 2</p>
            <h2 id="market-title">Market</h2>
          </div>
          <Market stats={stats} ready={ready} />
        </section>

        <section className="section" id="stake" aria-labelledby="stake-title">
          <div className="section-head">
            <p className="eyebrow">Step 3</p>
            <h2 id="stake-title">Stake</h2>
          </div>
          <StakePanel stats={stats} ready={ready} />
        </section>

        <section className="section" aria-labelledby="built-title">
          <div className="section-head">
            <p className="eyebrow">Enforced by the contracts</p>
            <h2 id="built-title">How it's built</h2>
          </div>
          <div className="feature-grid">
            {FEATURES.map((f) => (
              <div className="feature" key={f.title}>
                <svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
                  <path d="M12 3v3M12 18v3M3 12h3M18 12h3M6.3 6.3l2 2M15.7 15.7l2 2M6.3 17.7l2-2M15.7 8.3l2-2" />
                </svg>
                <h3>{f.title}</h3>
                <p className="muted">{f.text}</p>
              </div>
            ))}
          </div>
        </section>

        <section className="section" aria-labelledby="contracts-title">
          <div className="section-head">
            <h2 id="contracts-title">Verified contracts</h2>
            <p className="muted">Source code verified on BaseScan. Unit and fuzz tests run in CI on every commit.</p>
          </div>
          <ul className="contract-list">
            {CONTRACTS.map((c) => (
              <li key={c.name}>
                <div>
                  <p className="contract-name">{c.name}</p>
                  <p className="muted">{c.role}</p>
                </div>
                <a className="mono" href={`${addressUrl(c.address)}#code`} target="_blank" rel="noreferrer">
                  {shortAddress(c.address)} ↗
                </a>
              </li>
            ))}
          </ul>
        </section>
      </main>

      <footer className="footer">
        <p>Demo project: Nocturne NFTs and DUST have no value. Testnet only, not audited.</p>
        <p>
          Built by{" "}
          <a href="https://github.com/0xAmirsadegh" target="_blank" rel="noreferrer">
            0xAmirsadegh
          </a>
        </p>
      </footer>
    </div>
  );
}
