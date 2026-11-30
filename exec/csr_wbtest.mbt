///|
// mcycle / minstret (0xB00 / 0xB02) must reflect the number of retired
// instructions, and writes to them are ignored (read-only counters).
test "minstret counts retired instructions" {
  let mem = @memory.Memory::new_at(0x1000, 0x1000)
  mem.write_u32(0x1000, 0x00100293) // addi x5, x0, 1
  mem.write_u32(0x1004, 0x00200313) // addi x6, x0, 2
  mem.write_u32(0x1008, 0x006283B3) // add  x7, x5, x6
  mem.write_u32(0x100C, 0x00100073) // ebreak
  let h = Hart::new_at(mem, 0x1000, -1)
  ignore(h.run(100))
  assert_eq(h.steps, 4)
  assert_eq(h.csrs.get(0xB02), 4) // minstret
  assert_eq(h.csrs.get(0xB00), 4) // mcycle
  assert_eq(h.csrs.get(0xB82), 0) // minstreth
  // a write to minstret is ignored
  h.csrs.set(0xB02, 999)
  assert_eq(h.csrs.get(0xB02), 4)
}