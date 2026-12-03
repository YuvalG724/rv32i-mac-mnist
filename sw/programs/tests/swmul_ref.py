#!/usr/bin/env python3
"""Reference values for swmul.c, computed with Python integers using C
semantics (32-bit wrap, truncating division). Prints the constants that
swmul.c checks against; rerun if the test's computation changes."""

M32 = 0xFFFFFFFF


def s32(x):
    x &= M32
    return x - (1 << 32) if x & 0x80000000 else x


def cdiv(a, b):  # C truncating division
    q = abs(a) // abs(b)
    return q if (a < 0) == (b < 0) else -q


def cmod(a, b):
    return a - cdiv(a, b) * b


def xorshift(state):
    x = state[0]
    x ^= (x << 13) & M32
    x ^= x >> 17
    x ^= (x << 5) & M32
    state[0] = x
    return x


def rotl(x, n):
    return ((x << n) | (x >> (32 - n))) & M32


def main():
    st = [0x2545F491]
    acc = 0
    for i in range(1000):
        a = xorshift(st)
        b = xorshift(st)
        sa = s32(a)
        sb = s32(b >> (i % 31)) or 1
        if sa == -(1 << 31) and sb == -1:
            sb = 1
        ub = (b >> (i % 29)) or 1
        p = (a * b) & M32
        q = cdiv(sa, sb)
        r = cmod(sa, sb)
        uq = a // ub
        ur = a % ub
        p64 = (sa * s32(b)) & ((1 << 64) - 1)
        acc = rotl(acc, 5) ^ p ^ (q & M32) ^ ((r << 1) & M32) ^ uq ^ ur ^ (p64 & M32) ^ (p64 >> 32)
    print(f"checksum 0x{acc:08x}")

    print("mul32:")
    for a, b in [(0, 0), (1, -1), (-1, -1), (12345, 6789), (-12345, 6789), (46341, 46341),
                 (0x7FFFFFFF, 2), (-0x80000000, -1), (0x12345678, s32(0x9ABCDEF0)),
                 (-128, -128), (65535, 65537), (s32(0xDEADBEEF), s32(0xCAFEBABE))]:
        print(f"  {a} * {b} = 0x{(a * b) & M32:08x}")
    print("mul64 unsigned:")
    for a, b in [(0xFFFFFFFF, 0xFFFFFFFF), (0x12345678, 0x9ABCDEF0)]:
        print(f"  0x{a:x} * 0x{b:x} = 0x{a * b:016x}")
    print("mul64 signed:")
    for a, b in [(-12345, 678901), (-0x80000000, -0x80000000)]:
        print(f"  {a} * {b} = {a * b}")
    print("div/mod signed:")
    for a, b in [(100, 7), (-100, 7), (100, -7), (-100, -7), (0x7FFFFFFF, 3),
                 (-0x80000000, 2), (-0x80000000, 3)]:
        print(f"  {a} / {b} = {cdiv(a, b)}  rem {cmod(a, b)}")
    print("div/mod unsigned:")
    for a, b in [(0xFFFFFFFF, 3), (0x80000000, 7), (12345678, 1000)]:
        print(f"  {a} / {b} = {a // b}  rem {a % b}")


if __name__ == "__main__":
    main()
