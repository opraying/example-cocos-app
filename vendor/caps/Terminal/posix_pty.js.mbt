///|
/// JS stub for `PosixPtyDriver` so `caps/terminal` compiles cleanly on `--target js`.

///|
pub struct PosixPtyDriver(Unit)

///|
pub fn PosixPtyDriver::new() -> PosixPtyDriver {
  PosixPtyDriver(())
}

///|
pub impl PtyDriver for PosixPtyDriver with fn is_supported(_self) {
  false
}

///|
pub impl PtyDriver for PosixPtyDriver with fn backend_name(_self) {
  "posix-pty-js-unsupported"
}

///|
pub impl PtyDriver for PosixPtyDriver with fn spawn(_self, _spec) {
  Err("posix pty unsupported on js target")
}
