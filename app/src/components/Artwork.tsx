import type { ReactNode } from "react";
import { TRAITS } from "../contracts";
import { useArtwork } from "../useNocturne";

/** The on-chain SVG for one token, with a quiet placeholder while it loads. */
export function Artwork({ tokenId, className = "" }: { tokenId?: bigint; className?: string }) {
  const { src, failed } = useArtwork(tokenId);
  const label = tokenId !== undefined ? `Nocturne #${tokenId}` : "Nocturne artwork";
  return (
    <div className={`art ${className}`}>
      {src ? (
        <img src={src} alt={label} width={600} height={600} loading="lazy" />
      ) : (
        <div className="art-placeholder" role="img" aria-label={failed ? `${label} could not load` : `${label}, loading`}>
          <span className="art-moon" aria-hidden="true" />
        </div>
      )}
    </div>
  );
}

/** A token card: artwork, name, traits and a slot for actions. */
export function NftCard({ tokenId, badge, children }: { tokenId: bigint; badge?: ReactNode; children?: ReactNode }) {
  const { traits } = useArtwork(tokenId);
  return (
    <article className="nft-card">
      <div className="nft-art">
        <Artwork tokenId={tokenId} />
        {badge && <span className="nft-badge">{badge}</span>}
      </div>
      <div className="nft-body">
        <div className="nft-title">
          <h3>Nocturne #{tokenId.toString()}</h3>
        </div>
        <p className="nft-traits">
          {traits
            ? `${TRAITS.moon[Number(traits.moon)]} · ${TRAITS.palette[Number(traits.palette)]} · ${TRAITS.horizon[Number(traits.horizon)]}${traits.shootingStar ? " · ✦ Shooting star" : ""}`
            : "Reading the sky…"}
        </p>
        {children}
      </div>
    </article>
  );
}
