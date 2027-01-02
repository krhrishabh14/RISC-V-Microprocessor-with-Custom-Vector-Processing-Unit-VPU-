"""Instruction-level model of the core, written independently of the RTL."""
MASK = 0xFFFFFFFF
MEM_BYTES = 65536


def sext(value, bits):
    value &= (1 << bits) - 1
    return value - (1 << bits) if value >> (bits - 1) else value


class Machine:
    def __init__(self, words):
        self.mem = bytearray(MEM_BYTES)
        for i, w in enumerate(words):
            self.mem[4 * i:4 * i + 4] = w.to_bytes(4, "little")
        self.x = [0] * 32
        self.v = [bytes(16)] * 16
        self.acc = [0] * 16
        self.pc = 0
        self.instret = 0
        self.halted = self.trapped = False

    def load(self, addr, n):
        if addr % n:
            raise ValueError("misaligned")
        addr %= MEM_BYTES
        return bytes(self.mem[addr:addr + n])

    def store(self, addr, data):
        if addr % len(data):
            raise ValueError("misaligned")
        addr %= MEM_BYTES
        self.mem[addr:addr + len(data)] = data

    def run(self, limit=100000):
        for _ in range(limit):
            try:
                self.step()
            except ValueError:      # illegal instruction or misaligned access
                self.trapped = True
            if self.halted or self.trapped:
                return self
        raise RuntimeError("program did not stop")

    def step(self):
        x, pc = self.x, self.pc
        ins = int.from_bytes(self.load(pc, 4), "little")
        op, rd, f3 = ins & 0x7F, ins >> 7 & 31, ins >> 12 & 7
        rs1, rs2, f7 = ins >> 15 & 31, ins >> 20 & 31, ins >> 25
        a, b = x[rs1], x[rs2]
        imm_i = sext(ins >> 20, 12)
        imm_s = sext(f7 << 5 | rd, 12)
        nxt, out = pc + 4, None

        if op == 0x37:
            out = ins & 0xFFFFF000
        elif op == 0x17:
            out = pc + (ins & 0xFFFFF000)
        elif op == 0x6F:
            imm = (ins >> 31) << 20 | (ins >> 12 & 0xFF) << 12 | (ins >> 20 & 1) << 11 | (ins >> 21 & 0x3FF) << 1
            out, nxt = pc + 4, pc + sext(imm, 21)
        elif op == 0x67 and f3 == 0:
            out, nxt = pc + 4, (a + imm_i) & ~1
        elif op == 0x63 and f3 not in (2, 3):
            imm = (ins >> 31) << 12 | (ins >> 7 & 1) << 11 | (ins >> 25 & 0x3F) << 5 | (ins >> 8 & 0xF) << 1
            sa, sb = sext(a, 32), sext(b, 32)
            if {0: a == b, 1: a != b, 4: sa < sb, 5: sa >= sb, 6: a < b, 7: a >= b}[f3]:
                nxt = pc + sext(imm, 13)
        elif op == 0x03 and f3 in (0, 1, 2, 4, 5):
            raw = self.load((a + imm_i) & MASK, 1 << (f3 & 3))
            out = int.from_bytes(raw, "little", signed=f3 < 4)
        elif op == 0x23 and f3 < 3:
            n = 1 << f3
            self.store((a + imm_s) & MASK, (b & ((1 << 8 * n) - 1)).to_bytes(n, "little"))
        elif op == 0x13:
            if f3 == 1 and f7 or f3 == 5 and f7 not in (0, 0x20):
                raise ValueError("illegal")
            out = self.alu(f3, f3 == 5 and f7 == 0x20, a, imm_i & MASK)
        elif op == 0x33 and (f7 == 0 or f7 == 0x20 and f3 in (0, 5)):
            out = self.alu(f3, f7 == 0x20, a, b)
        elif op == 0x0F and f3 == 0:
            pass
        elif ins in (0x73, 0x100073):
            self.halted = True
        elif op == 0x0B:
            self.vector(f3, f7, rd, rs1, rs2, a, imm_i, imm_s)
        else:
            raise ValueError("illegal")

        if nxt % 4:
            raise ValueError("misaligned jump")
        if out is not None and rd:
            x[rd] = out & MASK
        self.pc = nxt & MASK
        self.instret += 1

    @staticmethod
    def alu(f3, alt, a, b):
        sa, sb, sh = sext(a, 32), sext(b, 32), b & 31
        return [a - b if alt else a + b, a << sh, int(sa < sb), int(a < b), a ^ b,
                sa >> sh if alt else a >> sh, a | b, a & b][f3]

    def vector(self, f3, f7, rd, rs1, rs2, a, imm_i, imm_s):
        def need(ok):
            if not ok:
                raise ValueError("illegal")

        v = self.v
        if f3 == 0:
            need(rd < 16)
            v[rd] = self.load((a + imm_i) & MASK, 16)
        elif f3 == 1:
            need(rs2 < 16)
            self.store((a + imm_s) & MASK, v[rs2])
        elif f3 == 2:
            need(rd < 16 and rs1 < 16 and rs2 < 16 and f7 < 3)
            fn = [int.__add__, int.__sub__, int.__mul__][f7]
            lanes = [fn(*(int.from_bytes(r[i:i + 4], "little") for r in (v[rs1], v[rs2]))) & MASK
                     for i in range(0, 16, 4)]
            v[rd] = b"".join(w.to_bytes(4, "little") for w in lanes)
        elif f3 == 3 and f7 == 0:
            need(rd == rs1 == rs2 == 0)
            self.acc = [0] * 16
        elif f3 == 3 and f7 == 1:
            need(rd == 0 and rs1 < 16 and rs2 < 16)
            for i in range(4):
                for j in range(4):
                    self.acc[4 * i + j] = (self.acc[4 * i + j] + sum(
                        sext(v[rs1][4 * i + k], 8) * sext(v[rs2][4 * k + j], 8) for k in range(4))) & MASK
        elif f3 == 3 and f7 == 2:
            need(rd < 16 and rs1 == 0 and rs2 < 4)
            v[rd] = b"".join(w.to_bytes(4, "little") for w in self.acc[4 * rs2:4 * rs2 + 4])
        else:
            need(False)

    def dump(self):
        """Same format as the +dump file written by tb_core.sv."""
        out = [f"halted {int(self.halted)} trapped {int(self.trapped)} instret {self.instret}"]
        out += [f"x{i} {r:08x}" for i, r in enumerate(self.x)]
        out += [f"v{i} {int.from_bytes(r, 'little'):032x}" for i, r in enumerate(self.v)]
        out += [f"acc{i} {r:08x}" for i, r in enumerate(self.acc)]
        for i in range(0, MEM_BYTES, 4):
            w = int.from_bytes(self.mem[i:i + 4], "little")
            if w:
                out.append(f"m{i} {w:08x}")
        return out
