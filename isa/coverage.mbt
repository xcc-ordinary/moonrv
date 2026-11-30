///|
// Instruction-family classification for dynamic coverage reporting. Each
// decoded instruction maps to a small integer id; `family_name` renders it.
// Splitting M / shift-immediate / LR / SC / AMO out of the base families makes
// the coverage report show which ISA extensions the suite actually exercises.

///|
pub fn family_id(instr : Instr) -> Int {
  match instr {
    Lui(_, _) => 0
    Auipc(_, _) => 1
    Jal(_, _) => 2
    Jalr(_, _, _) => 3
    Branch(_, _, _, _) => 4
    Load(_, _, _, _) => 5
    Store(_, _, _, _) => 6
    OpImm(f3, _, _, _, _) =>
      if f3 == 1 || f3 == 5 {
        8 // SLLI / SRLI / SRAI
      } else {
        7
      }
    Op(_, _, _, _, f7) =>
      if f7 == 1 {
        10 // M: mul / div / rem
      } else {
        9
      }
    OpImm32(_, _, _, _, _) => 11
    Op32(_, _, _, _, f7) =>
      if f7 == 1 {
        13 // RV64 M-W
      } else {
        12
      }
    Atomic(f5, _, _, _, _) =>
      if f5 == 2 {
        14 // LR
      } else if f5 == 3 {
        15 // SC
      } else {
        16 // AMO
      }
    Csr(_, _, _, _) => 17
    Ecall => 18
    Ebreak => 19
    Mret => 20
    Fence => 21
    Unsupported(_) => 22
  }
}

///|
pub fn family_name(id : Int) -> String {
  match id {
    0 => "LUI"
    1 => "AUIPC"
    2 => "JAL"
    3 => "JALR"
    4 => "BRANCH"
    5 => "LOAD"
    6 => "STORE"
    7 => "OP-IMM"
    8 => "SHIFT-IMM"
    9 => "OP"
    10 => "M"
    11 => "OP-IMM32"
    12 => "OP32"
    13 => "M-W"
    14 => "LR"
    15 => "SC"
    16 => "AMO"
    17 => "CSR"
    18 => "ECALL"
    19 => "EBREAK"
    20 => "MRET"
    21 => "FENCE"
    _ => "UNSUPPORTED"
  }
}

///|
// Number of distinct instruction families tracked by the coverage report.
pub fn family_count() -> Int {
  23
}