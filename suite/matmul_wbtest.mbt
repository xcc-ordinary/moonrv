///|
// 4x4 integer matrix multiply demo (matmul.c, gcc -O2, freestanding). Computes
// C = A * B and prints the sum of C elements (checksum 752, cross-checked against
// QEMU and an independent Python reference). Exercises .data initializers,
// nested loops, multiply and array indexing on RV32 and RV64.
test "matmul demo: checksum 752 (rv32 + rv64)" {
  match run_data(hex_bytes(matmul_rv32_hex)) {
    Some(r) => {
      assert_eq(r.exit_code, 0L)
      assert_eq(r.stdout, "matmul checksum=752\n")
    }
    None => assert_eq(true, false)
  }
  match run_data(hex_bytes(matmul_rv64_hex)) {
    Some(r) => {
      assert_eq(r.exit_code, 0L)
      assert_eq(r.stdout, "matmul checksum=752\n")
    }
    None => assert_eq(true, false)
  }
}