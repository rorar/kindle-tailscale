#!/usr/bin/env python3
"""tests/kmod-fixture.py - a tiny fake Kindle boot.img for the kimage.py tests.

usage: kmod-fixture.py OUTDIR gzip|lzo

Writes OUTDIR/boot.img (Android boot image, page size 2048) whose kernel is a
fake zImage: a stub, the compressed "vmlinux", and trailing bytes. The fake
vmlinux holds a decoy "Linux version " string, the banner and an embedded
configuration (IKCFG_ST <gzip> IKCFG_ED). Also writes OUTDIR/banner (the
expected /proc/version) and OUTDIR/config (the configuration text).
"""
import gzip
import os
import struct
import subprocess
import sys

out, how = sys.argv[1], sys.argv[2]
banner = b"Linux version 9.9.9-test (t@h) (gcc version 1.0 (GCC) ) #1 SMP PREEMPT Thu Jan 1 00:00:00 UTC 2026\n"
config = b"#\n# Automatically generated file; DO NOT EDIT.\n#\nCONFIG_MODULES=y\nCONFIG_MODVERSIONS=y\n# CONFIG_TUN is not set\n"
cfg_gz = gzip.compress(config, mtime=0)
vmlinux = (b"\x00" * 256 + b"Linux version \x00" + b"\x11" * 300 + banner + b"\x00"
           + b"IKCFG_ST" + cfg_gz + b"IKCFG_ED" + b"\x22" * 4096)
if how == "gzip":
    packed = gzip.compress(vmlinux, mtime=0)
else:
    packed = subprocess.run(["lzop", "-c"], input=vmlinux, stdout=subprocess.PIPE, check=True).stdout
zimage = b"\x00\x00\xa0\xe1" * 16 + packed + b"\xff" * 64
ramdisk = b"RAMDISK" * 10
page = 2048


def pad(b):
    return b + b"\x00" * (-len(b) % page)


hdr = b"ANDROID!" + struct.pack("<8I", len(zimage), 0x80008000, len(ramdisk), 0x81000000, 0, 0, 0x80000100, page)
with open(os.path.join(out, "boot.img"), "wb") as f:
    f.write(pad(hdr) + pad(zimage) + pad(ramdisk))
with open(os.path.join(out, "banner"), "wb") as f:
    f.write(banner)
with open(os.path.join(out, "config"), "wb") as f:
    f.write(config)
