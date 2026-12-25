#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
output=$(mkdir -p "$1" && CDPATH= cd -- "$1" && pwd)
checkout=$(mktemp -d)
trap 'rm -rf "$checkout"' EXIT
expected=5e064ceb55875b3d92aaa09928e223eb0c1591c5
git clone --depth 1 --branch v0.7.33 https://github.com/scottlamb/moonfire-nvr.git "$checkout"
test "$(git -C "$checkout" rev-parse HEAD)" = "$expected"
git -C "$checkout" apply --unidiff-zero "$root/packaging/moonfire/recording-dir.patch"
git -C "$checkout" apply "$root/packaging/moonfire/flush-on-shutdown.patch"
export CARGO_TARGET_DIR="$checkout/target"
(cd "$checkout/server" && cargo build --release --locked --bin moonfire-nvr --features rusqlite/bundled)
(cd "$root" && CGO_ENABLED=0 go build -trimpath -buildvcs=false -ldflags='-s -w' -o "$output/evernvr" .)
install -m 755 "$CARGO_TARGET_DIR/release/moonfire-nvr" "$output/moonfire-nvr"
install -m 644 "$checkout/LICENSE.txt" "$output/LICENSE-Moonfire.txt"
install -m 644 "$root/LICENSE" "$output/LICENSE-everNVR.txt"
