///|
test "hex_bytes decodes ELF magic" {
  let b = hex_bytes("7f454c46")
  assert_eq(b.length(), 4)
  assert_eq(b[0], 0x7F)
  assert_eq(b[1], 0x45)
  assert_eq(b[2], 0x4C)
  assert_eq(b[3], 0x46)
}

///|
test "run rejects a non-ELF byte array" {
  match run([0, 1, 2, 3, 4, 5]) {
    None => assert_eq(true, true)
    Some(_) => assert_eq(true, false)
  }
}

///|
test "run_hex on garbage returns None" {
  match run_hex("deadbeef") {
    None => assert_eq(true, true)
    Some(_) => assert_eq(true, false)
  }
}