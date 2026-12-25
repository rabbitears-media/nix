#!/usr/bin/env bash
# Prints the version of the latest server release.
set -euo pipefail
url="$(curl --fail --silent --show-error --location --head --output /dev/null \
  --write-out '%{url_effective}' https://github.com/rabbitears-media/server/releases/latest)"
version="${url##*/tag/v}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "unexpected latest release URL: $url" >&2; exit 1; }
echo "$version"
