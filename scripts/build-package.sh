#!/usr/bin/env bash
# Build the jitterentropy package with an unpacked OpenWrt SDK.
#
#   scripts/build-package.sh --sdk <sdk-dir> --out <out-dir> [--package <package-dir>]
#
# The package is copied into <sdk-dir>/package/jitterentropy and built there.
# The result is copied to <out-dir>/jitterentropy-<version>-<arch>.apk, where
# <arch> is the OpenWrt architecture name of the SDK. When GITHUB_OUTPUT is
# set, "arch", "version" and "file" are appended to it.
#
# OPENWRT_BUILD_NO_NAMESPACE=1 disables the mount namespace described below.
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
package=$(cd "$package" && pwd)
sdk_real=$(cd "$sdk" && pwd -P)

# The package is copied over <sdk>/package/jitterentropy. A package directory
# that is this copy itself would be deleted before it is copied.
if [ "$(cd "$package" && pwd -P)" = "$sdk_real/package/jitterentropy" ]; then
	echo "--package must not be $sdk_real/package/jitterentropy: the copy would delete it" >&2
	exit 1
fi

# The SDK strips the binaries it packages with rstrip.sh, which takes the file
# names from the output of file(1). When the real path of the SDK contains
# characters outside ASCII, file(1) prints them as octal escapes, sstrip gets a
# file name that does not exist, the error is not reported, and the binaries
# stay unstripped. A symlink with an ASCII name does not help: the SDK uses the
# real path. When the system allows it, the build is therefore moved into a
# private mount namespace with the SDK bind-mounted at an ASCII-only path.
case "$sdk_real" in
*[![:ascii:]]*)
	if [ -z "${OPENWRT_BUILD_IN_NAMESPACE:-}" ] && [ -z "${OPENWRT_BUILD_NO_NAMESPACE:-}" ] &&
		unshare -m -r true 2>/dev/null; then
		mountpoint=$(mktemp -d "${TMPDIR:-/tmp}/openwrt-sdk.XXXXXXXX")
		export OPENWRT_BUILD_IN_NAMESPACE=1
		echo "note: the real path of the SDK contains characters outside ASCII; building in a private mount namespace" >&2
		exec unshare -m -r sh -c 'mount --bind "$1" "$2" && exec "$3" --sdk "$2" --out "$4" --package "$5"' \
			sh "$sdk_real" "$mountpoint" "$root/scripts/build-package.sh" "$out" "$package"
	fi
	echo "warning: the real path of the SDK contains characters outside ASCII: $sdk_real" >&2
	echo "warning: without a mount namespace the SDK does not strip the binaries it builds there" >&2
	;;
esac

if [ -n "${OPENWRT_BUILD_IN_NAMESPACE:-}" ]; then
	# Take the private mount down when the build is over. Leave the directory
	# first: a mount cannot be removed while it is the working directory.
	trap 'cd /; umount "$sdk" 2>/dev/null || true; rmdir "$sdk" 2>/dev/null || true' EXIT
fi

rm -rf "$sdk/package/jitterentropy"
cp -r "$package" "$sdk/package/jitterentropy"

# A fresh SDK has no .config. Without a closed stdin, "make defconfig" opens the
# interactive menuconfig and never returns.
cd "$sdk"
make defconfig </dev/null
# In its default verbosity the SDK reports a failed package without the reason
# ("Please re-run make with -j1 V=s"). A failed build is therefore repeated
# verbosely; with errexit the second make ends the script when it fails again.
if ! make package/jitterentropy/{clean,compile} </dev/null; then
	echo "build failed; repeating it with V=s to show the reason" >&2
	make package/jitterentropy/{clean,compile} </dev/null V=s
fi

# The newest package is the one just built. "|| true" keeps the error message
# below from being cut off by errexit.
apk=$(ls -t "$sdk"/bin/packages/*/base/jitterentropy-*.apk 2>/dev/null | head -n 1 || true)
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
