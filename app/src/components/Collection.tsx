import { useState } from "react";
import { parseEther } from "viem";
import { useAccount, usePublicClient } from "wagmi";
import { market, nft, staking } from "../contracts";
import { fmtEth } from "../format";
import { useListings, useWallet } from "../useNocturne";
import { useTx } from "../useTx";
import { useWrite } from "../useWrite";
import { NftCard } from "./Artwork";
import { TxStatus } from "./TxStatus";

type Hash = `0x${string}`;

function parsePrice(value: string): bigint {
  try {
    return value.trim() ? parseEther(value.trim()) : 0n;
  } catch {
    return 0n;
  }
}

/** The connected wallet's skies: list, cancel, stake and unstake. */
export function Collection() {
  const { address } = useAccount();
  const wallet = useWallet();
  const { items } = useListings();
  const mine = new Map(
    items.filter((i) => i.seller.toLowerCase() === address?.toLowerCase()).map((i) => [i.tokenId, i.price]),
  );

  if (wallet.owned.length === 0 && wallet.staked.length === 0) {
    return (
      <div className="empty">
        <p>Your collection is empty. Mint a sky above, or buy one from the market.</p>
      </div>
    );
  }

  return (
    <div className="grid">
      {wallet.owned.map((id) => (
        <OwnedCard key={id.toString()} tokenId={id} listedPrice={mine.get(id)} />
      ))}
      {wallet.staked.map((id) => (
        <StakedCard key={id.toString()} tokenId={id} />
      ))}
    </div>
  );
}

/**
 * Sends an approval first when needed, waits for it to land, then sends the action itself,
 * so the action's gas estimate sees the new approval.
 */
function useApproveThen() {
  const write = useWrite();
  const client = usePublicClient();
  return async (approved: boolean, operator: string, action: () => Promise<Hash>) => {
    if (!approved) {
      const hash = await write({ ...nft, functionName: "setApprovalForAll", args: [operator, true] });
      await client!.waitForTransactionReceipt({ hash });
    }
    return action();
  };
}

function OwnedCard({ tokenId, listedPrice }: { tokenId: bigint; listedPrice?: bigint }) {
  const wallet = useWallet();
  const write = useWrite();
  const approveThen = useApproveThen();
  const tx = useTx();
  const [pricing, setPricing] = useState(false);
  const [price, setPrice] = useState("0.0002");
  const value = parsePrice(price);

  function list() {
    tx.run(() =>
      approveThen(wallet.marketApproved, market.address, () =>
        write({ ...market, functionName: "list", args: [tokenId, value] }),
      ),
    );
    setPricing(false);
  }

  function stake() {
    tx.run(() =>
      approveThen(wallet.stakingApproved, staking.address, () =>
        write({ ...staking, functionName: "stake", args: [[tokenId]] }),
      ),
    );
  }

  function cancel() {
    tx.run(() => write({ ...market, functionName: "cancel", args: [tokenId] }));
  }

  const listed = listedPrice !== undefined;
  const needsApproval = (pricing && !wallet.marketApproved) || (!pricing && !wallet.stakingApproved);

  return (
    <NftCard tokenId={tokenId} badge={listed ? `Listed · ${fmtEth(listedPrice)} ETH` : undefined}>
      {listed ? (
        <button className="btn btn-ghost btn-sm btn-block" onClick={cancel} disabled={tx.busy}>
          {tx.busy ? "Cancelling…" : "Cancel listing"}
        </button>
      ) : pricing ? (
        <div className="price-form">
          <label className="sr-only" htmlFor={`price-${tokenId}`}>
            Price in ETH
          </label>
          <div className="input-row">
            <input
              id={`price-${tokenId}`}
              inputMode="decimal"
              value={price}
              onChange={(e) => setPrice(e.target.value.replace(",", "."))}
              aria-invalid={value === 0n}
            />
            <span className="unit">ETH</span>
          </div>
          <div className="row-2">
            <button className="btn btn-ghost btn-sm" onClick={() => setPricing(false)}>
              Back
            </button>
            <button className="btn btn-primary btn-sm" onClick={list} disabled={value === 0n || tx.busy}>
              List
            </button>
          </div>
        </div>
      ) : (
        <div className="row-2">
          <button className="btn btn-ghost btn-sm" onClick={() => setPricing(true)} disabled={tx.busy}>
            Sell
          </button>
          <button className="btn btn-primary btn-sm" onClick={stake} disabled={tx.busy}>
            {tx.busy ? "Working…" : "Stake"}
          </button>
        </div>
      )}
      <TxStatus
        tx={tx}
        signingText={needsApproval ? "Confirm in your wallet (approval first, then the action)…" : undefined}
        doneText="Done."
      />
    </NftCard>
  );
}

function StakedCard({ tokenId }: { tokenId: bigint }) {
  const write = useWrite();
  const tx = useTx();
  return (
    <NftCard tokenId={tokenId} badge="Staked · earning DUST">
      <button
        className="btn btn-ghost btn-sm btn-block"
        onClick={() => tx.run(() => write({ ...staking, functionName: "unstake", args: [[tokenId]] }))}
        disabled={tx.busy}
      >
        {tx.busy ? "Unstaking…" : "Unstake"}
      </button>
      <TxStatus tx={tx} doneText="Back in your wallet." />
    </NftCard>
  );
}
