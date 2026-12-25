#!/usr/bin/env bash
# Points sources.json at a server release, the latest by default, and
# recomputes every hash in it. Needs curl, jq and nix with flakes.
#   scripts/update.sh [version]
set -euo pipefail
cd "$(dirname "$0")/.."

repo=https://github.com/rabbitears-media/server
version="${1:-$(scripts/latest.sh)}"
fake=sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=

sums="$(curl --fail --silent --show-error --location "$repo/releases/download/v$version/SHA256SUMS")"
binary() {
  local hex
  hex="$(awk -v f="rabbit-ears-server-v$version-$1.tar.gz" '$2 == f { print $1 }' <<<"$sums")"
  [ -n "$hex" ] || { echo "no $1 archive in v$version's SHA256SUMS" >&2; exit 1; }
  nix hash convert --hash-algo sha256 --to sri "$hex"
}

# Assigned first: a failure inside an argument's $(...) would not stop the
# script.
x86_64_linux="$(binary linux-amd64)"
aarch64_linux="$(binary linux-arm64)"
aarch64_darwin="$(binary darwin-arm64)"
jq --arg version "$version" --arg fake "$fake" \
  --arg x86_64_linux "$x86_64_linux" \
  --arg aarch64_linux "$aarch64_linux" \
  --arg aarch64_darwin "$aarch64_darwin" \
  '.version = $version
   | .srcHash = $fake | .npmDepsHash = $fake | .vendorHash = $fake
   | .binaries = {"x86_64-linux": $x86_64_linux, "aarch64-linux": $aarch64_linux, "aarch64-darwin": $aarch64_darwin}' \
  sources.json >sources.json.new
mv sources.json.new sources.json

# Each fixed-output derivation is built with the fake hash; nix reports the
# real one. They go in order, each depending on the one before.
fill() {
  local key="$1" attr="$2" out got
  out="$(nix build --no-link ".#rabbit-ears.$attr" 2>&1 || true)"
  got="$(sed -n 's/^ *got: *//p' <<<"$out" | tail -n 1)"
  [ -n "$got" ] || { printf '%s\n' "$out" >&2; echo "no hash for $key" >&2; exit 1; }
  jq --arg key "$key" --arg got "$got" '.[$key] = $got' sources.json >sources.json.new
  mv sources.json.new sources.json
}
fill srcHash src
fill npmDepsHash web.npmDeps
fill vendorHash goModules

echo "sources.json: rabbit-ears $version"
