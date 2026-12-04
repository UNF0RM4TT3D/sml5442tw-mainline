#!/bin/bash
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Build an SML-5442TW (Amlogic S905D, O2/SmartLabs) SD-boot image from any
# Armbian aml-s9xx-box image (current/edge, minimal/server).
#
# Usage: patch-image.sh <input.img|input.img.xz> [output.img]
#
# Patches the image's FAT boot partition with:
#   - aml_autoscript: chainloads mainline U-Boot via the stock vendor bootm
#   - uboot.uimg: mainline U-Boot wrapped in a valid arm64 kernel Image
#     header (defeats the vendor booti text_offset=0 relocation abort)
#   - extlinux/extlinux.conf: SML-5442TW DTB + this image's own root UUID
#   - install-autoboot.sh + README-sdboot.md
# Removes Armbian's own autoscripts (their saveenv installer / go-chainload
# paths are wrong for this box: `go` is compiled out of the locked U-Boot).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
KIT=$HERE/kit

IN=${1:?usage: patch-image.sh <input.img|img.xz> [output.img]}
OUT=${2:-$(dirname "$IN")/sml5442tw-sdboot-$(basename "${IN%.xz}" .img).img}

[ -f "$IN" ] || { echo "no such input: $IN"; exit 1; }
for f in "$KIT/aml_autoscript" "$KIT/uboot.uimg" "$KIT/install-autoboot.sh" "$KIT/bootkit-protect.sh"; do
  [ -f "$f" ] || { echo "missing kit file: $f"; exit 1; }
done

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

case "$IN" in
  *.xz) echo "[*] unpacking $IN"; xzcat "$IN" > "$TMP/base.img"; IN="$TMP/base.img" ;;
esac

echo "[*] copying to $OUT"
cp "$IN" "$OUT"

# Partition 1 (FAT boot) offset from the MBR, in bytes
OFF=$(python3 - "$OUT" << 'PYEOF'
import struct, sys
mbr = open(sys.argv[1], 'rb').read(512)
start, = struct.unpack('<I', mbr[446+8:446+12])
print(f'{start*512} {mbr[446+4]:x}')
PYEOF
)
OFF=${OFF%% *}
M="-i $OUT@@$OFF"
echo "[*] FAT partition at byte offset $OFF"

echo "[*] checking required stock files"
for f in Image uInitrd dtb/amlogic/meson-gxl-s905d-sml5442tw.dtb extlinux/extlinux.conf; do
  mdir $M ::/$f >/dev/null 2>&1 || { echo "ABORT: image is missing $f (not an aml-s9xx image with our DTB?)"; exit 1; }
done

echo "[*] parsing stock root UUID"
UUID=$(mtype $M ::/extlinux/extlinux.conf | grep -oE 'root=UUID=[-0-9a-f]+' | head -1 | cut -d= -f3)
[ -n "$UUID" ] || { echo "ABORT: could not parse root=UUID from stock extlinux.conf"; exit 1; }
echo "[*] root UUID: $UUID"

echo "[*] writing patched extlinux.conf"
cat > "$TMP/extlinux.conf" << EOF
label Armbian_community
  kernel /Image
  initrd /uInitrd
  fdt /dtb/amlogic/meson-gxl-s905d-sml5442tw.dtb
  append root=UUID=$UUID rootflags=data=writeback console=ttyAML0,115200n8 console=tty0 rw no_console_suspend consoleblank=0 fsck.fix=yes fsck.repair=yes net.ifnames=0
EOF
# NOTE: if a box wedges in early boot WHILE back-fed through a USB A-A
# cable (dwc2 soft-reset hang, RCU stall), append " cpufreq.off=1".

echo "[*] patching FAT files"
mcopy -o $M "$KIT/aml_autoscript"       ::/aml_autoscript
mcopy -o $M "$KIT/uboot.uimg"           ::/uboot.uimg
mcopy -o $M "$TMP/extlinux.conf"        ::/extlinux/extlinux.conf
mcopy -o $M "$KIT/install-autoboot.sh"  ::/install-autoboot.sh
mcopy -o $M "$KIT/bootkit-protect.sh"   ::/bootkit-protect.sh

# remove stock Amlogic autoscripts (wrong for this locked U-Boot)
for f in emmc_autoscript s905_autoscript u-boot.ext; do
  mdel $M ::/$f 2>/dev/null || true
done

echo "[*] verifying"
mtype $M ::/aml_autoscript | strings | grep -q "chainload mainline u-boot" || { echo "ABORT: aml_autoscript verify failed"; exit 1; }
mdir $M ::/uboot.uimg >/dev/null || { echo "ABORT: uboot.uimg verify failed"; exit 1; }
mtype $M ::/extlinux/extlinux.conf | grep -q "sml5442tw" || { echo "ABORT: extlinux verify failed"; exit 1; }
echo "[*] sha256"
sha256sum "$OUT"
echo "[*] DONE: $OUT"
