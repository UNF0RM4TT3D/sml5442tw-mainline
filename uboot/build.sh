#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Rebuild kit/uboot.uimg from source: mainline U-Boot for the
# SmartLabs SML-5442TW (Amlogic S905D / Meson GXL).
#
# Needs: git, aarch64 cross toolchain (aarch64-linux-gnu- or similar),
# mkimage (u-boot-tools). On hosts with OpenSSL >= 4 the FIT-signature host
# tools cannot link (ENGINE API removed), so the libcrypto host-tools are
# disabled below - they are not needed for this payload.
#
# UBOOT_REF pins the upstream tree the shipped kit/uboot.uimg was built
# from (exact commit). Override with a tag, e.g. UBOOT_REF=v2027.01-rc3.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE/../kit/uboot.uimg}
CROSS=${CROSS:-aarch64-linux-gnu-}
UBOOT_REF=${UBOOT_REF:-55e5c6c34c519947641c3a02e449f09a6c5e8fad}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "[*] fetching U-Boot @ $UBOOT_REF"
mkdir "$TMP/u-boot"
cd "$TMP/u-boot"
git init -q
git remote add origin https://github.com/u-boot/u-boot
git fetch -q --depth 1 origin "$UBOOT_REF"
git checkout -q FETCH_HEAD

echo "[*] applying patch + board files"
git apply "$HERE/0001-meson-enable-arm64-kernel-image-header.patch"
cp "$HERE/sml5442tw_defconfig" configs/
cp "$HERE/meson-gxl-s905d-sml5442tw-u-boot.dtsi" arch/arm/dts/

echo "[*] configuring"
make O=out sml5442tw_defconfig >/dev/null
# host-tools workaround for OpenSSL >= 4 (no ENGINE API)
./scripts/config -d TOOLS_KWBIMAGE -d TOOLS_LIBCRYPTO -d TOOLS_FIT_SIGNATURE
make CROSS_COMPILE="$CROSS" O=out olddefconfig >/dev/null

echo "[*] building ($(nproc) jobs)"
make CROSS_COMPILE="$CROSS" O=out -j"$(nproc)" 2>&1 | tail -2

echo "[*] wrapping as arm64 kernel uImage"
mkimage -A arm64 -O linux -T kernel -C none -a 0x1000000 -e 0x1000000 \
        -n "sml5442tw-uboot" -d out/u-boot.bin "$OUT"
echo "[*] DONE: $OUT"
