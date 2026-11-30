///|
// Public library API for moonrv: load and execute a RISC-V user-mode ELF image
// (RV32IMAC or RV64IMAC) entirely in MoonBit. This package is the lightweight
// entry point for downstream users; it carries no embedded test images.
//
//   let result = @moonrv.run(bytes)   // bytes : Array[Int] of the ELF file
//   match result {
//     Some(r) => println("exit=\{r.exit_code} steps=\{r.steps}")
//     None => println("not a valid ELF")
//   }

///|
// Outcome of running one image. `pass`/`fail_code` follow the riscv-tests tohost
// convention; `exit_code` is the Linux exit(n) argument; `stdout` captures write
// syscalls; `steps` counts retired instructions; `bad_word` is the offending
// encoding when an unsupported instruction is hit (0 otherwise).
pub struct Result {
  pass : Bool
  fail_code : Int64
  bad_word : Int
  steps : Int
  exit_code : Int64
  stdout : String
}

///|
fn hex_val(c : Char) -> Int {
  match c {
    '0'..='9' => c.to_int() - 48
    'a'..='f' => c.to_int() - 87
    'A'..='F' => c.to_int() - 55
    _ => 0
  }
}

///|
// Decode a hex string into a byte array (each element 0..255).
pub fn hex_bytes(s : String) -> Array[Int] {
  let out = []
  let mut hi = -1
  for c in s {
    let v = hex_val(c)
    if hi < 0 {
      hi = v
    } else {
      out.push(hi * 16 + v)
      hi = -1
    }
  }
  out
}

///|
// Load and run an ELF image, dispatching on ELF class (32 vs 64). Returns None
// if the bytes are not a loadable RISC-V ELF. Execution is bounded to 2_000_000
// instructions to guarantee termination.
pub fn run(data : Array[Int]) -> Result? {
  if data.length() > 4 && data[4] == 2 {
    match @elf.load64(data) {
      Some(e) => {
        let h = @exec64.Hart64::new_at(e.mem, e.entry, e.tohost)
        ignore(h.run(2000000))
        Some(
          {
            pass: h.pass,
            fail_code: h.fail_code,
            bad_word: h.bad_word,
            steps: h.steps,
            exit_code: h.exit_code,
            stdout: h.stdout_string(),
          },
        )
      }
      None => None
    }
  } else {
    match @elf.load(data) {
      Some(e) => {
        let h = @exec.Hart::new_at(e.mem, e.entry, e.tohost)
        ignore(h.run(2000000))
        Some(
          {
            pass: h.pass,
            fail_code: h.fail_code.to_int64(),
            bad_word: h.bad_word,
            steps: h.steps,
            exit_code: h.exit_code.to_int64(),
            stdout: h.stdout_string(),
          },
        )
      }
      None => None
    }
  }
}

///|
// Convenience: decode a hex-encoded ELF and run it.
pub fn run_hex(hex : String) -> Result? {
  run(hex_bytes(hex))
}

///|
fn pc_hex(pc : Int) -> String {
  @isa.to_hex(pc.to_int64() & 0xFFFFFFFFL)
}

///|
// Single-step trace of an RV32 image: one disassembled line per executed
// instruction, up to max_steps. Useful for teaching and debugging.
pub fn trace(data : Array[Int], max_steps : Int) -> Array[String] {
  let lines = []
  match @elf.load(data) {
    Some(e) => {
      let h = @exec.Hart::new_at(e.mem, e.entry, e.tohost)
      let mut n = 0
      while !h.halted && n < max_steps {
        let pc = h.pc
        lines.push("0x\{pc_hex(pc)}: \{@isa.disasm(e.mem.read_u32(pc), pc)}")
        match h.step() {
          @exec.StepResult::Ok => ()
          @exec.StepResult::Halted => ()
          @exec.StepResult::Unsupported(_) => {
            lines.push("  (unsupported encoding)")
            break
          }
        }
        n = n + 1
      }
    }
    None => lines.push("invalid ELF image")
  }
  lines
}

///|
// Disassemble `count` words starting at the entry point of an RV32 image.
pub fn disasm(data : Array[Int], count : Int) -> Array[String] {
  let lines = []
  match @elf.load(data) {
    Some(e) => {
      let mut pc = e.entry
      for i = 0; i < count; i = i + 1 {
        lines.push("0x\{pc_hex(pc)}: \{@isa.disasm(e.mem.read_u32(pc), pc)}")
        pc = pc + 4
      }
    }
    None => lines.push("invalid ELF image")
  }
  lines
}