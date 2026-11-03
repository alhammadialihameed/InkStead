#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The debug ids of a release's symbols, the same ones the app's crash reports carry in
`debug_meta` (core: crash/images.rs), so the server files each symbol under the id a report
asks for. See docs/formats/crash-reports.md, "Symbols per release".

Usage:
  debug_id.py macho <binary or .dSYM>    one line per architecture
  debug_id.py elf <library.so>
  debug_id.py proguard <mapping.txt>
  debug_id.py sourcemap <version>+<build>
  debug_id.py --self-test

Each prints the image line the app writes (without the load address), e.g.
  image type=elf debug_id=451a38b5-0679-79d2-0738-22a5ceb24c4b code_id=b538… file=libinkstead_ffi.so

Python's standard library only.
"""

import hashlib
import os
import struct
import sys
import uuid


def format_uuid(b):
    return str(uuid.UUID(bytes=bytes(b)))


def debug_id_from_build_id(build_id):
    """Sentry's id for an ELF library: the first 16 bytes of the GNU build id as a
    little-endian GUID (the first three groups byte-swapped)."""
    b = bytearray(build_id[:16].ljust(16, b"\0"))
    b[0:4] = b[0:4][::-1]
    b[4:6] = b[4:6][::-1]
    b[6:8] = b[6:8][::-1]
    return format_uuid(b)


def sourcemap_debug_id(release):
    """The id of a HarmonyOS release's ArkTS source maps: SHA-256 of
    `inkstead-arkts:<release>`, its first 16 bytes as a version-8 UUID."""
    b = bytearray(hashlib.sha256(f"inkstead-arkts:{release}".encode()).digest()[:16])
    b[6] = (b[6] & 0x0F) | 0x80
    b[8] = (b[8] & 0x3F) | 0x80
    return format_uuid(b)


def proguard_uuid(data):
    """sentry-cli's UUID of an R8 mapping: version 5, from its content."""
    namespace = uuid.uuid5(uuid.NAMESPACE_DNS, "guardsquare.com")
    return str(uuid.uuid5(namespace, data.decode("utf-8", "replace")))


def elf_build_id(data):
    """The GNU build id from an ELF file's note sections (or program headers)."""
    if data[:4] != b"\x7fELF":
        raise ValueError("not an ELF file")
    is64 = data[4] == 2
    end = "<" if data[5] == 1 else ">"
    if is64:
        phoff, shoff = struct.unpack_from(end + "QQ", data, 0x20)
        phentsize, phnum, shentsize, shnum = struct.unpack_from(end + "HHHH", data, 0x36)
    else:
        phoff, shoff = struct.unpack_from(end + "II", data, 0x1C)
        phentsize, phnum, shentsize, shnum = struct.unpack_from(end + "HHHH", data, 0x2A)

    def notes(offset, size):
        pos = offset
        while pos + 12 <= offset + size:
            namesz, descsz, kind = struct.unpack_from(end + "III", data, pos)
            name_at = pos + 12
            desc_at = name_at + ((namesz + 3) & ~3)
            if kind == 3 and data[name_at:name_at + namesz] == b"GNU\0":
                return data[desc_at:desc_at + descsz]
            pos = desc_at + ((descsz + 3) & ~3)
        return None

    for i in range(shnum):
        at = shoff + i * shentsize
        if is64:
            sh_type, = struct.unpack_from(end + "I", data, at + 4)
            offset, size = struct.unpack_from(end + "QQ", data, at + 0x18)
        else:
            sh_type, = struct.unpack_from(end + "I", data, at + 4)
            offset, size = struct.unpack_from(end + "II", data, at + 0x10)
        if sh_type == 7:  # SHT_NOTE
            found = notes(offset, size)
            if found:
                return found
    for i in range(phnum):
        at = phoff + i * phentsize
        p_type, = struct.unpack_from(end + "I", data, at)
        if p_type != 4:  # PT_NOTE
            continue
        if is64:
            offset, = struct.unpack_from(end + "Q", data, at + 8)
            size, = struct.unpack_from(end + "Q", data, at + 0x20)
        else:
            offset, = struct.unpack_from(end + "I", data, at + 4)
            size, = struct.unpack_from(end + "I", data, at + 0x10)
        found = notes(offset, size)
        if found:
            return found
    raise ValueError("no GNU build id (link with --build-id)")


CPU_NAMES = {0x0100000C: "arm64", 0x01000007: "x86_64", 0x0000000C: "armv7"}


def macho_uuids(data):
    """(arch, UUID) of each architecture of a thin or fat Mach-O file."""
    magic, = struct.unpack_from(">I", data, 0)
    if magic in (0xCAFEBABE, 0xCAFEBABF):
        count, = struct.unpack_from(">I", data, 4)
        out = []
        for i in range(count):
            if magic == 0xCAFEBABE:
                _, _, offset, size, _ = struct.unpack_from(">IIIII", data, 8 + i * 20)
            else:
                _, _, offset, size, _, _ = struct.unpack_from(">IIQQII", data, 8 + i * 32)
            out += macho_uuids(data[offset:offset + size])
        return out
    magic, cputype = struct.unpack_from("<II", data, 0)
    if magic not in (0xFEEDFACF, 0xFEEDFACE):
        raise ValueError("not a Mach-O file")
    ncmds, = struct.unpack_from("<I", data, 16)
    pos = 32 if magic == 0xFEEDFACF else 28
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, pos)
        if cmd == 0x1B:  # LC_UUID
            return [(CPU_NAMES.get(cputype, hex(cputype)), format_uuid(data[pos + 8:pos + 24]))]
        pos += size
    raise ValueError("no LC_UUID")


def macho_binaries(path):
    """The binaries in a .dSYM bundle, or the file itself."""
    if os.path.isdir(path):
        dwarf = os.path.join(path, "Contents", "Resources", "DWARF")
        return [os.path.join(dwarf, n) for n in sorted(os.listdir(dwarf))]
    return [path]


def self_test():
    build_id = bytes.fromhex("b5381a457906d279073822a5ceb24c4bfef94ddb")
    assert debug_id_from_build_id(build_id) == "451a38b5-0679-79d2-0738-22a5ceb24c4b"
    assert debug_id_from_build_id(bytes([1, 2, 3, 4])) == "04030201-0000-0000-0000-000000000000"
    # The core's test (crash/tests.rs) checks it gets the same.
    print(sourcemap_debug_id("1.0.0+12"))
    print("ok", file=sys.stderr)


def main(argv):
    if argv[1:] == ["--self-test"]:
        self_test()
        return 0
    if len(argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    kind, arg = argv[1], argv[2]
    if kind == "sourcemap":
        print(f"image type=sourcemap debug_id={sourcemap_debug_id(arg)} release={arg} file=entry")
    elif kind == "proguard":
        with open(arg, "rb") as f:
            print(f"image type=proguard uuid={proguard_uuid(f.read())}")
    elif kind == "elf":
        with open(arg, "rb") as f:
            build_id = elf_build_id(f.read())
        print(f"image type=elf debug_id={debug_id_from_build_id(build_id)} "
              f"code_id={build_id.hex()} file={os.path.basename(arg)}")
    elif kind == "macho":
        for binary in macho_binaries(arg):
            with open(binary, "rb") as f:
                for arch, debug_id in macho_uuids(f.read()):
                    print(f"image type=macho debug_id={debug_id} arch={arch} "
                          f"file={os.path.basename(binary)}")
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
