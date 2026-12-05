import { parseEther } from "viem";
import { useAccount, useBalance, useReadContract } from "wagmi";
import { useQueryClient } from "@tanstack/react-query";
import { DEPLOYED, faucet } from "../contracts";
import { duration, fmtEth } from "../format";
import { useNow } from "../useNow";
import { useTx } from "../useTx";
import { TxStatus } from "./TxStatus";

type Hash = `0x${string}`;

/** Below this, a visitor can mint but not buy the cheapest listing, so we offer test ETH. */
export const LOW_BALANCE = parseEther("0.0003");

export function useEthBalance() {
  const { address } = useAccount();
  const { data } = useBalance({ address, query: { enabled: !!address, refetchInterval: 10_000 } });
  return data?.value ?? 0n;
}

/** Offers free test ETH through the relayer when the wallet is low. */
export function GasNotice() {
  const { address } = useAccount();
  const queryClient = useQueryClient();
  const now = Math.floor(useNow(1000) / 1000);
  const eth = useEthBalance();
  const tx = useTx();

  const { data: nextDripAt } = useReadContract({
    ...faucet,
    functionName: "nextDripAt",
    args: address ? [address] : undefined,
    query: { enabled: DEPLOYED && !!address, refetchInterval: 15_000 },
  });
  const wait = Number(nextDripAt ?? 0n) - now;

  if (eth >= LOW_BALANCE && !tx.hash) return null;

  async function request() {
    await tx.run(async () => {
      const call = () =>
        fetch("/api/drip", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ address }),
        });
      let res: Response;
      try {
        res = await call();
      } catch {
        await new Promise((r) => setTimeout(r, 1500));
        try {
          res = await call();
        } catch {
          throw new Error("Couldn't reach the gas service. Check your connection and try again.");
        }
      }
      const body = (await res.json().catch(() => ({}))) as { hash?: Hash; error?: string };
      if (!res.ok || !body.hash) {
        if (res.status === 429 || res.status === 409) setTimeout(() => queryClient.invalidateQueries(), 3000);
        throw new Error(body.error ?? `Gas service unavailable (${res.status}).`);
      }
      return body.hash;
    });
  }

  return (
    <div className="notice">
      <p>
        <strong>No test ETH?</strong> We'll send you {fmtEth(parseEther("0.0005"))} ETH, enough to mint and buy. Our
        relayer pays the fee.
      </p>
      <button className="btn btn-secondary btn-block" onClick={request} disabled={tx.busy || wait > 0}>
        {tx.busy ? "Sending…" : wait > 0 ? `Next drip in ${duration(wait)}` : "Get free test ETH"}
      </button>
      <TxStatus tx={tx} signingText="Requesting test ETH…" doneText="Test ETH received." />
    </div>
  );
}
