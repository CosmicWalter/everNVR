#!/bin/sh
set -eu
stage=$1 output=$2 version=$3
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir -p "$output"
install -d "$root/usr/local/lib/evernvr" "$root/usr/local/bin"
install -m 755 "$stage/evernvr" "$stage/moonfire-nvr" "$root/usr/local/lib/evernvr/"
install -m 644 "$stage"/LICENSE-*.txt "$root/usr/local/lib/evernvr/"
ln -s ../lib/evernvr/evernvr "$root/usr/local/bin/evernvr"
install -m 755 "$dir/evernvr-setup" "$root/usr/local/bin/"
pkgbuild --root "$root" --identifier io.evernvr.host --version "$version" --install-location / "$output/everNVR-$version-macos-$(uname -m).pkg"
