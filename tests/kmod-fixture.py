#!/usr/bin/env python3
"""tests/kmod-fixture.py - a tiny fake Kindle boot.img for the kimage.py tests.

usage: kmod-fixture.py OUTDIR gzip|lzo

Writes OUTDIR/boot.img (Android boot image, page size 2048) whose kernel is a
fake zImage: a stub, the compressed "vmlinux", and trailing bytes, and
OUTDIR/uImage with the same zImage behind a U-Boot header. The fake vmlinux
holds a decoy "Linux version " string, the banner, an embedded configuration
(IKCFG_ST <gzip> IKCFG_ED) and the export tables with two symbol CRCs. Also
writes OUTDIR/banner (the expected /proc/version), OUTDIR/config (the
configuration text) and OUTDIR/kcrcs (what "kimage.py kcrcs" must print).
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
head = (b"\x00" * 256 + b"Linux version \x00" + b"\x11" * 300 + banner + b"\x00"
        + b"IKCFG_ST" + cfg_gz + b"IKCFG_ED" + b"\x22" * 4096)
head += b"\x00" * (-len(head) % 4)
# The export tables of a kernel with CONFIG_MODVERSIONS, loaded at
# 0x80008000: __ksymtab ({value, name} per symbol), __kcrctab (one CRC per
# symbol, same order), then __ksymtab_strings.
base = 0x80008000
names = [b"printk", b"module_layout"]
crcs = [0x27E1A049, 0xD6000BE0]
strings_off = len(head) + 8 * len(names) + 4 * len(names)
offs, o = [], strings_off
for n in names:
    offs.append(o)
    o += len(n) + 1
ksymtab = b"".join(struct.pack("<II", 0x80100000 + 16 * i, base + offs[i]) for i in range(len(names)))
kcrctab = b"".join(struct.pack("<I", c) for c in crcs)
vmlinux = head + ksymtab + kcrctab + b"".join(n + b"\x00" for n in names) + b"\x33" * 64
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
# The same kernel as a U-Boot uImage (64-byte header), as the packages of
# the Paperwhite 2 and 3, Kindle 7 and 8, Voyage and Oasis 1 carry it.
with open(os.path.join(out, "uImage"), "wb") as f:
    f.write(b"\x27\x05\x19\x56" + b"\x00" * 60 + zimage)
with open(os.path.join(out, "kcrcs"), "w") as f:
    f.write("".join("%s 0x%08x\n" % (n.decode(), c) for n, c in sorted(zip(names, crcs))))
with open(os.path.join(out, "banner"), "wb") as f:
    f.write(banner)
with open(os.path.join(out, "config"), "wb") as f:
    f.write(config)
