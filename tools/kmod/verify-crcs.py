#!/usr/bin/env python3
"""verify-crcs.py - symbol version checks for Kindle kernel modules.

  verify-crcs.py symvers BUILD_DIR
      print a Module.symvers built from the __crc_ symbols of all objects
      in BUILD_DIR (the kernel image itself need not link)

  verify-crcs.py check MODULE REPORT_DIR BUILD_DIR
      compare the vermagic and the __versions CRCs of MODULE with the
      reference modules in REPORT_DIR/modules and with BUILD_DIR, and,
      if the report has the file kcrcs (report-from-firmware.sh), every
      import with the kernel's own CRC table, as insmod does.
      A kernel without CONFIG_MODVERSIONS (no CRCs in its modules nor in
      MODULE) is checked by vermagic only. Exit code 1 on any mismatch.

  verify-crcs.py vermagic MODULE
      print the vermagic string of MODULE

  verify-crcs.py imports MODULE
      print the symbols MODULE imports with their CRCs, as the field
      "imports" of the module index: name:crc,name:crc,... in the order of
      __versions (crc: 8 lowercase hex digits)
"""
import collections, glob, os, struct, subprocess, sys


def section(path, name):
    d = open(path, "rb").read()
    shoff, = struct.unpack_from("<I", d, 0x20)
    shentsize, shnum, shstrndx = struct.unpack_from("<HHH", d, 0x2E)
    secs = [struct.unpack_from("<IIIIIIIIII", d, shoff + i * shentsize) for i in range(shnum)]
    stro = secs[shstrndx][4]
    for s in secs:
        n = d[stro + s[0]:d.index(b"\0", stro + s[0])].decode()
        if n == name:
            return d[s[4]:s[4] + s[5]]
    return b""


def versions(path):
    v, out = section(path, "__versions"), {}
    for i in range(0, len(v), 64):
        crc, = struct.unpack_from("<I", v, i)
        n = v[i + 4:i + 64].split(b"\0")[0].decode()
        if n:
            out[n] = crc
    return out


def vermagic(path):
    for item in section(path, ".modinfo").split(b"\0"):
        if item.startswith(b"vermagic="):
            return item[9:].decode().strip()
    return ""


def build_crcs(build):
    crcs = {}
    for o in glob.glob(os.path.join(build, "**", "*.o"), recursive=True):
        if o.endswith(".mod.o"):
            continue
        r = subprocess.run(["nm", o], capture_output=True, text=True).stdout
        for line in r.splitlines():
            p = line.split()
            if len(p) == 3 and p[2].startswith("__crc_"):
                crcs[p[2][6:]] = int(p[0], 16)
    return crcs


def main():
    if sys.argv[1] == "symvers":
        for s, c in sorted(build_crcs(sys.argv[2]).items()):
            print("0x%08x\t%s\tvmlinux\tEXPORT_SYMBOL" % (c, s))
        return 0
    if sys.argv[1] == "vermagic":
        print(vermagic(sys.argv[2]))
        return 0
    if sys.argv[1] == "imports":
        print(",".join("%s:%08x" % (n, c) for n, c in versions(sys.argv[2]).items()))
        return 0
    module, report, build = sys.argv[2:5]
    refs = glob.glob(os.path.join(report, "modules", "**", "*.ko"), recursive=True)
    if not refs:
        print("no reference modules in the report")
        return 1
    dev = collections.defaultdict(set)
    magics = set()
    for ko in refs:
        magics.add(vermagic(ko))
        for n, c in versions(ko).items():
            dev[n].add(c)
    ours = build_crcs(build)
    mine = versions(module)
    errors = []
    if vermagic(module) not in magics:
        errors.append("vermagic %r not in %r" % (vermagic(module), magics))
    if not dev and not mine and " modversions" not in vermagic(module):
        print("vermagic: %s" % vermagic(module))
        print("kernel without CONFIG_MODVERSIONS: no CRCs to compare, vermagic only (%d reference modules)" % len(refs))
        for e in errors:
            print("ERROR: " + e)
        return 1 if errors else 0
    kfile = os.path.join(report, "kcrcs")
    if os.path.isfile(kfile):
        kern = {}
        for line in open(kfile):
            p = line.split()
            if len(p) == 2:
                kern[p[0]] = int(p[1], 16)
        absent = [n for n in mine if n not in kern]
        differ = [n for n in mine if n in kern and kern[n] != mine[n]]
        print("module imports checked against the kernel's CRC table: %d of %d, different: %d, not exported: %d"
              % (len(mine) - len(absent), len(mine), len(differ), len(absent)))
        if differ:
            errors.append("module CRCs differ from the kernel: %s" % differ[:10])
        if absent:
            errors.append("the kernel does not export: %s" % absent[:10])
    common = [s for s in dev if s in ours]
    bad_build = [s for s in common if ours[s] not in dev[s]]
    cross = [s for s in mine if s in dev]
    bad_mod = [s for s in cross if mine[s] not in dev[s]]
    zero = [s for s, c in mine.items() if c == 0]
    if bad_build:
        errors.append("build CRCs differ from the device: %s" % bad_build[:10])
    if bad_mod:
        errors.append("module CRCs differ from the device: %s" % bad_mod[:10])
    if zero:
        errors.append("module has symbols without CRC: %s" % zero[:10])
    if "module_layout" not in cross:
        errors.append("module_layout is not cross-checked")
    print("vermagic: %s" % vermagic(module))
    print("build CRCs shared with the device: %d, different: %d" % (len(common), len(bad_build)))
    print("module imports: %d, checked against the device: %d, different: %d" % (len(mine), len(cross), len(bad_mod)))
    for e in errors:
        print("ERROR: " + e)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
