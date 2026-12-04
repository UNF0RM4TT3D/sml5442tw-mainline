echo "=== SML-5442TW: chainload mainline u-boot from SD (v5) ==="
setenv fdtaddr 0x8000000
setenv dtb_mem_addr 0x8000000
if fatload mmc 0 0x8000000 dtb/amlogic/meson-gxl-s905d-sml5442tw.dtb; then
  if fatload mmc 0 ${loadaddr} uboot.uimg; then
    echo "jumping to mainline u-boot"
    bootm ${loadaddr} - 0x8000000
  fi
fi
echo "!!! chainload failed, falling through to stock flow"
