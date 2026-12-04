// Browser playground bridge: compile moonrv to JavaScript (js backend) and
// expose a single string-in / string-out dispatcher on globalThis so a plain
// HTML page can run / trace / disassemble RISC-V ELFs with the pure-MoonBit
// engine. Protocol: first char is the mode ('r' run, 't' trace, 'd' disasm),
// the remainder is the hex-encoded ELF.

///|
extern "js" fn install(f : (String) -> String) -> Unit =
  "(f) => { globalThis.moonrv_dispatch = f; }"

///|
fn join(lines : Array[String]) -> String {
  let out = StringBuilder()
  for l in lines {
    out.write_string(l)
    out.write_char('\n')
  }
  out.to_string()
}

///|
fn dispatch(s : String) -> String {
  let mut mode = 'r'
  let mut first = true
  let hex = StringBuilder()
  for c in s {
    if first {
      mode = c
      first = false
    } else {
      hex.write_char(c)
    }
  }
  let img = @moonrv.hex_bytes(hex.to_string())
  match mode {
    't' => join(@moonrv.trace(img, 60))
    'd' => join(@moonrv.disasm(img, 30))
    _ =>
      match @moonrv.run(img) {
        Some(r) => "exit=\{r.exit_code} steps=\{r.steps}\n\{r.stdout}"
        None => "ERR: not a loadable RISC-V ELF"
      }
  }
}

///|
fn main {
  install(dispatch)
}