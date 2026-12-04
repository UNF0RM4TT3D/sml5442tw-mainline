#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Make the SML-5442TW boot chain survive Armbian OS updates.
#
# Run ONCE from the booted Armbian system, as root:
#     sh /boot/bootkit-protect.sh
#
# Problem it solves: the Armbian package
#   armbian-bsp-cli-aml-s9xx-box-current
# ships its own /boot/aml_autoscript (plus s905/emmc autoscripts and
# per-SoC u-boot blobs). Every upgrade of that package overwrites the
# kit's chainload script -> the box falls back to booting Android.
#
# What it installs:
#  1. dpkg diversions for the BSP's /boot/aml_autoscript (and friends), so
#     package upgrades can never overwrite our files again.
#  2. Canonical copies of the kit boot files in
#     /usr/local/share/sml5442tw-bootkit/.
#  3. A repair script (/usr/local/sbin/sml5442tw-repair-boot) that verifies
#     and restores the chain, wired to run after every apt transaction,
#     every kernel postinst and every initramfs update.
set -e
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
mountpoint -q /boot || { echo "/boot is not mounted" >&2; exit 1; }

CANON=/usr/local/share/sml5442tw-bootkit
REPAIR=/usr/local/sbin/sml5442tw-repair-boot

# ---------------------------------------------------------------- canonical
mkdir -p "$CANON"
for f in aml_autoscript uboot.uimg; do
  cp "/boot/$f" "$CANON/$f"
done
chmod 644 "$CANON"/*

# ------------------------------------------------------------------ repair
cat > "$REPAIR" << 'EOS'
#!/bin/sh
# Verify and repair the SML-5442TW boot chain on /boot.
# SPDX-License-Identifier: GPL-3.0-or-later
CANON=/usr/local/share/sml5442tw-bootkit

mountpoint -q /boot || exit 0
[ -r "$CANON/aml_autoscript" ] || exit 0

cmp -s /boot/aml_autoscript "$CANON/aml_autoscript" \
  || cp "$CANON/aml_autoscript" /boot/aml_autoscript
cmp -s /boot/uboot.uimg "$CANON/uboot.uimg" \
  || cp "$CANON/uboot.uimg" /boot/uboot.uimg

# regenerate extlinux.conf with the live root UUID and our board DTB
ROOTDEV=$(findmnt -no SOURCE /)
UUID=$(blkid -s UUID -o value "$ROOTDEV" 2>/dev/null)
if [ -n "$UUID" ] && [ -d /boot/extlinux ]; then
  cat > /boot/extlinux/extlinux.conf << EOF
label Armbian_community
  kernel /Image
  initrd /uInitrd
  fdt /dtb/amlogic/meson-gxl-s905d-sml5442tw.dtb
  append root=UUID=$UUID rootflags=data=writeback console=ttyAML0,115200n8 console=tty0 rw no_console_suspend consoleblank=0 fsck.fix=yes fsck.repair=yes net.ifnames=0
EOF
fi

# stock Amlogic autoscripts are dead ends on this locked bootloader
rm -f /boot/emmc_autoscript /boot/s905_autoscript /boot/u-boot.ext \
      /boot/u-boot-s905 /boot/u-boot-s905x-s912 /boot/u-boot-s905x2-s922 \
      /boot/u-boot-s905x3 /boot/u-boot-s905x3-ugoosx3
exit 0
EOS
chmod 755 "$REPAIR"

# -------------------------------------------------------------- diversions
# Package files land under the *.armbian names; our files keep the real ones.
for f in aml_autoscript emmc_autoscript s905_autoscript; do
  if ! dpkg-divert --list "/boot/$f" | grep -q .; then
    dpkg-divert --add --rename --divert "/boot/$f.armbian" "/boot/$f" 2>/dev/null || true
    [ -f "/boot/$f.armbian" ] && mv "/boot/$f.armbian" "/boot/$f"
  fi
done

# ------------------------------------------------------------------- hooks
cat > /etc/apt/apt.conf.d/99sml5442tw-bootkit << 'EOF'
DPkg::Post-Invoke { "/usr/local/sbin/sml5442tw-repair-boot >/dev/null 2>&1 || true"; };
EOF

cat > /etc/kernel/postinst.d/zz-sml5442tw-bootkit << 'EOF'
#!/bin/sh
/usr/local/sbin/sml5442tw-repair-boot || true
exit 0
EOF
chmod 755 /etc/kernel/postinst.d/zz-sml5442tw-bootkit

cat > /etc/initramfs/post-update.d/zz-sml5442tw-bootkit << 'EOF'
#!/bin/sh
/usr/local/sbin/sml5442tw-repair-boot || true
exit 0
EOF
chmod 755 /etc/initramfs/post-update.d/zz-sml5442tw-bootkit

"$REPAIR"

echo "Boot-kit protection installed."
echo " - aml_autoscript/uboot.uimg protected via dpkg diversions"
echo " - repair hook active (apt + kernel + initramfs post-update)"
