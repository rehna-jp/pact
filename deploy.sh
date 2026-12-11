#!/bin/sh
# Deploy Pact to the Onyx testnet under your own address.
# Usage: ./deploy.sh <your-g1-address> <gnokey-key-name> [version]
set -eu

if [ $# -lt 2 ]; then
    echo "usage: $0 <your-g1-address> <gnokey-key-name> [version, default v0]" >&2
    exit 1
fi
ADDR=$1
KEY=$2
VERSION=${3:-v0}
PKGPATH="gno.land/r/$ADDR/pact/$VERSION"
HERE=$(cd "$(dirname "$0")" && pwd)

# Upload only the realm itself (no tests), with the real package path.
BUILD=$(mktemp -d)
trap 'rm -rf "$BUILD"' EXIT
cp "$HERE/realm/pact.gno" "$HERE/realm/checkin.gno" "$HERE/realm/render.gno" "$BUILD/"
printf 'module = "%s"\ngno = "0.9"\n' "$PKGPATH" > "$BUILD/gnomod.toml"

gnokey maketx addpkg \
    -pkgpath "$PKGPATH" \
    -pkgdir "$BUILD" \
    -gas-wanted 40000000 -gas-fee 100000ugnot \
    -max-deposit 4000000ugnot \
    -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 \
    -broadcast \
    "$KEY"

echo
echo "Page: https://onyx.testnets.gno.land/r/$ADDR/pact/$VERSION"
