#!/usr/bin/env bash
# Export Nocturne artwork straight from the chain as SVG files.
#
#   ./script/export-art.sh            # tokens 1 2 3 4
#   ./script/export-art.sh 7 12 30    # any token ids
#
# Optional env: NFT (collection address), RPC_URL, OUT (output folder).
set -euo pipefail

NFT="${NFT:-0x63eb590D9fcbeb5Cf5dD89044d7805D0E8480d95}"
RPC_URL="${RPC_URL:-https://sepolia.base.org}"
OUT="${OUT:-docs/art}"

ids=("$@")
if [ ${#ids[@]} -eq 0 ]; then ids=(1 2 3 4); fi
mkdir -p "$OUT"

for id in "${ids[@]}"; do
  cast call "$NFT" "tokenURI(uint256)(string)" "$id" --rpc-url "$RPC_URL" | python3 -c '
import base64, json, sys
uri = sys.stdin.read().strip().strip("\"")
meta = json.loads(base64.b64decode(uri.split(",", 1)[1]))
svg = base64.b64decode(meta["image"].split(",", 1)[1]).decode()
with open(sys.argv[1], "w") as f:
    f.write(svg)
traits = ", ".join("%s: %s" % (a["trait_type"], a["value"]) for a in meta["attributes"])
print("%s  (%s)" % (sys.argv[1], traits))
' "$OUT/nocturne-$id.svg"
done
