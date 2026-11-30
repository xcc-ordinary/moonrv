#!/usr/bin/env python3
"""Differential corpus for moonrv against QEMU (five seeded families).

  RV32 register, RV32 memory+branch, RV32 jump/upper-immediate,
  RV64 register, RV64 memory+branch.

Each program is assembled with the RISC-V cross toolchain into a proper static
ELF, run on QEMU for the reference exit code (low 8 bits), and emitted as a
MoonBit regression test replayed by `moon test`. qemu-user needs the executable
bit, so the temporary ELF is chmod 0755 before running.
"""
import os, random, subprocess, sys

SEED = 20261201
N = 40
OUT = sys.argv[1] if len(sys.argv) > 1 else "diff_wbtest.mbt"
ECALL = 0x00000073

def addi(rd, rs1, imm):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x13

def rtype(f7, f3, rd, rs1, rs2, op=0x33):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op

def load(f3, rd, rs1, imm):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | 0x03

def store(f3, rs1, rs2, imm):
    imm &= 0xFFF
    return (((imm >> 5) & 0x7F) << 25) | (rs2 << 20) | (rs1 << 15) | \
        (f3 << 12) | ((imm & 0x1F) << 7) | 0x23

def branch(f3, rs1, rs2, imm):
    b12 = (imm >> 12) & 1; b11 = (imm >> 11) & 1
    b10_5 = (imm >> 5) & 0x3F; b4_1 = (imm >> 1) & 0xF
    return (b12 << 31) | (b10_5 << 25) | (rs2 << 20) | (rs1 << 15) | \
        (f3 << 12) | (b4_1 << 8) | (b11 << 7) | 0x63

def lui(rd, up):
    return ((up & 0xFFFFF) << 12) | (rd << 7) | 0x37

def auipc(rd, up):
    return ((up & 0xFFFFF) << 12) | (rd << 7) | 0x17

def jal(rd, imm):
    b20 = (imm >> 20) & 1; b10_1 = (imm >> 1) & 0x3FF
    b11 = (imm >> 11) & 1; b19_12 = (imm >> 12) & 0xFF
    return (b20 << 31) | (b10_1 << 21) | (b11 << 20) | (b19_12 << 12) | \
        (rd << 7) | 0x6F

def jalr(rd, rs1, imm):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x67

def itype(f3, rd, rs1, imm):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | 0x13

