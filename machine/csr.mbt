///|
// Minimal Zicsr state sufficient for the riscv-tests `p` environment and
// user-mode execution. The full 12-bit CSR address space is backed by a flat
// array; writes are stored verbatim and reads return the stored value, with a
// few architecturally-fixed exceptions (mhartid reads 0). We deliberately do
// not model PMP / delegation / privilege-mode side effects: the `p` tests only
// need these writes to be accepted and MRET to jump to MEPC, which the hart
// handles. This keeps moonrv a user-mode simulator rather than a full system
// emulator (see docs/scope.md).
pub struct CsrFile {
  vals : Array[Int]
  mut instret : Int
}

///|
pub fn CsrFile::new() -> CsrFile {
  { vals: Array::make(4096, 0), instret: 0 }
}

///|
// Advance the retired-instruction counter (mcycle / minstret).
pub fn CsrFile::tick(self : CsrFile) -> Unit {
  self.instret = self.instret + 1
}

///|
pub fn CsrFile::get(self : CsrFile, addr : Int) -> Int {
  match addr {
    0xF14 => 0 // mhartid: single hart, id 0
    0xB00 | 0xB02 => self.instret // mcycle / minstret low word
    0xB80 | 0xB82 => 0 // mcycleh / minstreth (programs are short)
    _ => self.vals[addr]
  }
}

///|
pub fn CsrFile::set(self : CsrFile, addr : Int, value : Int) -> Unit {
  match addr {
    0xF14 => () // mhartid is read-only
    0xB00 | 0xB02 | 0xB80 | 0xB82 => () // counters are read-only
    _ => self.vals[addr] = value
  }
}