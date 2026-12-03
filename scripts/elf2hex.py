#!/usr/bin/env python3
"""Convert an RV32 ELF to a $readmemh image of 32-bit little-endian words.

Loads the file contents of every PT_LOAD segment at its physical address
and fills the rest of RAM (including .bss) with --fill, so programs cannot
rely on uninitialised memory being zero. Fails if any segment falls
outside RAM.

usage: elf2hex.py <in.elf> <out.hex> [--size BYTES] [--fill WORD]
"""
import argparse
import struct
import sys

PT_LOAD = 1


def load_image(path, size, fill):
    with open(path, "rb") as f:
        elf = f.read()
    if elf[:4] != b"\x7fELF":
        sys.exit(f"{path}: not an ELF file")
    if elf[4] != 1 or elf[5] != 1:
        sys.exit(f"{path}: expected ELF32 little-endian")
    (e_type, e_machine, _ver, _entry, e_phoff, _shoff, _flags, _ehsize,
     e_phentsize, e_phnum) = struct.unpack_from("<HHIIIIIHHH", elf, 16)
    if e_machine != 243:
        sys.exit(f"{path}: not a RISC-V ELF (e_machine={e_machine})")

    image = bytearray(struct.pack("<I", fill) * (size // 4))
    for i in range(e_phnum):
        (p_type, p_offset, _vaddr, p_paddr, p_filesz, p_memsz, _flags,
         _align) = struct.unpack_from("<IIIIIIII", elf, e_phoff + i * e_phentsize)
        if p_type != PT_LOAD or p_memsz == 0:
            continue
        if p_paddr + p_memsz > size:
            sys.exit(f"{path}: segment 0x{p_paddr:08x}+0x{p_memsz:x} exceeds RAM size 0x{size:x}")
        image[p_paddr:p_paddr + p_filesz] = elf[p_offset:p_offset + p_filesz]
    return image


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("elf")
    ap.add_argument("hex")
    ap.add_argument("--size", type=int, default=65536)
    ap.add_argument("--fill", type=lambda s: int(s, 0), default=0,
                    help="word written to memory not covered by file data "
                         "(includes .bss, so start-up code must clear it)")
    args = ap.parse_args()
    if args.size % 4:
        sys.exit("size must be a multiple of 4")
    image = load_image(args.elf, args.size, args.fill)
    with open(args.hex, "w") as f:
        for off in range(0, args.size, 4):
            (word,) = struct.unpack_from("<I", image, off)
            f.write(f"{word:08x}\n")


if __name__ == "__main__":
    main()
