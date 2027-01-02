#!/usr/bin/env python3
"""Run random programs on the RTL and on iss.py, and compare the final state.

usage: random_test.py SIMULATOR [--count N] [--seed S] [--jobs J]
"""
import argparse
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from iss import Machine  # noqa: E402

DATA = 0x8000   # x31 points into this area, which starts after the code
BASE = 31


def r_type(op, f3, f7, rd, rs1, rs2):
    return f7 << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op


def i_type(op, f3, rd, rs1, imm):
    return (imm & 0xFFF) << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op


def s_type(op, f3, rs1, rs2, imm):
    return (imm >> 5 & 0x7F) << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | (imm & 31) << 7 | op


def b_type(f3, rs1, rs2, imm):
    return ((imm >> 12 & 1) << 31 | (imm >> 5 & 0x3F) << 25 | rs2 << 20 | rs1 << 15 |
            f3 << 12 | (imm >> 1 & 0xF) << 8 | (imm >> 11 & 1) << 7 | 0x63)


def j_type(rd, imm):
    return ((imm >> 20 & 1) << 31 | (imm >> 1 & 0x3FF) << 21 | (imm >> 11 & 1) << 20 |
            (imm >> 12 & 0xFF) << 12 | rd << 7 | 0x6F)


def make_program(rng, length=400):
    # A few registers and vectors only, so that hazards are frequent.
    regs = [0] + rng.sample(range(1, 31), 5)
    vecs = rng.sample(range(16), 4)
    reg, vec = lambda: rng.choice(regs), lambda: rng.choice(vecs)

    words = [DATA + 0x800 & 0xFFFFF000 | BASE << 7 | 0x37]
    for r in regs[1:]:
        words += [rng.getrandbits(20) << 12 | r << 7 | 0x37, i_type(0x13, 0, r, r, rng.getrandbits(12))]
    for v in vecs:
        words.append(i_type(0x0B, 0, v, BASE, 16 * rng.randrange(-16, 16)))

    end = len(words) + length
    targets = set()     # word indexes that an earlier jump may land on
    while len(words) < end:
        kind, room = rng.random(), end - len(words)
        if kind < 0.28:
            f3 = rng.randrange(8)
            words.append(r_type(0x33, f3, rng.choice((0, 0x20)) if f3 in (0, 5) else 0, reg(), reg(), reg()))
        elif kind < 0.42:
            f3 = rng.randrange(8)
            imm = rng.getrandbits(12)
            if f3 in (1, 5):
                imm = imm & 31 | (rng.choice((0, 0x400)) if f3 == 5 else 0)
            words.append(i_type(0x13, f3, reg(), reg(), imm))
        elif kind < 0.46:
            words.append(rng.getrandbits(20) << 12 | reg() << 7 | rng.choice((0x37, 0x17)))
        elif kind < 0.58:
            f3 = rng.choice((0, 1, 2, 4, 5))
            words.append(i_type(0x03, f3, reg(), BASE, rng.randrange(-256, 256) & -(1 << (f3 & 3))))
        elif kind < 0.68:
            f3 = rng.randrange(3)
            words.append(s_type(0x23, f3, BASE, reg(), rng.randrange(-256, 256) & -(1 << f3)))
        elif kind < 0.76:
            skip = rng.randrange(1, min(6, room + 1))
            words.append(b_type(rng.choice((0, 1, 4, 5, 6, 7)), reg(), reg(), 4 * skip))
            targets.add(len(words) - 1 + skip)
        elif kind < 0.79:
            skip = rng.randrange(1, min(6, room + 1))
            words.append(j_type(reg(), 4 * skip))
            targets.add(len(words) - 1 + skip)
        elif kind < 0.81:
            # auipc r, 0; jalr rd, offset(r). Landing on the jalr alone would
            # jump to an arbitrary address, so skip the pair if that can happen.
            if room > 8 and len(words) + 1 not in targets:
                r, skip = rng.choice(regs[1:]), rng.randrange(2, 6)
                targets.add(len(words) + skip)
                words += [r << 7 | 0x17, i_type(0x67, 0, reg(), r, 4 * skip)]
        elif kind < 0.86:
            words.append(i_type(0x0B, 0, vec(), BASE, 16 * rng.randrange(-16, 16)))
        elif kind < 0.90:
            words.append(s_type(0x0B, 1, BASE, vec(), 16 * rng.randrange(-16, 16)))
        elif kind < 0.94:
            words.append(r_type(0x0B, 2, rng.randrange(3), vec(), vec(), vec()))
        elif kind < 0.97:
            words.append(r_type(0x0B, 3, 1, 0, vec(), vec()))
        elif kind < 0.99:
            words.append(r_type(0x0B, 3, 2, vec(), 0, rng.randrange(4)))
        else:
            words.append(r_type(0x0B, 3, 0, 0, 0, 0))

    # One program in four ends in a trap: an illegal or misaligned instruction.
    if rng.random() < 0.25:
        words.append(rng.choice((
            0, 0xFFFFFFFF, r_type(0x33, 0, 1, 5, 6, 7), r_type(0x0B, 2, 3, 1, 1, 1),
            r_type(0x0B, 2, 0, 16, 1, 1), i_type(0x03, 2, 5, BASE, 2), s_type(0x23, 1, BASE, 5, 1),
            i_type(0x0B, 0, 1, BASE, 8), b_type(0, 0, 0, 6), j_type(5, 10))))
    words.append(0x73)
    # These must never run. If one does, the comparison fails.
    words += [s_type(0x23, 2, BASE, BASE, 0), i_type(0x13, 0, BASE, BASE, 1)] * 6

    words += [0] * ((DATA + 0x1000 - 512) // 4 - len(words))
    words += [rng.getrandbits(32) for _ in range(256)]
    return words


def run_one(simulator, seed, workdir):
    words = make_program(random.Random(seed))
    hex_file, dump = workdir / f"{seed}.hex", workdir / f"{seed}.dump"
    hex_file.write_text("".join(f"{w:08x}\n" for w in words))
    subprocess.run([simulator, f"+hex={hex_file}", f"+dump={dump}", "+verilator+quiet"], check=True, stdout=subprocess.DEVNULL)
    got, want = dump.read_text().split("\n")[:-1], Machine(words).run().dump()
    hex_file.unlink()
    dump.unlink()
    return [] if got == want else sorted(set(got) ^ set(want))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("simulator")
    p.add_argument("--count", type=int, default=500)
    p.add_argument("--seed", type=int, default=1)
    p.add_argument("--jobs", type=int, default=4)
    args = p.parse_args()

    seeds = range(args.seed, args.seed + args.count)
    with tempfile.TemporaryDirectory() as tmp, ThreadPoolExecutor(args.jobs) as pool:
        results = list(pool.map(lambda s: run_one(args.simulator, s, Path(tmp)), seeds))
    bad = [(s, diff) for s, diff in zip(seeds, results) if diff]
    for seed, diff in bad[:5]:
        print(f"seed {seed} differs (RTL and model): {diff[:8]}")
    if bad:
        sys.exit(f"FAIL {len(bad)} of {args.count} random programs")
    print(f"PASS {args.count} random programs match the instruction model")


if __name__ == "__main__":
    main()
