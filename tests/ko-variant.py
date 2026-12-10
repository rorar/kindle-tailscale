#!/usr/bin/env python3
"""tests/ko-variant.py - a changed copy of a kernel module for the tests.

usage: ko-variant.py IN OUT [crc SYMBOL] [vermagic TEXT] [versions]

  crc SYMBOL     flip the lowest bit of the CRC of SYMBOL in __versions
  vermagic TEXT  replace the vermagic (same length or shorter, padded)
  versions       print "NAME 0xCRC" for every entry of __versions of IN
                 (the reference for ko_versions in lib.sh) and write nothing
"""
import struct
import sys


def sections(d):
    shoff, = struct.unpack_from("<I", d, 0x20)
    es, n, si = struct.unpack_from("<HHH", d, 0x2E)
    secs = [struct.unpack_from("<IIIIIIIIII", d, shoff + i * es) for i in range(n)]
    so = secs[si][4]
    out = {}
    for s in secs:
        name = bytes(d[so + s[0]:d.index(b"\0", so + s[0])]).decode()
        out[name] = (s[4], s[5])
    return out


def main():
    d = bytearray(open(sys.argv[1], "rb").read())
    sec = sections(d)
    args = sys.argv[3:]
    if args[:1] == ["versions"]:
        o, n = sec["__versions"]
        for i in range(o, o + n, 64):
            crc, = struct.unpack_from("<I", d, i)
            name = bytes(d[i + 4:i + 64]).split(b"\0")[0].decode()
            if name:
                print("%s 0x%08x" % (name, crc))
        return 0
    while args:
        what = args.pop(0)
        if what == "crc":
            sym = args.pop(0)
            o, n = sec["__versions"]
            for i in range(o, o + n, 64):
                if bytes(d[i + 4:i + 64]).split(b"\0")[0].decode() == sym:
                    crc, = struct.unpack_from("<I", d, i)
                    struct.pack_into("<I", d, i, crc ^ 1)
                    break
            else:
                sys.exit("no symbol " + sym)
        elif what == "vermagic":
            new = args.pop(0).encode()
            o, n = sec[".modinfo"]
            info = bytes(d[o:o + n])
            i = info.index(b"vermagic=") + 9
            j = info.index(b"\0", i)
            if len(new) > j - i:
                sys.exit("vermagic too long")
            d[o + i:o + j] = new + b"\0" * (j - i - len(new))
    open(sys.argv[2], "wb").write(d)
    return 0


if __name__ == "__main__":
    sys.exit(main())
