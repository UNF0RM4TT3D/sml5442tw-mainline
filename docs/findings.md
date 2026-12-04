# Reverse-engineering findings: SmartLabs SML-5442TW

Operator IPTV set-top box for O2 TV (Czechia). Amlogic **S905D** (Meson
GXL, 4x Cortex-A53, 2 GB DDR4), 7.28 GiB eMMC (boot0/boot1/rpmb), SD slot,
internal RMII ethernet PHY, uart_AO test pads (115200 8N1), one face button
(GPIOAO_2). Sold locked-down; this documents what the stock firmware does
and how mainline Linux is booted from the SD card without touching eMMC.

## Firmware / lockdown inventory

- Boot chain at rest is **encrypted** (SmartLabs AES level-3 style):
  the `bootloader` partition, boot0 and boot1 dumps are high-entropy;
  the ROM/BL2 decrypts via fused keys. **boot0/boot1 cannot be replaced**
  with a third-party FIP — the box would only ever enter ROM burn mode.
- Stock U-Boot is 2015.01-based (SmartLabs 2023 build, ident `braun`),
  serial console output works but the useful commands are compiled out:
  **no `go`**; `ums`/`fastboot` unreachable interactively (autoboot
  interrupt works: spam Enter during the 1 s window).
- Fastboot (`adb reboot bootloader`, gadget 18d1:0d02) is **locked**
  (secure:yes, unlocked:no); network adbd on TCP 5555 stays open (shell
  user only, build type `user`).
- The stock recovery boot enters the U-Boot-served **USB burn mode**
  (`InUsbBurn`, gadget 1b8e:c003, v2_burning/optimus protocol, DDR already
  initialized). This is the universal read/write channel — the ROM-level
  burn mode (button + A-A cable at power-on) is not required.

## The stock USB burn protocol (v2_burning / optimus)

Served by the stock U-Boot; host side implemented by tools/ here
(see also the open `update` tool from Amlogic, v1.7.2, and pyamlboot).

- Command channel: vendor control OUT bRequest 0x34 (AM_REQ_BULKCMD),
  wIndex=2, command string NUL-terminated as EP0 data; reply string on
  bulk IN 0x81 (512 bytes). Command **output goes to the serial console**,
  the USB reply only carries "success"/"failed:".
- Unknown commands fall through to U-Boot `run_command` → **full shell**.
- Data channel: `writeLargeMemory(addr, data)` = vendor control OUT
  bRequest 0x11 (AM_REQ_WR_LARGE_MEM), 16-byte {addr,len,0,0} EP0 data,
  then bulk OUT blocks (pyamlboot implements this). Uploads back to the
  host use the same chunked protocol (Amlogic `update mread`).
- Gotchas: **the first BULKCMD after enumeration eats 4 bytes** (send a
  throwaway `nop` first); the Amlogic `update` tool's `write` command is
  unreliable in some states (silently leaves RAM zeroed — always verify
  with `md`); a failed transfer request can wedge the buffer manager
  ("strLenBusy") — re-enter burn mode to clear.
- `amlmmc switch <dev> boot0|boot1|user` selects the eMMC hardware
  partition; `amlmmc read <partname> <addr> <off> <len>` reads from it.
  Raw eMMC partition names (u-boot view): bootloader, reserved, cache, env,
  logo, recovery, misc, dtbo, cri_data, param, boot, rsv, metadata,
  vbmeta, tee, vendor, odm, system, data.

## Stock boot flow and the SD hook

Stock env hooks (all present on default envs, i.e. after factory reset):

```
preboot: ... run upgrade_key; forceupdate; bcb uboot-command; run switch_bootmode
upgrade_key: if gpio input GPIOAO_2 (face button); then sleep 3;
             if still held → run update
update: run usb_burning; run sdc_burning;
        if mmcinfo; then run recovery_from_sdcard; fi;
        if usb start 0; then run recovery_from_udisk; fi;
        run recovery_from_flash
recovery_from_sdcard: fatload mmc 0 ${loadaddr} aml_autoscript → autoscr
                       (then recovery.img / dtb.img if no script)
```

