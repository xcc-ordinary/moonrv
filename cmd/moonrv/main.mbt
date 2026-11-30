// moonrv CLI: pure-MoonBit RISC-V user-mode ISA simulator.
// Week-1 milestone: `suite` runs the embedded official riscv-tests rv32ui-p
// suite, `run <name>` runs one embedded ELF (e.g. hello), `demo` runs the
// walking-skeleton program. File-based loading uses the same @elf loader.

///|
fn main {
  let args = @env.args()
  if args.length() >= 2 {
    match args[1] {
      "demo" => demo()
      "suite" => run_suite()
      "list" => list_images()
      "run" =>
        if args.length() >= 3 {
          run_image(args[2])
        } else {
          println("usage: moonrv run <name>   (see: moonrv list)")
        }
      "trace" =>
        if args.length() >= 3 {
          let mut max = 60
          if args.length() >= 4 {
            max = parse_int(args[3], 60)
          }
          trace_image(args[2], max)
        } else {
          println("usage: moonrv trace <name> [max]")
        }
      "disasm" =>
        if args.length() >= 3 {
          let mut count = 30
          if args.length() >= 4 {
            count = parse_int(args[3], 30)
          }
          disasm_image(args[2], count)
        } else {
          println("usage: moonrv disasm <name> [count]")
        }
      "bench" =>
        if args.length() >= 3 {
          bench_image(args[2])
        } else {
          bench_image("sieve-rv32")
          bench_image("sieve-rv64")
        }
      "coverage" => coverage_report()
      _ => print_usage()
    }
  } else {
    print_usage()
  }
}

///|
fn print_usage() -> Unit {
  println("moonrv - pure-MoonBit RISC-V user-mode ISA simulator")
  println("")
  println("usage:")
  println("  moonrv suite          Run the official riscv-tests suite (148 tests)")
  println("  moonrv run <name>     Run one embedded ELF (e.g. hello, fib)")
  println("  moonrv bench [name]   Instruction-count benchmark (default: sieve)")
  println("  moonrv coverage       Dynamic instruction-family coverage report")
  println("  moonrv trace <name> [max]   Single-step trace an RV32 image")
  println("  moonrv disasm <name> [n]    Disassemble an RV32 image")
  println("  moonrv list           List embedded ELF images")
  println("  moonrv demo           Run the walking-skeleton RV32I demo")
}

///|
fn parse_int(s : String, default : Int) -> Int {
  let mut n = 0
  let mut any = false
  for c in s {
    if c >= '0' && c <= '9' {
      n = n * 10 + (c.to_int() - 48)
      any = true
    } else {
      return default
    }
  }
  if any {
    n
  } else {
    default
  }
}

///|
fn trace_image(name : String, max : Int) -> Unit {
  match @suite.lookup(name) {
    Some(data) =>
      for line in @suite.trace_data(data, max) {
        println(line)
      }
    None => println("unknown image: \{name}   (see: moonrv list)")
  }
}

///|
fn disasm_image(name : String, count : Int) -> Unit {
  match @suite.lookup(name) {
    Some(data) =>
      for line in @suite.disasm_data(data, count) {
        println(line)
      }
    None => println("unknown image: \{name}   (see: moonrv list)")
  }
}

///|
fn run_suite() -> Unit {
  let mut passed = 0
  let mut total = 0
  for entry in @suite.registry() {
    let (name, data) = entry
    if name == "hello" || name == "fib" || name == "sieve-rv32" ||
      name == "sieve-rv64" || name == "matmul-rv32" || name == "matmul-rv64" {
      continue
    }
    total = total + 1
    match @suite.run_data(data) {
      Some(hart) =>
        if hart.pass {
          passed = passed + 1
          println("PASS \{name}")
        } else {
          println(
            "FAIL \{name} code=\{hart.fail_code} bad_word=\{hart.bad_word}",
          )
        }
      None => println("LOADFAIL \{name}")
    }
  }
  println("----")
  println("riscv-tests: \{passed}/\{total} passed")
}

///|
fn run_image(name : String) -> Unit {
  match @suite.lookup(name) {
    Some(data) =>
      match @suite.run_data(data) {
        Some(hart) => {
          let out = hart.stdout
          if out.length() > 0 {
            println(out)
          }
          if hart.pass {
            println("[PASS] \{name} (exit=\{hart.exit_code}, steps=\{hart.steps})")
          } else {
            println(
              "[FAIL] \{name} code=\{hart.fail_code} bad_word=\{hart.bad_word}",
            )
          }
        }
        None => println("invalid ELF image: \{name}")
      }
    None => println("unknown image: \{name}   (see: moonrv list)")
  }
}

///|
fn bench_image(name : String) -> Unit {
  match @suite.lookup(name) {
    Some(data) =>
      match @suite.run_data(data) {
        Some(hart) => {
          let out = hart.stdout
          if out.length() > 0 {
            println(out)
          }
          println(
            "[bench] \{name}: \{hart.steps} instructions, exit=\{hart.exit_code}",
          )
        }
        None => println("invalid ELF image: \{name}")
      }
    None => println("unknown image: \{name}   (see: moonrv list)")
  }
}

///|
fn list_images() -> Unit {
  for entry in @suite.registry() {
    let (name, _) = entry
    println(name)
  }
}

///|
fn demo() -> Unit {
  let mem = @memory.Memory::new(64)
  mem.write_u32(0, 0x00500093) // addi x1, x0, 5
  mem.write_u32(4, 0x00108133) // add  x2, x1, x1
  mem.write_u32(8, 0x05D00893) // addi x17, x0, 93 (exit)
  mem.write_u32(12, 0x00000073) // ecall
  let hart = @exec.Hart::new(mem)
  ignore(hart.run(100))
  println(
    "demo finished: x1=\{hart.regs.get(1)} x2=\{hart.regs.get(2)} (expected x1=5 x2=10)",
  )
}

///|
fn coverage_report() -> Unit {
  let n = @isa.family_count()
  let total = Array::make(n, 0)
  let mut images = 0
  for entry in @suite.registry() {
    let (_, data) = entry
    let c = @suite.coverage_data(data)
    for i = 0; i < n; i = i + 1 {
      total[i] = total[i] + c[i]
    }
    images = images + 1
  }
  let mut grand = 0
  println("dynamic instruction-family coverage over \{images} embedded images:")
  for i = 0; i < n; i = i + 1 {
    if total[i] > 0 {
      println("  \{@isa.family_name(i)}: \{total[i]}")
      grand = grand + total[i]
    }
  }
  println("----")
  println("total executed instructions: \{grand}")
}