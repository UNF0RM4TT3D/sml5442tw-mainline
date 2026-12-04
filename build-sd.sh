#!/bin/bash
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Fetch an official Armbian aml-s9xx-box image and build the SML-5442TW
# SD-boot image from it.
#
# Usage:
#   ./build-sd.sh current   # trixie, stable kernel, minimal CLI
#   ./build-sd.sh edge      # trixie, edge kernel, server
#   ./build-sd.sh https://dl.armbian.com/aml-s9xx-box/<anything>   # custom
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)

case "${1:-}" in
  current) URL=https://dl.armbian.com/aml-s9xx-box/Trixie_current_minimal ;;
  edge)    URL=https://dl.armbian.com/aml-s9xx-box/Trixie_edge_server ;;
  http*)   URL=$1 ;;
  *) echo "usage: $0 current|edge|<url>" >&2; exit 1 ;;
esac

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

echo "[*] downloading $URL"
curl -sL -o "$WORK/armbian.img.xz" "$URL" -o "$WORK/armbian.img.xz.sha" "$URL.sha"

EXPECTED=$(cut -d' ' -f1 "$WORK/armbian.img.xz.sha")
GOT=$(sha256sum "$WORK/armbian.img.xz" | cut -d' ' -f1)
[ "$GOT" = "$EXPECTED" ] || { echo "ABORT: sha256 mismatch ($GOT != $EXPECTED)" >&2; exit 1; }
echo "[*] sha256 OK"

exec "$HERE/patch-image.sh" "$WORK/armbian.img.xz" "${2:-$HERE/sml5442tw-sdboot-$1.img}"
