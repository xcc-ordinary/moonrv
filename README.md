# moonrv

Pure-MoonBit **RISC-V user-mode ISA simulator** (RV32IMAC / RV64IMAC) with Linux
syscall emulation — the missing *execution/verification* layer for MoonBit's
growing RISC-V *code-generation* ecosystem.

> Status: **RV32IMAC + RV64IMAC implemented — official compliance 148/148 green.**
> The simulator executes the full official **riscv-tests** user-mode matrix:
> `rv32ui-p` 42, `rv32um-p` 8, `rv32uc-p` 1, `rv32ua-p` 10, `rv64ui-p` 54,
> `rv64um-p` 13, `rv64ua-p` 19, `rv64uc-p` 1, plus real gcc-compiled C programs
> (`hello`, `fib`, `sieve`, `matmul`). **30 tests green** on `wasm` and `wasm-gc`, including
> a **200-case differential corpus checked against `qemu-riscv32` / `qemu-riscv64`**
> (RV32 register, RV32 memory+branch, RV32 jump/upper-imm, RV64 register,
> RV64 memory+branch). See
> [`docs/riscv-tests-results.txt`](docs/riscv-tests-results.txt).
> CLI: `suite | run | bench | coverage | trace | disasm | list | demo`.
> Usable as a **library** (`@moonrv.run / run_hex / trace / disasm`) — see below.

## Why this project

MoonBit already has RISC-V **codegen** — `aurasuisui/rvv` (vector backend),
`Kaida-Amethyst/MoonMIR`, `Kaida-Amethyst/MoonLLVM` — but **no ISA simulator** to
verify that generated instructions actually execute correctly. `moonrv` fills
that oracle gap. It is also a teaching simulator for OS / computer-architecture
courses, and because it is pure MoonBit it runs on `native`, `js`, `wasm` and
`wasm-gc` — and ships a self-contained **browser playground**
(`docs/playground.html`): the `js`-backend engine inlined into one page that
runs / traces / disassembles ELFs with no server.

