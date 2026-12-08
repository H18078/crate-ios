#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Builds the guest's agent (guest/crate-agent.c in the crate engine) as an
# arm64 Linux binary, static so the same file runs on Debian, Ubuntu and Arch:
# put it in a VM's image, or hand it to cloud-init from the seed disk.
#
#     ./Scripts/build-agent.sh                 # from $CRATE_DIR
#     CRATE_DIR=/path/to/crate ./Scripts/build-agent.sh
#     ./Scripts/build-agent.sh path/to/crate-agent.c
#
# zig compiles it without a Linux machine (brew install zig); an aarch64
# cross gcc works too.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
CRATE_DIR="${CRATE_DIR:-$HOME/Repos/crate}"
SRC="${1:-$CRATE_DIR/guest/crate-agent.c}"
OUT="$REPO/Build/crate-agent"

[ -f "$SRC" ] || { echo "no agent source at $SRC (set CRATE_DIR, or pass the file)" >&2; exit 1; }
mkdir -p "$REPO/Build"

if command -v zig >/dev/null 2>&1; then
    zig cc -target aarch64-linux-musl -O2 -static -o "$OUT" "$SRC"
elif command -v aarch64-linux-musl-gcc >/dev/null 2>&1; then
    aarch64-linux-musl-gcc -O2 -static -o "$OUT" "$SRC"
elif command -v aarch64-linux-gnu-gcc >/dev/null 2>&1; then
    aarch64-linux-gnu-gcc -O2 -static -o "$OUT" "$SRC"
else
    echo "needs zig (brew install zig) or an aarch64 cross gcc to build the guest's agent" >&2
    exit 1
fi

echo "$OUT: $(wc -c < "$OUT" | tr -d ' ') bytes"
