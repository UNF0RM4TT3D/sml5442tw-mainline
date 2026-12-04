# U-Boot payload for the SML-5442TW chainload

Everything under `kit/uboot.uimg` and this directory derives from upstream
**U-Boot**, which is licensed **GPL-2.0-or-later**; the binary is a build of
upstream U-Boot (pinned in `build.sh`) plus this patch and board files, and
is redistributed under the same terms (GPL-2.0-or-later, which also permits
redistribution under GPLv3 as chosen for the rest of this repository).

- `0001-meson-enable-arm64-kernel-image-header.patch` — makes ARCH_MESON
  select `LINUX_KERNEL_IMAGE_HEADER` and defines Meson's
  `LNX_KRNL_IMG_TEXT_OFFSET_BASE` as 0, so the resulting `u-boot.bin` starts
  with a valid arm64 kernel Image header whose TEXT_OFFSET equals
  CONFIG_TEXT_BASE. This is what lets the stock Amlogic `bootm`/`booti`
  accept the payload without relocating it to address 0x0 (where it would
  fault on this locked-down bootloader).
- `sml5442tw_defconfig` — board config (Khadas VIM GXL base, upstream DT
  `meson-gxl-s905d-sml5442tw`, FIT-signature host tooling dropped).
- `meson-gxl-s905d-sml5442tw-u-boot.dtsi` — U-Boot glue for the in-tree
  upstream board DT (SPDX: GPL-2.0+ OR MIT, as the surrounding U-Boot DTs).
- `build.sh` — fetches the pinned upstream tree, applies the patch, builds
  and re-wraps `kit/uboot.uimg` (also serves as the corresponding-source
  build for the shipped binary).
