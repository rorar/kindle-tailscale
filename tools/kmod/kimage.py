#!/usr/bin/env python3
"""tools/kmod/kimage.py - read kernel facts from a Kindle boot image.

usage: kimage.py split BOOT.IMG OUTDIR      write OUTDIR/kernel (and ramdisk, second)
       kimage.py vmlinux KERNEL OUT         unpack the zImage/uImage payload to OUT
       kimage.py banner VMLINUX             print the banner, as in /proc/version
       kimage.py ikconfig VMLINUX OUT.gz    write the embedded config.gz, as /proc/config.gz

report-from-firmware.sh uses it on the boot.img of an Amazon update package.
The input is untrusted: run it with "python3 -I". Only the standard library
is needed; LZO kernels need the program lzop. LZ4 kernels are not handled.
"""
import gzip
import lzma
import os
import re
import shutil
import struct
import subprocess
import sys
import zlib

LZO_MAGIC = b"\x89LZO\x00\r\n\x1a\n"
# "Linux version <release> (<user>@<host>) (<compiler>) #<n> ..." up to the newline.
BANNER = re.compile(rb"Linux version (\S+) \([^\x00\n]*\) #[^\x00\n]*\n")


def fail(msg):
    sys.exit("kimage.py: " + msg)


def read(path):
    with open(path, "rb") as f:
        return f.read()


def write(path, data):
    with open(path, "wb") as f:
        f.write(data)


def split(path, out):
    """Split an Android boot image (header version 0) into its parts."""
    d = read(path)
    if d[:8] != b"ANDROID!" or len(d) < 48:
        fail("%s is not an Android boot image" % path)
    ks, _ka, rs, _ra, ss, _sa, _ta, ps = struct.unpack_from("<8I", d, 8)
    if ps not in (2048, 4096, 8192, 16384):
        fail("unexpected page size %d" % ps)
    off = ps  # the header takes the first page
    for name, size in (("kernel", ks), ("ramdisk", rs), ("second", ss)):
        if off + size > len(d):
            fail("%s (%d bytes at %d) runs past the end of the image" % (name, size, off))
        if size:
            write(os.path.join(out, name), d[off:off + size])
        off += (size + ps - 1) // ps * ps
    if not ks:
        fail("the boot image has no kernel")
    print("page %d, kernel %d, ramdisk %d, second %d bytes" % (ps, ks, rs, ss))


def candidates(d):
    """Yield (how, data) for every compressed stream that unpacks in d."""
    if d[:4] == b"\x27\x05\x19\x56":  # U-Boot uImage: 64-byte header
        d = d[64:]
    i = d.find(b"\x1f\x8b\x08")
    while i >= 0:
        try:
            yield "gzip at %d" % i, zlib.decompressobj(31).decompress(d[i:])
        except zlib.error:
            pass
        i = d.find(b"\x1f\x8b\x08", i + 1)
    i = d.find(b"\xfd7zXZ\x00")
    while i >= 0:
        try:
            yield "xz at %d" % i, lzma.LZMADecompressor().decompress(d[i:])
        except lzma.LZMAError:
            pass
        i = d.find(b"\xfd7zXZ\x00", i + 1)
    i = d.find(LZO_MAGIC)
    if i >= 0 and not shutil.which("lzop"):
        fail("the kernel is LZO compressed, and lzop is not installed")
    while i >= 0:
        # The stream is followed by the rest of the zImage, so lzop ends
        # with an error after the data; the data is checked below anyway.
        p = subprocess.run(["lzop", "-dc"], input=d[i:], stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL, check=False)
        yield "lzo at %d" % i, p.stdout
        i = d.find(LZO_MAGIC, i + 1)


def find_banner(d):
    m = BANNER.search(d)
    return m.group(0) if m else None


def vmlinux(path, out):
    for how, data in candidates(read(path)):
        if find_banner(data):
            write(out, data)
            print("%s: %d bytes" % (how, len(data)))
            return
    fail("no kernel found in %s (gzip, xz and LZO tried)" % path)


def banner(path):
    b = find_banner(read(path))
    if not b:
        fail("no Linux banner in %s" % path)
    sys.stdout.buffer.write(b)


def ikconfig(path, out):
    d = read(path)
    i = d.find(b"IKCFG_ST")
    j = d.find(b"IKCFG_ED", i + 8) if i >= 0 else -1
    if i < 0 or j < 0:
        fail("no embedded configuration in %s (CONFIG_IKCONFIG off?)" % path)
    blob = d[i + 8:j]
    try:
        text = gzip.decompress(blob)
    except (OSError, EOFError, zlib.error) as e:
        fail("embedded configuration does not unpack: %s" % e)
    if b"\nCONFIG_" not in text:
        fail("embedded configuration has no CONFIG_ lines")
    write(out, blob)


COMMANDS = {"split": (split, 2), "vmlinux": (vmlinux, 2), "banner": (banner, 1), "ikconfig": (ikconfig, 2)}


def main(argv):
    if len(argv) < 2 or argv[1] not in COMMANDS or len(argv) != COMMANDS[argv[1]][1] + 2:
        sys.stderr.write(__doc__.split("\n\n")[1] + "\n")
        return 2
    COMMANDS[argv[1]][0](*argv[2:])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
