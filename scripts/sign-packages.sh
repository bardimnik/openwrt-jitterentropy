#!/usr/bin/env bash
# Sign built .apk packages with a private key, using the apk tool of the SDK.
#
#   scripts/sign-packages.sh --sdk <sdk-dir> --key <private-key.pem> <file.apk>...
#
# The packages are signed in place and are then checked against the public key
# that belongs to the private key. apk accepts a signed package without
# --allow-untrusted only on a system where that public key is installed; on
# OpenWrt it is a file in /etc/apk/keys/.
set -euo pipefail

usage() {
	echo "usage: $0 --sdk <sdk-dir> --key <private-key.pem> <file.apk>..." >&2
	exit 2
}

sdk=""
key=""
while [ $# -gt 0 ]; do
	case "$1" in
	--sdk) [ $# -ge 2 ] || usage; sdk=$2; shift 2 ;;
	--key) [ $# -ge 2 ] || usage; key=$2; shift 2 ;;
	--) shift; break ;;
	-*) usage ;;
	*) break ;;
	esac
done
[ -n "$sdk" ] && [ -n "$key" ] && [ $# -gt 0 ] || usage

apk="$sdk/staging_dir/host/bin/apk"
[ -x "$apk" ] || { echo "apk tool not found: $apk" >&2; exit 1; }
[ -s "$key" ] || { echo "key file not found: $key" >&2; exit 1; }
command -v openssl >/dev/null || { echo "openssl is required to derive the public key" >&2; exit 1; }

# --allow-untrusted is required: the packages are unsigned until this step, and
# without it apk adbsign refuses the file and leaves it truncated.
for file in "$@"; do
	# One file per call: given several files, apk adbsign signs only the first
	# one and still exits with status 0.
	"$apk" adbsign --allow-untrusted --sign-key "$key" "$file"
done

# Check the result with the matching public key. apk resolves a relative keys
# directory against the system root, so an absolute path is used.
keys=$(mktemp -d)
trap 'rm -rf "$keys"' EXIT
openssl pkey -in "$key" -pubout -out "$keys/signing-key.pem"
for file in "$@"; do
	"$apk" verify --keys-dir "$keys" "$file"
done
echo "signed and verified: $*"
