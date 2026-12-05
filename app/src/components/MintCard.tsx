import { useState } from "react";
import { nft } from "../contracts";
import { fmtEth } from "../format";
import type { Stats } from "../useNocturne";
import { useWallet } from "../useNocturne";
import { useTx } from "../useTx";
import { useWrite } from "../useWrite";
import { GasNotice, useEthBalance } from "./GasNotice";
import { WalletButton } from "./Header";
import { TxStatus } from "./TxStatus";

export function MintCard({ stats, ready }: { stats: Stats; ready: boolean }) {
  const wallet = useWallet();
  const eth = useEthBalance();
  const write = useWrite();
  const tx = useTx();
  const [quantity, setQuantity] = useState(1);

  const left = Number(wallet.mintsLeft);
  const qty = Math.max(1, Math.min(quantity, left || 1));
  const soldOut = stats.loaded && stats.totalMinted >= stats.maxSupply;
  const mintedPct = stats.maxSupply > 0n ? Number((stats.totalMinted * 10_000n) / stats.maxSupply) / 100 : 0;

  function mint() {
    tx.run(() => write({ ...nft, functionName: "mint", args: [BigInt(qty)] }));
  }

  return (
    <article className="card mint-card">
      <header className="card-head">
        <p className="eyebrow">Free mint · gas only</p>
        <h2>Mint your night sky</h2>
        <p className="muted">
          Each piece gets a random seed at mint. The contract turns it into a unique sky: moon phase, palette,
          constellation and horizon.
        </p>
      </header>

      <div className="supply">
        <div className="supply-top">
          <span>
            <strong>{stats.totalMinted.toLocaleString("en-US")}</strong> of {stats.maxSupply.toLocaleString("en-US")}{" "}
            minted
          </span>
          <span className="muted mono">{stats.maxPerWallet.toString()} per wallet</span>
        </div>
        <div className="bar" role="img" aria-label={`${mintedPct}% minted`}>
          <div style={{ width: `${Math.min(100, mintedPct)}%`, minWidth: stats.totalMinted > 0n ? 6 : 0 }} />
        </div>
      </div>

      {!ready ? (
        <div className="connect-box">
          <p className="muted">Connect any browser wallet. A brand-new, empty one is fine.</p>
          <WalletButton />
        </div>
      ) : (
        <>
          <GasNotice />
          {soldOut ? (
            <p className="notice">The collection is fully minted. Browse the market below.</p>
          ) : left === 0 ? (
            <p className="notice">You've minted your {stats.maxPerWallet.toString()}. Trade or stake them below.</p>
          ) : (
            <div className="mint-row">
              <div className="stepper" role="group" aria-label="Quantity">
                <button
                  className="step-btn"
                  onClick={() => setQuantity(Math.max(1, qty - 1))}
                  disabled={qty <= 1}
                  aria-label="One less"
                >
                  −
                </button>
                <output aria-live="polite">{qty}</output>
                <button
                  className="step-btn"
                  onClick={() => setQuantity(Math.min(left, qty + 1))}
                  disabled={qty >= left}
                  aria-label="One more"
                >
                  +
                </button>
              </div>
              <button className="btn btn-primary mint-btn" onClick={mint} disabled={tx.busy || eth === 0n}>
                {tx.busy ? "Minting…" : `Mint ${qty}`}
              </button>
            </div>
          )}
          <p className="muted small">
            You can mint {left} more · balance {fmtEth(eth, 5)} ETH
          </p>
          <TxStatus tx={tx} doneText="Minted. Your new skies are in your collection below." />
        </>
      )}
    </article>
  );
}
