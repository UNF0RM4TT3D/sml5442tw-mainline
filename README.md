# SML-5442TW (O2 / SmartLabs) — SD card mainline Linux

> [!NOTE]
> **Upozornění / Disclaimer:** Tento projekt je téměř výhradně výsledkem
> generativní AI (Claude Code, Anthropic s vlastím modelem GLM-5.3).
> Lidský podíl spočívá v zadání, fyzickém zapojení a testování hardwaru.
> This project is nearly entirely AI-generated (Claude Code, Anthropic with custom model GLM-5.3).
> The human contribution was direction, hardware setup and testing.

> [!NOTE]
> Při vývoji byl STB na Android 10, těsně po přechodu STB na Android.
> Novější verze OS můžou být nekompatibilní, pokud se tak stane, otevřete issue.
> During development, the STB was on Android 10, specifically right after migration to Android.
> Newer OS versions could be incompatible, if that's the case, please open an issue.
[English version](#Installation)

Postup, jak na set-top-boxu SmartLabs SML-5442TW (Amlogic S905D, O2 TV)
spustit mainline Linux (Armbian, jádro 6.18/7.3) z SD karty — **bez zápisu
do eMMC, bez UART, bez USB A-A kabelu**. Zaváděcí řetězec na eMMC zůstává
intactní; po vyjmutí karty box nabootuje zpět původní Android TV.

## Instalace

1. Sestavte obraz karty (vyžaduje `curl`, `xz`, `mtools` a `mkimage`):

   ```sh
   ./build-sd.sh current   # Armbian trixie, stabilní jádro 6.18 (minimal)
   ./build-sd.sh edge      # Armbian trixie, edge jádro 7.3 (server)
   ```

   Skript stáhne oficiální obraz Armbian aml-s9xx-box, do jeho FAT oddílu
   doplní zaváděcí soubory pro tento box a vznikne `sml5442tw-sdboot-*.img`.

2. Zapište obraz na kartu (min. 4 GB; příklad `/dev/sdX`):

   ```sh
   sudo dd if=sml5442tw-sdboot-*.img of=/dev/sdX bs=4M conv=fsync status=progress && sync
   ```

3. Vložte kartu do boxu.

4. **Držte tlačítko na přední straně** při zapojování napájení a držte,
   **dokud levá LED nezačne blikat oranžově** (cca 10 s). Pak pusťte.

5. Box nabootuje Armbian přímo z karty. Přihlášení: **root / 1234**
   (při prvním přihlášení systém vyzve ke změně hesla).

Hotovo — box běží jako běžný mainline ARM64 Linux: ethernet na desce,
HDMI, eMMC i SD slot.

## Volitelné: automatický boot z karty

Standardně se boot z SD spouští tlačítkem (viz krok 4). Chcete-li, aby box
bootoval z karty při každém zapnutí bez tlačítka, spusťte po nabootování:

```sh
sh /boot/install-autoboot.sh
```

Skript CRC-kontrolovaně zapíše `bootcmd` (SD karta první, Android jako
záloha) do prostředí zaváděče. Pozor: **tovární reset v Androidu tuto
úpravu smaže** — recept s tlačítkem ale funguje vždy, na jakémkoli stavu.

## Důležité: ochrana proti aktualizacím

Balík `armbian-bsp-cli-aml-s9xx-box-current` obsahuje vlastní
`/boot/aml_autoscript` a **při každém aktualizačním upgradu přepíše ten
náš** — box pak po aktualizaci zase bootoval Android. Proto hned po
prvním nabootování spusťte jednou:

```sh
sh /boot/bootkit-protect.sh
```

Skript nainstaluje dpkg-diverty (aktualizace balíku už náš soubor
nepřepíše), záložní kopie boot souborů a opravný háček, který po každé
aktualizaci (apt/jádro/initramfs) řetězec zkontroluje a případně obnoví.

## Řešení problémů

- **Box nabootuje Android** — držte tlačítko déle; orientační signál je
  oranžové blikání levé LED.
- **Boot zasekne na začátku, když je box napájen přes USB A-A kabel**
  (dwc2 soft-reset hang → RCU stall): odpojte kabel a bootujte normálně.
  Nouzově lze do `extlinux.conf` přidat `cpufreq.off=1`.
- Seriová konzole (ladění): 115200 8N1 na uart_AO (testovací body na
  desce), mainline = `ttyAML0`.

---

# SML-5442TW (O2 / SmartLabs) — mainline Linux from the SD card

How to run mainline Linux (Armbian, kernel 6.18/7.3) from an SD card on the
SmartLabs SML-5442TW set-top box (Amlogic S905D, O2 TV) — **without writing
to eMMC, without UART, without a USB A-A cable**. The bootloader chain on
eMMC stays intact; remove the card and the box boots its original Android TV.

## Installation

1. Build the card image (needs `curl`, `xz`, `mtools` and `mkimage`):

   ```sh
   ./build-sd.sh current   # Armbian trixie, stable kernel 6.18 (minimal)
   ./build-sd.sh edge      # Armbian trixie, edge kernel 7.3 (server)
   ```

   The script downloads the official Armbian aml-s9xx-box image, patches its
   FAT partition with the boot files for this box, and produces
   `sml5442tw-sdboot-*.img`.

2. Write the image to a card (>= 4 GB; example `/dev/sdX`):

   ```sh
   sudo dd if=sml5442tw-sdboot-*.img of=/dev/sdX bs=4M conv=fsync status=progress && sync
   ```

3. Put the card in the box.

4. **Hold the face button** while plugging in power, and keep holding
   **until the left LED starts flashing orange** (~10 s). Then let go.

5. The box boots Armbian straight from the card. Login: **root / 1234**
   (first login will prompt for a password change).

## Optional: boot the card automatically

By default the SD boot is triggered by the button (step 4). To make every
power-up boot the card without the button, run after booting:

```sh
sh /boot/install-autoboot.sh
```

It CRC-verifies and writes `bootcmd` (SD card first, Android as fallback)
into the bootloader environment. Note: **an Android factory reset wipes this
hook** — the button recipe always works regardless.

## Important: survive OS updates

The `armbian-bsp-cli-aml-s9xx-box-current` package ships its own
`/boot/aml_autoscript` and **overwrites ours on every package upgrade** —
without protection the box falls back to Android after an update. So run
once, right after the first boot:

```sh
sh /boot/bootkit-protect.sh
```

It installs dpkg diversions (package upgrades can no longer overwrite our
files), canonical backup copies, and a repair hook that verifies and
restores the chain after every apt / kernel / initramfs update.

## Troubleshooting

- **Box boots Android** — hold the button longer; the orange flashing of
  the left LED is the signal you held long enough.
- **Boot wedges early while the box is back-fed through a USB A-A cable**
  (dwc2 soft-reset hang → RCU stall): unplug the cable and boot normally.
  As a workaround, `cpufreq.off=1` can be added to `extlinux.conf`.
- Serial console (debugging): 115200 8N1 on uart_AO (test pads on the
  board), mainline console is `ttyAML0`.

## How it works

```
power-on → Amlogic ROM → encrypted stock boot0/boot1 (untouched)
  → SmartLabs U-Boot 2015.01
       stock preboot: face button held ~3 s  →  run update
       (usb_burning → sdc_burning → recovery_from_sdcard)
  → fatload aml_autoscript from SD p1 (FAT) + autoscr
  → kit script: load DTB to 0x8000000, set fdtaddr (rsvmem requirement),
     load uboot.uimg, `bootm ${loadaddr} - 0x8000000`
  → mainline U-Boot (sml5442tw DT)  →  extlinux.conf on the FAT
  → kernel → Armbian rootfs on SD p2 (ext4)
```

Key details are documented in `docs/findings.md`. The stock bootloader's
`bootm` routes arm64 kernel uImages into its `booti` handler, which
relocates `text_offset=0` payloads to address 0x0 and faults — so the
chainloaded mainline U-Boot is rebuilt with `LINUX_KERNEL_IMAGE_HEADER`
(arm64 Image header, `text_offset=0x1000000`, entry `b reset`), which makes
`dst == ep` and skips the relocation. See `uboot/` for the patch, defconfig
and build script; `kit/` carries the prebuilt artifacts.

## Repository layout

- `build-sd.sh` — download Armbian aml-s9xx-box image + patch → SD image
- `patch-image.sh` — patch any Armbian aml-s9xx-box image (generic)
- `kit/` — `aml_autoscript` (+ source), `uboot.uimg` (prebuilt mainline
  U-Boot payload), `install-autoboot.sh`, `bootkit-protect.sh` (survive
  OS updates)
- `uboot/` — U-Boot patch, board defconfig, dtsi, `build.sh` (rebuild from
  source; needs an aarch64 cross toolchain and `mkimage`)
- `tools/` — `amlcmd.py` (U-Boot shell over the stock USB burn protocol),
  `amlwrite.py` (RAM writer over the same protocol; needs `pyamlboot`)
- `docs/findings.md` — full reverse-engineering notes

## Licence

Unless stated otherwise, this repository's original content is licensed
**GPL-3.0-or-later** (see `LICENSE`). Exceptions and inherited licences:

- `uboot/` and `kit/uboot.uimg` — derived from upstream **U-Boot**
  (**GPL-2.0-or-later**); redistributed under the same terms (which also
  permits GPLv3). `uboot/build.sh` reproduces the shipped binary from the
  pinned upstream tree.
- `tools/amlwrite.py` depends on **pyamlboot** at runtime
  (Apache-2.0 OR MIT, GPLv3-compatible).