So the face button (held until the left LED flashes orange — that blinking
is the update flow's own optimus_led indicator) drives the stock machinery
into `recovery_from_sdcard`, which executes `aml_autoscript` from the SD
card's FAT partition. **No USB cable, no UART, no adb needed.**

`usb_burning` only blocks when a host actually talks to the gadget; with
nothing connected the flow falls through to the SD scan.

## Boot quirks that shape the kit

1. The stock `bootm` routes "AArch64 Linux Kernel" uImages into its
   `booti` handler, which checks the arm64 Image magic and then
   **relocates the payload to bi_dram[0].start + text_offset**. Mainline
   kernels have text_offset=0 → the payload is moved to address 0x0 →
   data abort. Therefore the chainloaded payload is a **mainline U-Boot
   rebuilt with CONFIG_LINUX_KERNEL_IMAGE_HEADER** so that it *is* a valid
   arm64 Image whose `text_offset` equals its own load address:
   dst == ep, the relocation is skipped, and code0 (`b reset`) branches
   into U-Boot at its linked address. From there mainline U-Boot runs its
   own extlinux boot from the same FAT partition.
2. The stock bootm calls Amlogic `rsvmem` first, which reads env
   **`fdtaddr`** (not `dtb_mem_addr` as the older sources do) and requires
   a valid FDT at that address or it aborts. The kit script loads the
   board DTB to 0x8000000 and sets `fdtaddr`/`dtb_mem_addr` accordingly.
3. `bootm ${loadaddr} - 0x8000000` (placeholder '-' for no initrd) is
   accepted by this build.
4. Mainline GXL cpufreq/thermal use SCPI to the resident BL31 and work
   fine (ondemand governor scales normally). The early-boot RCU stall we
   first blamed on SCPI was actually caused by **back-powering the box
   through the USB A-A cable** (dwc2 soft-reset hang); with a normal power
   supply there is nothing to work around.
5. In mainline Linux the Amlogic partition table is not parsed: eMMC has
   no partition nodes; the env area is at raw sector 2531328 (Android-10
   layout). The auto-boot hook (`install-autoboot.sh`) patches `bootcmd`
   there as: `run recovery_from_sdcard; run sml_usbboot; run storeboot`
   (SD first, stock Android fallback), CRC-guarded. An Android factory
   reset rewrites the env partition and removes the hook.

## Memory map used by the kit script

```
${loadaddr}=0x1080000   aml_autoscript + uImage payload
0x8000000               board DTB (fdtaddr / dtb_mem_addr)
0x1000000 (=TEXT_BASE)  mainline U-Boot after the bootm jump
```

## U-Boot build specifics

- `configs/sml5442tw_defconfig`: based on the Khadas VIM GXL config,
  DT switched to the in-tree upstream `meson-gxl-s905d-sml5442tw.dtb`,
  FIT signature options dropped (host toolchain with OpenSSL >= 4 has no
  ENGINE API; also disable `TOOLS_LIBCRYPTO` host options).
- `LNX_KRNL_IMG_TEXT_OFFSET_BASE = 0` (Meson DRAM starts at 0) so the
  Image header's TEXT_OFFSET equals CONFIG_TEXT_BASE.
- Host tools: `scripts/config -d TOOLS_KWBIMAGE -d TOOLS_LIBCRYPTO
  -d TOOLS_FIT_SIGNATURE` then `make olddefconfig` before building.
- The kit's `uboot.uimg` = `u-boot.bin` wrapped with
  `mkimage -A arm64 -O linux -T kernel -C none -a 0x1000000 -e 0x1000000`.
- Rebuild from source with `uboot/build.sh`.

## Tooling notes (tools/)

- `amlcmd.py "cmd"` — send a U-Boot command over the burn gadget; reply on
  stdout, command output on the serial console.
- `amlwrite.py <file> <addr>` — RAM writer (pyamlboot writeLargeMemory).
- `install-autoboot.sh` — run from booted Armbian; CRC-verifies then
  patches the stock env (see above).

## OS updates and the boot chain (and how the kit survives them)

Armbian's `armbian-bsp-cli-aml-s9xx-box-current` package ships its own
`/boot/aml_autoscript`, `emmc_autoscript`, `s905_autoscript` and per-SoC
`u-boot-s905*` blobs. On every upgrade of that package, dpkg deploys them
straight onto the FAT boot partition, silently overwriting the kit's
`aml_autoscript` — the box then falls through to booting Android, while
the rest of the chain (uboot.uimg, extlinux.conf, new kernel) is intact
and kernel updates themselves are harmless (the chain is kernel-version
agnostic).

`kit/bootkit-protect.sh` (run once after first boot) fixes this with:

- **dpkg diversions** for `/boot/aml_autoscript`, `/boot/emmc_autoscript`
  and `/boot/s905_autoscript`: package upgrades now write to
  `*.armbian` names and never touch our files;
- canonical copies of the kit files in `/usr/local/share/sml5442tw-bootkit/`;
- a repair hook (`/usr/local/sbin/sml5442tw-repair-boot`) wired into
  `apt.conf.d` (DPkg::Post-Invoke), `/etc/kernel/postinst.d/` and
  `/etc/initramfs/post-update.d/` that verifies `aml_autoscript` /
  `uboot.uimg`, regenerates `extlinux.conf` with the live root UUID and
  the SML-5442TW DTB, and removes the stock autoscript dead weight.