def shift(f3, rd, rs1, sh, f7=0):
    return (f7 << 25) | (sh << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | 0x13

OPS = [(0x00,0),(0x20,0),(0x00,1),(0x00,2),(0x00,3),(0x00,4),
       (0x00,5),(0x20,5),(0x00,6),(0x00,7),
       (0x01,0),(0x01,1),(0x01,4),(0x01,5),(0x01,6),(0x01,7)]
OPS_W = [(0x00,0),(0x20,0),(0x00,1),(0x00,5),(0x20,5),
         (0x01,0),(0x01,4),(0x01,5),(0x01,6),(0x01,7)]

def nonsp(rng):
    return rng.choice([r for r in range(32) if r != 2])

def make_reg_program(rng, rv64=False):
    words = [addi(r, 0, rng.randint(-1024, 1023)) for r in range(1, 32)]
    for _ in range(24):
        if rv64 and rng.random() < 0.4:
            f7, f3 = rng.choice(OPS_W)
            words.append(rtype(f7, f3, rng.randint(0,31), rng.randint(0,31),
                               rng.randint(0,31), op=0x3B))
        else:
            f7, f3 = rng.choice(OPS)
            words.append(rtype(f7, f3, rng.randint(0,31), rng.randint(0,31),
                               rng.randint(0,31)))
    words += [addi(10, rng.randint(0,31), 0), addi(17, 0, 93), ECALL]
    return words

def make_mem_program(rng):
    words = [addi(r, 0, rng.randint(-1024, 1023)) for r in range(1, 32) if r != 2]
    s1, s2 = nonsp(rng), nonsp(rng)
    words.append(store(2, 2, s1, -8))
    words.append(store(2, 2, s2, -16))
    l1, l2 = nonsp(rng), nonsp(rng)
    words.append(load(2, l1, 2, -8))
    words.append(load(2, l2, 2, -16))
    f7, f3 = rng.choice(OPS)
    acc = nonsp(rng)
    words.append(rtype(f7, f3, acc, l1, l2))
    words.append(branch(rng.choice([0,1,4,5,6,7]), nonsp(rng), nonsp(rng), 8))
    words.append(addi(acc, 0, rng.randint(-1024, 1023)))
    words += [addi(10, acc, 0), addi(17, 0, 93), ECALL]
    return words

def make_jump_program(rng):
    words = []
    words.append(lui(5, rng.randint(0, 0xFFFFF)))
    words.append(addi(5, 5, rng.randint(-2048, 2047)))
    words.append(itype(2, 6, 5, rng.randint(-2048, 2047)))   # slti
    words.append(itype(3, 7, 5, rng.randint(-2048, 2047)))   # sltiu
    words.append(itype(7, 8, 5, rng.randint(-2048, 2047)))   # andi
    words.append(itype(6, 9, 5, rng.randint(-2048, 2047)))   # ori
    words.append(itype(4, 11, 5, rng.randint(-2048, 2047)))  # xori
    words.append(shift(1, 12, 5, rng.randint(0, 31)))        # slli
    words.append(shift(5, 13, 5, rng.randint(0, 31)))        # srli
    words.append(shift(5, 14, 5, rng.randint(0, 31), 0x20))  # srai
    words.append(jal(0, 8))                                  # forward JAL
    words.append(addi(15, 0, rng.randint(-2048, 2047)))      # skipped
    words.append(auipc(1, 0))                                # AUIPC + JALR block
    words.append(addi(1, 1, 16))
    words.append(jalr(0, 1, 0))
    words.append(addi(16, 0, 99))                            # skipped
    words.append(rtype(0x00, 4, 10, 6, 7))                   # xor results into a0
    for r in (8, 9, 11, 12, 13, 14):
        words.append(rtype(0x00, 4, 10, 10, r))
    words += [addi(17, 0, 93), ECALL]
    return words

def build_elf(words, march, mabi):
    src = "/tmp/diff_prog.S"; out = "/tmp/diff_prog.elf"
    with open(src, "w") as f:
        f.write(".option norvc\n.globl _start\n_start:\n")
        for w in words:
            f.write(".word 0x%08x\n" % (w & 0xFFFFFFFF))
    subprocess.run(["riscv64-unknown-elf-gcc", "-march=" + march, "-mabi=" + mabi,
                    "-nostdlib", "-static", "-Wl,-e,_start", "-o", out, src],
                   check=True, capture_output=True)
    with open(out, "rb") as f:
        return f.read()

def run_qemu(qemu, elf):
    tmp = "/tmp/diff_run.elf"
    with open(tmp, "wb") as f:
        f.write(elf)
    os.chmod(tmp, 0o755)
    return subprocess.run([qemu, tmp], capture_output=True, timeout=10).returncode & 0xFF

def collect(rng, maker, march, mabi, qemu, rv64=False):
    pairs = []
    for _ in range(N):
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
    lines += ["]", "", "///|", 'test "differential: %s" {' % name,
              "  for pair in %s {" % name,
              "    let (hex, expected) = pair",
              "    match run_data(hex_bytes(hex)) {",
              "      Some(r) => assert_eq((r.exit_code & 0xFFL).to_int(), expected)",
              "      None => assert_eq(true, false)",
              "    }", "  }", "}", ""]

def main():
    rng = random.Random(SEED)
    reg32 = collect(rng, make_reg_program, "rv32ima", "ilp32", "qemu-riscv32")
    mem32 = collect(rng, make_mem_program, "rv32ima", "ilp32", "qemu-riscv32")
    jump32 = collect(rng, make_jump_program, "rv32ima", "ilp32", "qemu-riscv32")
    reg64 = collect(rng, lambda r, _: make_reg_program(r, True), "rv64ima", "lp64",
                    "qemu-riscv64", rv64=True)
    mem64 = collect(rng, make_mem_program, "rv64ima", "lp64", "qemu-riscv64")
    lines = ["///|",
             "// Differential corpora generated against QEMU (seed %d)." % SEED,
             "// RV32 register / memory+branch / jump+upper-imm, RV64 register /",
             "// memory+branch. Each entry: (ELF hex, reference exit code low 8 bits).",
             ""]
    emit_test(lines, "diff_reg32_corpus", reg32)
    emit_test(lines, "diff_mem32_corpus", mem32)
    emit_test(lines, "diff_jump32_corpus", jump32)
    emit_test(lines, "diff_reg64_corpus", reg64)
    emit_test(lines, "diff_mem64_corpus", mem64)
    with open(OUT, "w") as f:
        f.write("\n".join(lines) + "\n")
    print("reg32=%d mem32=%d jump32=%d reg64=%d mem64=%d -> %s" %
          (len(reg32), len(mem32), len(jump32), len(reg64), len(mem64), OUT))

if __name__ == "__main__":
    main()