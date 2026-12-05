import { useAccount } from "wagmi";
import { market } from "../contracts";
import { fmtEth, shortAddress } from "../format";
import type { MarketItem, Stats } from "../useNocturne";
import { useListings } from "../useNocturne";
import { useTx } from "../useTx";
import { useWrite } from "../useWrite";
import { NftCard } from "./Artwork";
import { useEthBalance } from "./GasNotice";
import { TxStatus } from "./TxStatus";

export function Market({ stats, ready }: { stats: Stats; ready: boolean }) {
  const { items, loading } = useListings();

  return (
    <>
      <div className="split-note">
        <span>Every sale pays, in one transaction:</span>
        <span className="pill">{stats.royaltyBps / 100}% creator royalty</span>
        <span className="pill">{stats.feeBps / 100}% market fee</span>
        <span className="pill">the rest to the seller</span>
      </div>
      {loading ? (
        <p className="muted">Loading listings…</p>
      ) : items.length === 0 ? (
        <div className="empty">
          <p>Nothing is listed right now. Mint a sky and be the first to sell one.</p>
        </div>
      ) : (
        <div className="grid">
          {items.map((item) => (
            <ListingCard key={item.tokenId.toString()} item={item} ready={ready} />
          ))}
        </div>
      )}
    </>
  );
}

function ListingCard({ item, ready }: { item: MarketItem; ready: boolean }) {
  const { address } = useAccount();
  const eth = useEthBalance();
  const write = useWrite();
  const tx = useTx();
  const isMine = item.seller.toLowerCase() === address?.toLowerCase();
  const canAfford = eth > item.price;

  return (
    <NftCard tokenId={item.tokenId}>
      <div className="listing-row">
        <div>
          <p className="price">{fmtEth(item.price)} ETH</p>
          <p className="muted small">by {isMine ? "you" : shortAddress(item.seller)}</p>
        </div>
        {isMine ? (
          <button
            className="btn btn-ghost btn-sm"
            onClick={() => tx.run(() => write({ ...market, functionName: "cancel", args: [item.tokenId] }))}
            disabled={tx.busy}
          >
            Cancel
          </button>
        ) : (
          <button
            className="btn btn-primary btn-sm"
            onClick={() =>
              tx.run(() => write({ ...market, functionName: "buy", args: [item.tokenId], value: item.price }))
            }
            disabled={!ready || tx.busy || !canAfford}
            title={!ready ? "Connect your wallet first" : !canAfford ? "Not enough test ETH" : undefined}
          >
            {tx.busy ? "Buying…" : "Buy"}
          </button>
        )}
      </div>
      <TxStatus tx={tx} doneText="It's yours. Find it in your collection." />
    </NftCard>
  );
}
