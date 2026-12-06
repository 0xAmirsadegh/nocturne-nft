import { useAccount, useReadContract } from "wagmi";
import { ADDRESSES, DEPLOYED, dust, staking } from "../contracts";
import { fmt } from "../format";
import type { Stats } from "../useNocturne";
import { useWallet } from "../useNocturne";
import { useNow } from "../useNow";
import { useTx } from "../useTx";
import { useWrite } from "../useWrite";
import { TxStatus } from "./TxStatus";
import { AddTokenButton } from "./AddTokenButton";

export function StakePanel({ stats, ready }: { stats: Stats; ready: boolean }) {
  const { address } = useAccount();
  const wallet = useWallet();
  const write = useWrite();
  const tx = useTx();
  const now = useNow(200) / 1000;

  const { data: dustBalance } = useReadContract({
    ...dust,
    functionName: "balanceOf",
    args: address ? [address] : undefined,
    query: { enabled: DEPLOYED && !!address, refetchInterval: 10_000 },
  });

  // Same formula as NocturneStaking.pendingRewards, ticking between reads.
  const elapsed = wallet.lastUpdate > 0 ? Math.max(0, now - wallet.lastUpdate) : 0;
  const perSecond = (Number(wallet.stakedCount) * Number(stats.rewardPerDay)) / 86_400;
  const pending = Number(wallet.accrued) + perSecond * elapsed;
  const pendingDust = pending / 1e18;

  return (
    <div className="stake-grid">
      <article className="card">
        <header className="card-head">
          <h2>Stake skies, earn Stardust</h2>
          <p className="muted">
            Each staked Nocturne earns {fmt(stats.rewardPerDay, 0)} DUST a day, accrued every second. DUST is minted
            when you claim, so the pool can never run dry, and you can unstake at any time.
          </p>
        </header>
        <dl className="facts">
          <div>
            <dt>Staked by everyone</dt>
            <dd>{stats.totalStaked.toString()} NFTs</dd>
          </div>
          <div>
            <dt>Reward rate</dt>
            <dd>{fmt(stats.rewardPerDay, 0)} DUST / NFT / day</dd>
          </div>
        </dl>
      </article>

      <article className="card rewards-card">
        <header className="card-head">
          <h2>Your rewards</h2>
          <p className="muted">
            {ready
              ? wallet.stakedCount > 0n
                ? `${wallet.stakedCount.toString()} sky${wallet.stakedCount === 1n ? "" : "s"} staked`
                : "Stake a sky from your collection to start earning."
              : "Connect your wallet to see your rewards."}
          </p>
        </header>
        <p className="dust-ticker" aria-live="off">
          {pendingDust.toLocaleString("en-US", { minimumFractionDigits: 4, maximumFractionDigits: 4 })}
          <span> DUST</span>
        </p>
        <p className="muted small">In your wallet: {fmt(dustBalance as bigint | undefined, 2)} DUST</p>
        <AddTokenButton address={ADDRESSES.dust} symbol="DUST" />
        <button
          className="btn btn-primary btn-block"
          onClick={() => tx.run(() => write({ ...staking, functionName: "claim" }))}
          disabled={!ready || tx.busy || pending === 0}
        >
          {tx.busy ? "Claiming…" : "Claim DUST"}
        </button>
        <TxStatus tx={tx} doneText="DUST claimed." />
      </article>
    </div>
  );
}
