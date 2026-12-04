#!/bin/sh
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Install the SD-first auto-boot hook on an O2 SmartLabs SML-5442TW (Android 10 layout).
# Run from the booted Armbian on the SD card, as root.
# Patches stock U-Boot env (eMMC raw sector 2531328) so EVERY power-up tries the
# SD card first, falling back to Android when the card is absent.
# A CRC check guards against unexpected partition layouts — it aborts untouched.
set -e
DEV=${1:-/dev/mmcblk1}
ENV_SECTOR=2531328   # 'env' partition per the aml table: sector 2531328, 64K env copy

python3 - "$DEV" "$ENV_SECTOR" << 'PYEOF'
import binascii, struct, subprocess, sys
dev, sector = sys.argv[1], int(sys.argv[2])
blob = subprocess.run(['dd', f'if={dev}', 'bs=512', f'skip={sector}',
                       'count=128'], capture_output=True).stdout
if len(blob) != 65536:
    sys.exit(f'ABORT: could not read env area from {dev}')
crc, = struct.unpack('<I', blob[:4])
if crc != (binascii.crc32(blob[4:65536]) & 0xffffffff):
    sys.exit(f'ABORT: env CRC mismatch at {dev}@{sector} — unexpected layout, NOT patched')
order, env = [], {}
for item in blob[4:65536].split(b'\x00'):
    if b'=' in item and item:
        k, v = item.split(b'=', 1)
        env[k] = v
        order.append(k)
if env.get(b'bootcmd') == b'run recovery_from_sdcard; run sml_usbboot; run storeboot':
    print('Hook already installed, nothing to do.')
    sys.exit(0)
env[b'bootcmd'] = b'run recovery_from_sdcard; run sml_usbboot; run storeboot'
data = b'\x00'.join(k + b'=' + env[k] for k in order if k in env) + b'\x00'
if len(data) > 65532:
    sys.exit('ABORT: env too large')
data = data.ljust(65532, b'\x00')
open('/tmp/env-new.bin', 'wb').write(struct.pack('<I', binascii.crc32(data) & 0xffffffff) + data)
print('env verified, patch prepared')
PYEOF

dd if=/tmp/env-new.bin of="$DEV" bs=512 seek="$ENV_SECTOR" conv=fsync
sync
echo "Auto-boot hook installed: every power-up now boots the SD card first."
echo "Remove the card any time to boot stock Android from eMMC."
