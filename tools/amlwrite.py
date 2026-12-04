#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Write a file to the RAM of an Amlogic box sitting in the stock U-Boot's
USB burn mode (v2_burning/optimus, served over the WorldCup gadget
1b8e:c003 with DDR already initialized), using the AM_REQ_WR_LARGE_MEM
protocol.

Deps: pip install pyamlboot pyusb
Usage: amlwrite.py <file> <addr_hex>

Note: the first BULKCMD after gadget enumeration eats 4 bytes — send a
throwaway command first, e.g.: amlcmd.py "nop"
"""
import sys

from pyamlboot import pyamlboot

path, addr = sys.argv[1], int(sys.argv[2], 16)

with open(path, "rb") as f:
    data = f.read()

soc = pyamlboot.AmlogicSoC()
soc.writeLargeMemory(addr, data, blockLength=512, appendZeros=True)
print(f"wrote {len(data)} bytes to 0x{addr:x}")

# verify first 16 bytes via a shell md (output on the serial console)
import usb.core

dev = usb.core.find(idVendor=0x1B8E, idProduct=0xC003)
cmd = f"md {addr:#x} 0x4".encode() + b"\x00"
try:
    dev.ctrl_transfer(0x40, 0x34, len(cmd), 2, cmd)
except usb.core.USBError:
    pass
try:
    reply = dev.read(0x81, 512, timeout=5000)
    print(reply.tobytes().split(b"\x00")[0].decode(errors="replace"))
except usb.core.USBError as e:
    print(f"<reply read failed: {e}>")
