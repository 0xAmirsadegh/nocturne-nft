import { useQuery } from "@tanstack/react-query";
import { useAccount, usePublicClient, useReadContracts } from "wagmi";
import { DEPLOYED, market, nft, renderer, staking } from "./contracts";

type Hex = `0x${string}`;
const ZERO_SEED = "0x0000000000000000000000000000000000000000000000000000000000000000";
const REFRESH = 10_000;

export type Traits = {
  palette: bigint;
  moon: bigint;
  stars: bigint;
  constellation: bigint;
  horizon: bigint;
  shootingStar: boolean;
};

/** Collection-wide numbers for the hero and stats. */
export function useStats() {
  const { data } = useReadContracts({
    contracts: [
      { ...nft, functionName: "totalMinted" },
      { ...nft, functionName: "maxSupply" },
      { ...nft, functionName: "maxPerWallet" },
      { ...market, functionName: "listedCount" },
      { ...market, functionName: "feeBps" },
      { ...staking, functionName: "totalStaked" },
      { ...staking, functionName: "rewardPerDay" },
      { ...nft, functionName: "royaltyInfo", args: [1n, 10_000n] },
    ],
    query: { enabled: DEPLOYED, refetchInterval: REFRESH },
  });
  const r = (i: number) => data?.[i]?.result as bigint | undefined;
  const royalty = data?.[7]?.result as readonly [string, bigint] | undefined;
  return {
    loaded: data?.[0]?.status === "success",
    totalMinted: r(0) ?? 0n,
    maxSupply: r(1) ?? 0n,
    maxPerWallet: r(2) ?? 0n,
    listedCount: r(3) ?? 0n,
    feeBps: Number((data?.[4]?.result as number | undefined) ?? 0),
    totalStaked: r(5) ?? 0n,
    rewardPerDay: r(6) ?? 0n,
    royaltyBps: Number(royalty?.[1] ?? 0n),
  };
}

export type Stats = ReturnType<typeof useStats>;

export type MarketItem = { tokenId: bigint; seller: Hex; price: bigint };

/** Active listings that can actually be bought, newest first. */
export function useListings() {
  const { data, isLoading } = useReadContracts({
    contracts: [{ ...market, functionName: "getListings", args: [0n, 60n] }],
    query: { enabled: DEPLOYED, refetchInterval: REFRESH },
  });
  const result = data?.[0]?.result as
    | readonly [readonly bigint[], readonly { seller: Hex; price: bigint }[], readonly boolean[]]
    | undefined;
  const items: MarketItem[] = [];
  if (result) {
    const [ids, listings, valid] = result;
    ids.forEach((id, i) => {
      if (valid[i]) items.push({ tokenId: id, seller: listings[i].seller, price: listings[i].price });
    });
  }
  return { items: items.reverse(), loading: isLoading };
}

/** The connected wallet's NFTs, staking position and approvals. */
export function useWallet() {
  const { address } = useAccount();
  const args = address ? ([address] as const) : undefined;
  const { data } = useReadContracts({
    contracts: [
      { ...nft, functionName: "tokensOfOwner", args },
      { ...staking, functionName: "stakedTokensOf", args },
      { ...staking, functionName: "accounts", args },
      { ...nft, functionName: "mintsLeft", args },
      { ...nft, functionName: "isApprovedForAll", args: address ? [address, market.address] : undefined },
      { ...nft, functionName: "isApprovedForAll", args: address ? [address, staking.address] : undefined },
    ],
    query: { enabled: DEPLOYED && !!address, refetchInterval: REFRESH },
  });
  const account = data?.[2]?.result as readonly [bigint, bigint, bigint] | undefined;
  return {
    owned: (data?.[0]?.result as readonly bigint[] | undefined) ?? [],
    staked: (data?.[1]?.result as readonly bigint[] | undefined) ?? [],
    stakedCount: account?.[0] ?? 0n,
    lastUpdate: Number(account?.[1] ?? 0n),
    accrued: account?.[2] ?? 0n,
    mintsLeft: (data?.[3]?.result as bigint | undefined) ?? 0n,
    marketApproved: (data?.[4]?.result as boolean | undefined) ?? false,
    stakingApproved: (data?.[5]?.result as boolean | undefined) ?? false,
  };
}

/**
 * Artwork and traits for one token, read straight from the renderer contract.
 * A token's seed and art never change, so they are cached for the whole visit.
 */
export function useArtwork(tokenId?: bigint) {
  const client = usePublicClient();
  const enabled = DEPLOYED && tokenId !== undefined && !!client;

  const seed = useQuery({
    queryKey: ["nocturne-seed", tokenId?.toString()],
    enabled,
    staleTime: Infinity,
    gcTime: Infinity,
    meta: { static: true },
    queryFn: () => client!.readContract({ ...nft, functionName: "seedOf", args: [tokenId!] }) as Promise<Hex>,
  });

  const hasSeed = !!seed.data && seed.data !== ZERO_SEED;
  const art = useQuery({
    queryKey: ["nocturne-art", seed.data],
    enabled: hasSeed,
    staleTime: Infinity,
    gcTime: Infinity,
    meta: { static: true },
    queryFn: async () => {
      const [svg, traits] = await Promise.all([
        client!.readContract({ ...renderer, functionName: "svg", args: [seed.data!] }) as Promise<string>,
        client!.readContract({ ...renderer, functionName: "traitsOf", args: [seed.data!] }) as Promise<Traits>,
      ]);
      return { svg, traits };
    },
  });

  return {
    src: art.data ? `data:image/svg+xml;charset=utf-8,${encodeURIComponent(art.data.svg)}` : undefined,
    traits: art.data?.traits,
    failed: seed.isError || art.isError,
  };
}
