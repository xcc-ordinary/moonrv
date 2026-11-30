///|
test "family_id classifies base / M / shift / atomic" {
  assert_eq(family_id(decode(0x003100B3)), 9) // add  x1,x2,x3 -> OP
  assert_eq(family_id(decode(0x023100B3)), 10) // mul  x1,x2,x3 -> M
  assert_eq(family_id(decode(0x00311093)), 8) // slli x1,x2,3  -> SHIFT-IMM
  assert_eq(family_id(decode(0x00310093)), 7) // addi x1,x2,3  -> OP-IMM
  assert_eq(family_id(decode(0x123450B7)), 0) // lui  x1,0x12345
  assert_eq(family_id(decode(0x100120AF)), 14) // lr.w x1,(x2) -> LR
  assert_eq(family_id(decode(0x00000073)), 18) // ecall
}

///|
test "family_name round-trips ids" {
  assert_eq(family_name(10), "M")
  assert_eq(family_name(14), "LR")
  assert_eq(family_name(15), "SC")
  assert_eq(family_name(16), "AMO")
  assert_eq(family_name(22), "UNSUPPORTED")
  assert_eq(family_count(), 23)
}