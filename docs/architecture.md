# moonrv architecture & design notes

This document explains *how* moonrv is built and *why* the key decisions were
made. It is meant both as a map for contributors and as a teaching companion for
an OS / computer-architecture course.

## 1. The problem: an execution oracle for MoonBit's RISC-V ecosystem

MoonBit has growing RISC-V **code generation** (vector backends, MIR/LLVM
lowering), but a code generator is only trustworthy if something can *execute*
the instructions it emits and check the result. That executor is an **ISA
simulator**. `moonrv` is that missing oracle: a pure-MoonBit, user-mode RISC-V
interpreter that runs on every MoonBit backend (`native`, `js`, `wasm`,
`wasm-gc`), so it can sit inside a browser, a CI job, or a judging pipeline.

We deliberately scope to **user mode** (no MMU / S-mode / virtio). The official
`riscv-tests` `-p-` (physical, user-mode) matrix is the acceptance target; the
`-v-` (virtual-memory) variants need page tables and are out of scope.

## 2. Package layering

```
isa  ──►  machine ──►  exec   (RV32 hart, Int)
 │           │          │
 │           └────────► exec64 (RV64 hart, Int64)
 ▼                      │
memory ◄── elf ◄────────┤
                        ▼
                   suite (embedded ELFs + runner + differential corpus)
                        ▼
                   moonrv (root public API)  ──► examples / cmd/moonrv
```

- **`isa`** — pure decoder + disassembler. Turns a 32-bit word (or a 16-bit RVC
  halfword expanded to 32 bits) into an `Instr` enum. No state, no execution.
  Shared by both harts so RV32 and RV64 decode identically.
- **`machine`** — register file (x0 hardwired to zero) and a minimal CSR file.
- **`memory`** — flat, little-endian, base-relative guest memory with
  u8/u16/u32/u64 accessors. Unaligned accesses are performed byte-by-byte.
- **`elf`** — ELF32/ELF64 loaders: map `PT_LOAD` segments, find `tohost`, set the
  entry point.
- **`exec` / `exec64`** — the two harts. Each owns registers + memory + CSRs + pc
  and a `step()` / `run()` loop, Linux syscall emulation, and the LR/SC
  reservation.
- **`suite`** — vendored riscv-tests ELFs stored as **hex strings** (see §6), the
  unified runner, and the frozen QEMU differential corpus.
- **`moonrv` (root)** — the lightweight public API (`run / run_hex / trace /
  disasm`), carrying no test data, for downstream `moon add` users.

## 3. Why two harts instead of one generic hart

RV32 registers are 32-bit; RV64 registers are 64-bit. MoonBit `Int` is 32-bit and
`Int64` is 64-bit. A single hart parameterised over width would either widen
every RV32 operation to 64 bits (slower, and easy to get sign-extension wrong) or
need a generic abstraction MoonBit does not ergonomically support.

Instead we keep **`exec` (Int) and `exec64` (Int64) separate**, sharing only the
`isa` decoder. This protects the already-verified RV32 path from RV64 changes:
the RV64 `*W` instructions (ADDW, SLLW, MULW…) sign-extend the low 32 bits, and
RV64M high-multiply / unsigned divide use explicit algorithms (§4). The cost is
some duplicated dispatch scaffolding; the benefit is independent, auditable
verification of each width.

## 4. Two algorithms worth reading

**RV64M high multiply (`mulhu`).** A 64×64→128 product is built from 16-bit
limbs (grade-school multiplication) so no 128-bit integer type is needed. RV32
`mulhu` uses the same limb idea at 32 bits. This avoids relying on host widening
mul and keeps the result identical across backends.

**Unsigned divide / remainder (`divu`, `remu`).** Implemented as binary
long division (shift-and-subtract, 64 or 32 iterations). It is slower than a
host divide but is trivially correct and backend-independent — the right trade
for a verification oracle.

## 5. Atomics, CSRs and traps

- **A extension** — single-hart LR/SC tracks a reservation *address*; any
  intervening store clears it, so SC fails iff the reservation was lost. AMOs
  (swap/add/xor/and/or/min/max/minu/maxu) run in W and D widths.
- **Zicsr** — a flat 4096-entry CSR array; `mhartid` reads 0; `mcycle`/`minstret`
  (0xB00/0xB02) are read-only counters reflecting retired instructions. MRET
  jumps to `mepc`. We do not model PMP / delegation / privilege side effects.
- **Pass/fail** — the riscv-tests `tohost` mailbox: `(testnum << 1) | 1` is a
  failure; `exit(0)` / `tohost = 1` is a pass. Freestanding C programs instead
  use the Linux `exit` syscall, captured as `exit_code`.

## 6. The wasm function-size lesson

Embedding 148 ELF images as integer literals produced a single MoonBit function
whose wasm body exceeded the ~7.6 MB function-body limit and failed to compile.
The fix: store each image as a **hex string** (which lands in the wasm *data*
segment, not a function body) and decode it at runtime with `hex_bytes`. This is
why `suite/data.mbt` is a table of strings rather than byte arrays.

## 7. Verification methodology

1. **Official compliance** — 148/148 riscv-tests user-mode cases, vendored and
   replayed by `moon test` on every backend (no filesystem or oracle needed).
2. **Differential fuzzing** — `scripts/gen_diff.py` emits three seeded families
   (RV32 register, RV32 memory+branch, RV64 register), assembles them with the
   cross toolchain, runs them on QEMU for reference exit codes, and freezes a
   120-case corpus. CI regenerates it against QEMU each run, so a semantic
   divergence fails the build. qemu-user requires the executable bit on the ELF
   (a subtle source of false mismatches during development).
3. **Real C programs** — freestanding `-O2` kernels (`fib`, `sieve`) exercise the
   wider syscall subset and C stack frames.
4. **Benchmarks** — `moonrv bench` reports retired-instruction counts (sieve on
   RV32 vs RV64). Dhrystone/CoreMark vs spike is future work.

## 8. Reproducing the toolchain artifacts

The vendored ELFs are built from riscv-tests source with
`gcc-riscv64-unknown-elf` (`make XLEN=32/64 RISCV_PREFIX=riscv64-unknown-elf-`).
The C demos are freestanding (`-nostdlib -ffreestanding`, inline ecall wrappers)
because the cross toolchain ships no libc headers. See `testdata/README.md`.