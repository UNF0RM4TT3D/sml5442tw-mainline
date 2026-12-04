#!/bin/bash
# Rebuild kit/uboot.uimg from source: mainline U-Boot for the
# SmartLabs SML-5442TW (Amlogic S905D / Meson GXL).
#
# Needs: git, aarch64 cross toolchain (aarch64-linux-gnu- or similar),
# mkimage (u-boot-tools). On hosts with OpenSSL >= 4 the FIT-signature host
# tools cannot link (ENGINE API removed), so the libcrypto host-tools are
# disabled below - they are not needed for this payload.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE/../kit/uboot.uimg}
CROSS=${CROSS:-aarch64-linux-gnu-}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "[*] cloning U-Boot"
git clone -q --depth 1 https://github.com/u-boot/u-boot "$TMP/u-boot"
cd "$TMP/u-boot"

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
