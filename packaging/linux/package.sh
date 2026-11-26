#!/bin/sh
set -eu
format=$1 stage=$2 output=$3 version=$4
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir -p "$output"
output=$(CDPATH= cd -- "$output" && pwd)
case "$(uname -m)" in x86_64) deb=amd64; rpm=x86_64;; aarch64|arm64) deb=arm64; rpm=aarch64;; *) exit 1;; esac
install -d "$root/tree/usr/lib/evernvr" "$root/tree/usr/lib/systemd/system" "$root/tree/usr/bin"
install -m 755 "$stage/evernvr" "$stage/moonfire-nvr" "$root/tree/usr/lib/evernvr/"
install -m 644 "$stage"/LICENSE-*.txt "$root/tree/usr/lib/evernvr/"
ln -s ../lib/evernvr/evernvr "$root/tree/usr/bin/evernvr"
install -m 755 "$dir/evernvr-setup" "$root/tree/usr/bin/"
install -m 644 "$dir/evernvr.service" "$root/tree/usr/lib/systemd/system/"
case "$format" in
  deb)
    mkdir "$root/tree/DEBIAN"
    cat > "$root/tree/DEBIAN/control" <<CONTROL
Package: evernvr
Version: $version
Architecture: $deb
Maintainer: CosmicWalter <189211877+CosmicWalter@users.noreply.github.com>
Depends: sqlite3, systemd, python3, passwd
Description: Local Moonfire camera recorder and everNVR dashboard
CONTROL
    cat > "$root/tree/DEBIAN/prerm" <<'PRERM'
#!/bin/sh
if [ "$1" = remove ]; then systemctl disable --now evernvr.service || true; fi
PRERM
    chmod 755 "$root/tree/DEBIAN/prerm"
    dpkg-deb --root-owner-group --build "$root/tree" "$output/evernvr_${version}_${deb}.deb"
    ;;
  rpm)
    for item in BUILD RPMS SOURCES SPECS SRPMS; do mkdir -p "$root/$item"; done
    cat > "$root/package.spec" <<SPEC
Name: evernvr
Version: $version
Release: 1
Summary: Local Moonfire camera recorder and everNVR dashboard
License: GPL-3.0-or-later
AutoReqProv: no
Requires: sqlite, systemd, python3, shadow-utils
%description
Local Moonfire camera recorder and everNVR dashboard.
%install
mkdir -p %{buildroot}
cp -a $root/tree/. %{buildroot}/
%preun
if [ "\$1" = 0 ]; then systemctl disable --now evernvr.service || :; fi
%files
/usr/bin/evernvr
/usr/bin/evernvr-setup
/usr/lib/evernvr
/usr/lib/systemd/system/evernvr.service
SPEC
    rpmbuild -bb --target "$rpm" --define "_topdir $root" "$root/package.spec"
    find "$root/RPMS" -name '*.rpm' -exec cp {} "$output/" \;
    ;;
  *) exit 2;;
esac
