#!/usr/bin/env python3
"""Turn a raw binary into the one-word-per-line format $readmemh expects."""
import sys

data = open(sys.argv[1], "rb").read()
data += bytes(-len(data) % 4)
with open(sys.argv[2], "w", newline="\n") as out:
    for i in range(0, len(data), 4):
        out.write(f"{int.from_bytes(data[i:i + 4], 'little'):08x}\n")
