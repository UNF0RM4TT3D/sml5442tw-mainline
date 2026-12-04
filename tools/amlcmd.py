#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Client for the Amlogic v2_burning (optimus) USB protocol served by u-boot.

Usage: amlcmd.py <command> [...]   -- each arg is one u-boot command; reply printed
       amlcmd.py --endpoints       -- show endpoints and exit
"""
import sys

import usb.core
import usb.util

VID, PID = 0x1B8E, 0xC003
AM_REQ_BULKCMD = 0x34
REPLY_LEN = 512


def get_dev():
    dev = usb.core.find(idVendor=VID, idProduct=PID)
    if dev is None:
        sys.exit("no 1b8e:c003 device found")
    try:
        dev.get_active_configuration()
    except usb.core.USBError:
        dev.set_configuration()
    return dev


def endpoints(dev):
    cfg = dev.get_active_configuration()
    intf = cfg[(0, 0)]
    return intf


def bulkcmd(dev, cmd, windex=2):
    data = cmd.encode() + b"\x00"  # NUL-terminate so stale buffer tail is ignored
    try:
        dev.ctrl_transfer(0x40, AM_REQ_BULKCMD, len(data), windex, data)
    except usb.core.USBError:
        pass  # status stage may stall after the gadget already accepted the command
    try:
        reply = dev.read(0x81, REPLY_LEN, timeout=5000)
    except usb.core.USBError as e:
        return f"<read failed: {e}>"
    return reply.tobytes().split(b"\x00")[0].decode(errors="replace")


if __name__ == "__main__":
    dev = get_dev()
    if sys.argv[1] == "--endpoints":
        for ep in endpoints(dev):
            print(ep)
        sys.exit(0)
    for cmd in sys.argv[1:]:
        print(f"$ {cmd}")
        print(bulkcmd(dev, cmd))
