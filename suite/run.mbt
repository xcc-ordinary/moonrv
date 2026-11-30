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
// Decode a hex string into a byte array (each 0..255).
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
// Unified run result across RV32 / RV64 so the suite and CLI treat every image
// the same way.
pub struct RunResult {
  pass : Bool
  fail_code : Int64
  bad_word : Int
  steps : Int
  exit_code : Int64
  stdout : String
}

///|
// Load and run an embedded ELF image, dispatching on ELF class (32 vs 64).
pub fn run_data(data : Array[Int]) -> RunResult? {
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
// Look up an embedded image by name (e.g. "rv32ui-p-add", "rv64ui-p-add", "hello").
pub fn lookup(name : String) -> Array[Int]? {
  for entry in registry() {
    let (n, data) = entry
    if n == name {
      return Some(data)
    }
  }
  None
}

///|
fn pc_hex(pc : Int) -> String {
  @isa.to_hex(pc.to_int64() & 0xFFFFFFFFL)
}

///|
// Single-step trace of an RV32 image: one line per executed instruction.
pub fn trace_data(data : Array[Int], max_steps : Int) -> Array[String] {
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
pub fn disasm_data(data : Array[Int], count : Int) -> Array[String] {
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

///|
// Dynamic instruction-family coverage: step an image to completion and tally
// how many times each ISA family is executed (index = @isa.family_id).
// Dispatches RV32 / RV64; compressed halfwords are expanded before classifying.
pub fn coverage_data(data : Array[Int]) -> Array[Int] {
  let counts = Array::make(@isa.family_count(), 0)
  if data.length() > 4 && data[4] == 2 {
    match @elf.load64(data) {
      Some(e) => {
        let h = @exec64.Hart64::new_at(e.mem, e.entry, e.tohost)
        let mut n = 0
        while !h.halted && n < 2000000 {
          let raw = e.mem.read_u32(h.pc.to_int())
          let instr = if (raw & 3) == 3 {
            @isa.decode(raw)
          } else {
            @isa.decode_compressed64(raw & 0xFFFF)
          }
          let fid = @isa.family_id(instr)
          counts[fid] = counts[fid] + 1
          match h.step() {
            @exec64.StepResult64::Ok => ()
            @exec64.StepResult64::Halted => ()
            @exec64.StepResult64::Unsupported(_) => break
          }
          n = n + 1
        }
      }
      None => ()
    }
  } else {
    match @elf.load(data) {
      Some(e) => {
        let h = @exec.Hart::new_at(e.mem, e.entry, e.tohost)
        let mut n = 0
        while !h.halted && n < 2000000 {
          let raw = e.mem.read_u32(h.pc)
          let instr = if (raw & 3) == 3 {
            @isa.decode(raw)
          } else {
            @isa.decode_compressed(raw & 0xFFFF)
          }
          let fid = @isa.family_id(instr)
          counts[fid] = counts[fid] + 1
          match h.step() {
            @exec.StepResult::Ok => ()
            @exec.StepResult::Halted => ()
            @exec.StepResult::Unsupported(_) => break
          }
          n = n + 1
        }
      }
      None => ()
    }
  }
  counts
}