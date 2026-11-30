#!/usr/bin/env python3
"""Generate a differential corpus for moonrv against QEMU.

Three families, all seeded and reproducible:
  * RV32IM register programs      -> qemu-riscv32
  * RV32 memory + branch programs -> qemu-riscv32 (sp-relative scratch)
  * RV64IM (+W) register programs -> qemu-riscv64

Each program is assembled with the RISC-V cross toolchain into a proper static
ELF, run on QEMU for the reference exit code (low 8 bits), and emitted as a
MoonBit regression test replayed by `moon test`. qemu-user needs the executable
bit, so the temporary ELF is chmod 0755 before running.
"""
import os, random, subprocess, sys

SEED = 20261130
NREG = 40      # RV32 register programs
NMEM = 40      # RV32 memory + branch programs
NREG64 = 40    # RV64 register programs
OUT = sys.argv[1] if len(sys.argv) > 1 else "diff_wbtest.mbt"
ECALL = 0x00000073

def addi(rd, rs1, imm):
    imm &= 0xFFF
    return (imm << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x13

def rtype(f7, f3, rd, rs1, rs2, op=0x33):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op

def load(f3, rd, rs1, imm):
    imm &= 0xFFF
    return (imm << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | 0x03

def store(f3, rs1, rs2, imm):
    imm &= 0xFFF
    hi = (imm >> 5) & 0x7F
    lo = imm & 0x1F
    return (hi << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (lo << 7) | 0x23

def branch(f3, rs1, rs2, imm):
    b12 = (imm >> 12) & 1
    b11 = (imm >> 11) & 1
    b10_5 = (imm >> 5) & 0x3F
    b4_1 = (imm >> 1) & 0xF
    return (b12 << 31) | (b10_5 << 25) | (rs2 << 20) | (rs1 << 15) | \
        (f3 << 12) | (b4_1 << 8) | (b11 << 7) | 0x63

# base integer + M register ops (funct7, funct3)
OPS = [
    (0x00,0),(0x20,0),(0x00,1),(0x00,2),(0x00,3),(0x00,4),
    (0x00,5),(0x20,5),(0x00,6),(0x00,7),
    (0x01,0),(0x01,1),(0x01,4),(0x01,5),(0x01,6),(0x01,7),
]
# RV64 W-word ops (funct7, funct3) on opcode 0x3B
OPS_W = [(0x00,0),(0x20,0),(0x00,1),(0x00,5),(0x20,5),
         (0x01,0),(0x01,4),(0x01,5),(0x01,6),(0x01,7)]

def nonsp(rng):
    return rng.choice([r for r in range(32) if r != 2])

def make_reg_program(rng, rv64=False):
    words = []
    for r in range(1, 32):
        words.append(addi(r, 0, rng.randint(-1024, 1023)))
    for _ in range(24):
        if rv64 and rng.random() < 0.4:
            f7, f3 = rng.choice(OPS_W)
            words.append(rtype(f7, f3, rng.randint(0,31), rng.randint(0,31),
                               rng.randint(0,31), op=0x3B))
        else:
            f7, f3 = rng.choice(OPS)
            words.append(rtype(f7, f3, rng.randint(0,31), rng.randint(0,31),
                               rng.randint(0,31)))
    words.append(addi(10, rng.randint(0,31), 0))
    words.append(addi(17, 0, 93))
    words.append(ECALL)
    return words

def make_mem_program(rng):
    words = []
    for r in range(1, 32):
        if r == 2:
            continue  # keep the stack pointer intact
        words.append(addi(r, 0, rng.randint(-1024, 1023)))
    s1, s2 = nonsp(rng), nonsp(rng)
    words.append(store(2, 2, s1, -8))    # sw s1, -8(sp)
    words.append(store(2, 2, s2, -16))   # sw s2, -16(sp)
    l1, l2 = nonsp(rng), nonsp(rng)
    words.append(load(2, l1, 2, -8))     # lw l1, -8(sp)
    words.append(load(2, l2, 2, -16))    # lw l2, -16(sp)
    f7, f3 = rng.choice(OPS)
    acc = nonsp(rng)
    words.append(rtype(f7, f3, acc, l1, l2))
    # forward conditional branch over one instruction (offset +8); never loops
    words.append(branch(rng.choice([0,1,4,5,6,7]), nonsp(rng), nonsp(rng), 8))
    words.append(addi(acc, 0, rng.randint(-1024, 1023)))  # conditionally skipped
    words.append(addi(10, acc, 0))
    words.append(addi(17, 0, 93))
    words.append(ECALL)
    return words

def build_elf(words, march, mabi):
    src = "/tmp/diff_prog.S"
    out = "/tmp/diff_prog.elf"
    with open(src, "w") as f:
        f.write(".option norvc\n.globl _start\n_start:\n")
        for w in words:
            f.write(".word 0x%08x\n" % (w & 0xFFFFFFFF))
    subprocess.run(
        ["riscv64-unknown-elf-gcc", "-march=" + march, "-mabi=" + mabi,
         "-nostdlib", "-static", "-Wl,-e,_start", "-o", out, src],
        check=True, capture_output=True)
    with open(out, "rb") as f:
        return f.read()

def run_qemu(qemu, elf):
    tmp = "/tmp/diff_run.elf"
    with open(tmp, "wb") as f:
        f.write(elf)
    os.chmod(tmp, 0o755)
    p = subprocess.run([qemu, tmp], capture_output=True, timeout=10)
    return p.returncode & 0xFF

def collect(rng, maker, march, mabi, qemu, n, rv64=False):
    pairs = []
    for _ in range(n):
        words = maker(rng, rv64) if rv64 else maker(rng)
        elf = build_elf(words, march, mabi)
        try:
            pairs.append((elf.hex(), run_qemu(qemu, elf)))
        except Exception:
            continue
    return pairs

def emit_test(lines, name, corpus):
    lines.append("///|")
    lines.append('let %s : Array[(String, Int)] = [' % name)
    for h, c in corpus:
        lines.append('  ("%s", %d),' % (h, c))
    lines.append("]")
    lines.append("")
    lines.append("///|")
    lines.append('test "differential: %s" {' % name)
    lines.append("  for pair in %s {" % name)
    lines.append("    let (hex, expected) = pair")
    lines.append("    match run_data(hex_bytes(hex)) {")
    lines.append("      Some(r) => assert_eq((r.exit_code & 0xFFL).to_int(), expected)")
    lines.append("      None => assert_eq(true, false)")
    lines.append("    }")
    lines.append("  }")
    lines.append("}")
    lines.append("")

def main():
    rng = random.Random(SEED)
    reg32 = collect(rng, make_reg_program, "rv32ima", "ilp32", "qemu-riscv32", NREG)
    mem32 = collect(rng, make_mem_program, "rv32ima", "ilp32", "qemu-riscv32", NMEM)
    reg64 = collect(rng, lambda r, _: make_reg_program(r, rv64=True),
                    "rv64ima", "lp64", "qemu-riscv64", NREG64, rv64=True)
    lines = ["///|",
             "// Differential corpora generated against QEMU (seed %d)." % SEED,
             "// RV32 register, RV32 memory+branch, RV64 register. Each entry is",
             "// (ELF hex, reference exit code low 8 bits); run_data dispatches 32/64.",
             ""]
    emit_test(lines, "diff_reg32_corpus", reg32)
    emit_test(lines, "diff_mem32_corpus", mem32)
    emit_test(lines, "diff_reg64_corpus", reg64)
    with open(OUT, "w") as f:
        f.write("\n".join(lines) + "\n")
    print("generated reg32=%d mem32=%d reg64=%d -> %s" %
          (len(reg32), len(mem32), len(reg64), OUT))

if __name__ == "__main__":
    main()