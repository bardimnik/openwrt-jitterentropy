#!/usr/bin/env bash
# Build the jitterentropy package with an unpacked OpenWrt SDK.
#
#   scripts/build-package.sh --sdk <sdk-dir> --out <out-dir> [--package <package-dir>]
#
# The package is copied into <sdk-dir>/package/jitterentropy and built there.
# The result is copied to <out-dir>/jitterentropy-<version>-<arch>.apk, where
# <arch> is the OpenWrt architecture name of the SDK. When GITHUB_OUTPUT is
# set, "arch", "version" and "file" are appended to it.
set -euo pipefail

usage() {
	echo "usage: $0 --sdk <sdk-dir> --out <out-dir> [--package <package-dir>]" >&2
	exit 2
}

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
sdk=""
out=""
package="$root/utils/jitterentropy"

while [ $# -gt 0 ]; do
	case "$1" in
	--sdk) [ $# -ge 2 ] || usage; sdk=$2; shift 2 ;;
	--out) [ $# -ge 2 ] || usage; out=$2; shift 2 ;;
	--package) [ $# -ge 2 ] || usage; package=$2; shift 2 ;;
	*) usage ;;
	esac
done
[ -n "$sdk" ] && [ -n "$out" ] || usage
[ -f "$sdk/rules.mk" ] || { echo "not an unpacked OpenWrt SDK: $sdk" >&2; exit 1; }
[ -f "$package/Makefile" ] || { echo "not a package directory: $package" >&2; exit 1; }

# The SDK refuses to build with any other umask.
umask 022
mkdir -p "$out"
sdk=$(cd "$sdk" && pwd)
out=$(cd "$out" && pwd)

# file(1) prints the bytes of a non-ASCII path as octal escapes. The rstrip.sh of
# the SDK then hands sstrip a path that does not exist, the error is not
# reported, and the binaries in the package stay unstripped.
case "$sdk" in
*[![:ascii:]]*)
	echo "warning: the SDK path contains characters outside ASCII: $sdk" >&2
	echo "warning: the SDK will not strip the binaries it builds there; build packages for a release from an ASCII-only path" >&2
	;;
esac

rm -rf "$sdk/package/jitterentropy"
cp -r "$package" "$sdk/package/jitterentropy"

# A fresh SDK has no .config. Without a closed stdin, "make defconfig" opens the
# interactive menuconfig and never returns.
cd "$sdk"
make defconfig </dev/null
make package/jitterentropy/{clean,compile} </dev/null

apk=$(ls -t "$sdk"/bin/packages/*/base/jitterentropy-*.apk 2>/dev/null | head -n 1)
[ -n "$apk" ] || { echo "no package was built in $sdk/bin/packages" >&2; exit 1; }
# .../bin/packages/<arch>/base/jitterentropy-<version>.apk
arch=$(basename "$(dirname "$(dirname "$apk")")")
name=$(basename "$apk" .apk)
version=${name#jitterentropy-}
dest="$out/$name-$arch.apk"
cp "$apk" "$dest"
echo "built $dest"

if [ -n "${GITHUB_OUTPUT:-}" ]; then
	printf 'arch=%s\nversion=%s\nfile=%s\n' "$arch" "$version" "$dest" >> "$GITHUB_OUTPUT"
fi