External baselines (used as differential oracles, **no code copied**):
[spike / riscv-isa-sim](https://github.com/riscv-software-src/riscv-isa-sim) (BSD),
[QEMU](https://www.qemu.org/) (GPL, oracle only),
[mini-rv32ima](https://github.com/cnlohr/mini-rv32ima) (MIT),
[riscv-tests](https://github.com/riscv-software-src/riscv-tests) (BSD).

## Scope

**In scope (implemented):**

- RV32IMAC + RV64IMAC user-mode interpretation (M multiply/divide, A atomics
  LR/SC + AMO, C compressed — toolchains emit RVC by default)
- Zicsr + machine-mode CSR subset; MRET; FENCE
- ELF32/ELF64 loading, PT_LOAD mapping, `tohost` lookup, stack setup
- Linux syscall emulation subset: exit / exit_group / write / writev / read /
  brk / mmap / munmap / getpid / gettimeofday
- CLI: `suite | run | bench | coverage | trace | disasm | list | demo`

**Out of scope (explicit future work, see [`docs/scope.md`](docs/scope.md)):**
S-mode / Sv32 / Sv39 MMU / page tables / virtio / booting xv6 or Linux
(full-system simulation); F/D floating point; V vector; GDB stub.

## Browser playground

`docs/playground.html` is a single self-contained page: the `js`-backend engine
is inlined, with sample ELFs (exit-42, hello, fib, sieve, matmul) and run / trace
/ disassemble buttons. Open it directly in a browser — no server, no network.
Rebuild after engine changes:

```bash
moon build playground --target js
python3 scripts/gen_playground.py   # re-inlines engine + samples into docs/playground.html
```

## Architecture

See [`docs/architecture.md`](docs/architecture.md) for design rationale and a
teaching walkthrough (package layering, RV32/RV64 isolation, limb multiply,
long division, the wasm function-size lesson, verification methodology).

| Package    | Responsibility                                            |
| ---------- | --------------------------------------------------------- |
| `isa`      | decoder (RV32I + Zicsr + RV64 `*W` + A atomics), RV32/RV64 RVC expanders, disassembler |
| `machine`  | register file (x0 hardwired zero) + minimal CSR file       |
| `memory`   | flat little-endian base-relative guest memory (u8/u16/u32/u64) |
| `elf`      | ELF32 (`elf.mbt`) + ELF64 (`elf64.mbt`) loaders: PT_LOAD mapping + `tohost` lookup |
| `exec`     | RV32 hart step / run loop, Linux syscalls, LR/SC reservation, tohost pass/fail |
| `exec64`   | RV64 hart (Int64) sharing the `isa` decoder; RV64M high-multiply / long-division |
| `suite`    | embedded riscv-tests ELFs (hex) + C demos, runner, trace/disasm, QEMU differential corpus |
| `moonrv` (root) | lightweight public library API (`api.mbt`): `run / run_hex / trace / disasm / hex_bytes`, no test data |
| `examples` | self-contained downstream demo running a tiny ELF through the public API |
| `cmd/moonrv` | CLI: `suite` / `run` / `bench` / `coverage` / `trace` / `disasm` / `list` / `demo` |
| `scripts`  | `gen_diff.py` — seeded random-program generator checked against QEMU |

## Quickstart

```bash
moon update
moon test --target wasm        # 30 tests: 148/148 compliance + C demos + 200-case QEMU diff
moon test --target wasm-gc
moon run cmd/moonrv --target wasm -- suite          # riscv-tests: 148/148 passed
moon run cmd/moonrv --target wasm -- run fib        # fib20=6765 / pid=1 / OK
moon run cmd/moonrv --target wasm -- bench          # sieve RV32 vs RV64 instruction counts
moon run cmd/moonrv --target wasm -- coverage       # dynamic instruction-family coverage
moon run cmd/moonrv --target wasm -- trace hello 12 # single-step trace (ABI reg names)
moon run cmd/moonrv --target wasm -- disasm rv32ui-p-add 20
moon run examples --target wasm                   # library API demo: exit=42 + trace
```

The official suite ELFs are vendored under [`testdata/`](testdata) (built from
riscv-tests source, BSD) and embedded into the `suite` package so the whole
compliance run is reproducible with `moon test` on any backend — no filesystem
or external oracle required.

## Library API (mooncakes)

`moonrv` is also a reusable library, not just a CLI. Add it to your module:

```bash
moon add xcc-ordinary/moonrv
```

```moonbit
import { "xcc-ordinary/moonrv" }

fn main {
  let bytes : Array[Int] = /* a RISC-V ELF file */
  match @moonrv.run(bytes) {
    Some(r) => println("exit=\{r.exit_code} steps=\{r.steps} stdout=\{r.stdout}")
    None => println("not a loadable RISC-V ELF")
  }
}
```

Public surface (root package `api.mbt`, carries no embedded test images):

- `run(data : Array[Int]) -> Result?` — load + execute, auto-dispatch RV32/RV64
- `run_hex(hex : String) -> Result?` — decode a hex ELF and run it
- `trace(data, max_steps) -> Array[String]` — single-step RV32 trace
- `disasm(data, count) -> Array[String]` — disassemble from the entry point
- `hex_bytes(s) -> Array[Int]` — hex decoder
- `Result { pass, fail_code, bad_word, steps, exit_code, stdout }`

A complete, self-contained example lives in [`examples/`](examples).

## Verification plan

1. **riscv-tests** official compliance suite → pass/fail matrix.
   **Done: 148/148 pass** — `rv32ui` 42, `rv32um` 8, `rv32uc` 1, `rv32ua` 10,
   `rv64ui` 54, `rv64um` 13, `rv64ua` 19, `rv64uc` 1
   ([`docs/riscv-tests-results.txt`](docs/riscv-tests-results.txt)). The `-v-`
   (virtual-memory) variants are out of scope (they exercise the MMU).
2. **Differential testing** vs `qemu-riscv32` / `qemu-riscv64`. **Done:**
   `scripts/gen_diff.py` generates five seeded families — RV32IM register,
   RV32 memory+branch (sp-relative scratch), RV32 jump/upper-immediate
   (LUI/AUIPC/JAL/JALR + I-type), RV64IM(+W) register, and RV64 memory+branch —
   runs them on QEMU for reference exit codes, and emits a frozen 200-case corpus
   (`suite/diff_wbtest.mbt`) replayed by `moon test`. A dedicated CI job
   regenerates the corpus against QEMU on every run, so a semantic divergence
   fails the build.
3. **Real C programs**: freestanding gcc-compiled kernels (`fib.c`, `sieve.c`,
   `matmul.c`, `-O2`, no libc) run end-to-end, exercising the wider syscall
   subset, stack, `.data` initializers and nested-loop multiply. The `matmul`
   checksum is cross-checked against QEMU and an independent Python reference.
4. **Benchmarks**: `moonrv bench` reports executed-instruction counts for the
   sieve kernel on RV32 and RV64. Dhrystone / CoreMark vs spike is future work.

## Origin & license

Original implementation in MoonBit. Specifications referenced: RISC-V ISA manuals
(Unprivileged / Privileged). spike, QEMU and riscv-tests are used **only as
behavioral oracles / test fixtures**; no GPL code is copied into this project.
Licensed under **MIT** (see [`LICENSE`](LICENSE)).

Independent from the author's other contest projects `moonjudge` (competitive
judging) and `moonexfat` (exFAT forensics) — different domain, no shared core.