#!/usr/bin/env python3
"""tools/kmod/kimage.py - read kernel facts from a Kindle boot image.

usage: kimage.py split BOOT.IMG OUTDIR      write OUTDIR/kernel (and ramdisk, second)
       kimage.py vmlinux KERNEL OUT         unpack the zImage/uImage payload to OUT
       kimage.py banner VMLINUX             print the banner, as in /proc/version
       kimage.py ikconfig VMLINUX OUT.gz    write the embedded config.gz, as /proc/config.gz
       kimage.py kcrcs VMLINUX              print "NAME 0xCRC" for every exported symbol
                                            (the kernel's own table, as insmod checks it)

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


SYMNAME = re.compile(rb"[A-Za-z0-9_.$]{1,127}")


def kcrc_table(d):
    """Return {symbol: crc} from the kernel's own export tables.

    The linker script puts __ksymtab, __ksymtab_gpl (and the unused and
    gpl_future tables) next to each other, then __kcrctab and its siblings
    with one 32-bit CRC per exported symbol in the same order, then
    __ksymtab_strings. A struct kernel_symbol is {value, name} (two 32-bit
    words on ARM). The table is found from the string "module_layout" and
    accepted only if the strings start right after the last CRC. These are
    the CRCs that insmod compares with the __versions of a module.
    """
    def name_at(va, base):
        o = va - base
        if not 0 < o < len(d):
            return None
        m = SYMNAME.match(d, o)
        return m.group(0) if m and d[m.end():m.end() + 1] == b"\0" else None

    for m in re.finditer(rb"\0module_layout\0", d):
        for page_offset in (0xC0000000, 0x80000000, 0x40000000, 0xB0000000):
            base = page_offset + 0x8000  # TEXT_OFFSET of ARM kernels
            ref = struct.pack("<I", base + m.start() + 1)
            p = d.find(ref)
            while p >= 4:
                def is_sym(o, base=base, page_offset=page_offset):
                    if o < 0 or o + 8 > len(d):
                        return False
                    v, n = struct.unpack_from("<II", d, o)
                    return page_offset <= v < page_offset + 0x40000000 and name_at(n, base) is not None
                if (p - 4) % 4 == 0 and is_sym(p - 4):
                    s = e = p - 4
                    while is_sym(s - 8):
                        s -= 8
                    while is_sym(e):
                        e += 8
                    n = (e - s) // 8
                    names = [name_at(struct.unpack_from("<I", d, s + 8 * k + 4)[0], base) for k in range(n)]
                    strings = min(struct.unpack_from("<I", d, s + 8 * k + 4)[0] for k in range(n)) - base
                    if strings == e + 4 * n:
                        crcs = struct.unpack_from("<%dI" % n, d, e)
                        return {nm.decode(): c for nm, c in zip(names, crcs)}
                p = d.find(ref, p + 1)
    return None


def kcrcs(path):
    """Print "NAME 0xCRC" for every exported symbol of the kernel."""
    tab = kcrc_table(read(path))
    if not tab:
        fail("no symbol CRC table in %s (CONFIG_MODVERSIONS off, or an unknown layout)" % path)
    if len(set(tab.values())) < len(tab) // 2:
        fail("the CRC table of %s does not look like CRCs" % path)
    for name in sorted(tab):
        print("%s 0x%08x" % (name, tab[name]))


COMMANDS = {"split": (split, 2), "vmlinux": (vmlinux, 2), "banner": (banner, 1), "ikconfig": (ikconfig, 2),
            "kcrcs": (kcrcs, 1)}


def main(argv):
    if len(argv) < 2 or argv[1] not in COMMANDS or len(argv) != COMMANDS[argv[1]][1] + 2:
        sys.stderr.write(__doc__.split("\n\n")[1] + "\n")
        return 2
    COMMANDS[argv[1]][0](*argv[2:])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
