#!/usr/bin/env python3

ram = [0] * 0x40000

# BAT

for i in range(0, 0x40000 // 2, 2048):
    for j in range(2048):
        ram[i+j] = j

# CG

for py in range(256):
    for px in range(512):
        ch = (py // 8) * 64 + (px // 8)
        a = py + px
        (a, _) = (a // 3, a % 3)
        (a, l) = (a // 4, a % 4)
        (a, p) = (a // 15, a % 15)
        y = py % 8
        x = px % 8
        if l == 0:
            ram[0x20000 + ch * 16 + y * 2 + x // 4] |= \
                (p + 1) << ((3 - x % 4) * 4)

with open("kram0-tst-bsx0.bin", "wb") as f:
    for w in ram:
        f.write(bytes([w & 0xff, w >> 8]))

