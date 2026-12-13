#!/bin/sh
# Honest local demo: runs the real realm code in `gno test` and prints
# its real Render output. This is NOT the live testnet and says so.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cp "$ROOT/realm/emberdeck.gno" "$ROOT/realm/gnomod.toml" "$ROOT/demo/demo_test.gno" "$TMP/"
cd "$TMP"
# GNOROOT must point at the matching Gno source tree if your release
# binary needs it (see README); gno is taken from PATH.
gno test -v -run TestLocalDemo .
