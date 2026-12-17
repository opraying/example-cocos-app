///|
/// Native POSIX PTY driver (`posix_openpt` / `grantpt` / `unlockpt` / `TIOCSWINSZ`).

///|
extern "C" fn c_pty_supported() -> Int32 = "caps_posix_pty_supported"

///|
#borrow(prog_b, argv_nul_b, cwd_b, out_meta)
extern "C" fn c_pty_spawn(
  prog_b : Bytes,
  argv_nul_b : Bytes,
  argc : Int32,
  cwd_b : Bytes,
  cols : Int32,
  rows : Int32,
  out_meta : FixedArray[Byte],
) -> Int32 = "caps_posix_pty_spawn"

///|
#borrow(data_b)
extern "C" fn c_pty_write(master_fd : Int32, data_b : Bytes) -> Int32 = "caps_posix_pty_write"

///|
extern "C" fn c_pty_read(master_fd : Int32, max_bytes : Int32) -> Bytes = "caps_posix_pty_read"

///|
extern "C" fn c_pty_resize(
  master_fd : Int32,
  cols : Int32,
  rows : Int32,
) -> Int32 = "caps_posix_pty_resize"

///|
#borrow(out_code)
extern "C" fn c_pty_try_wait(pid : Int32, out_code : FixedArray[Byte]) -> Int32 = "caps_posix_pty_try_wait"

///|
extern "C" fn c_pty_close(master_fd : Int32, pid : Int32) -> Unit = "caps_posix_pty_close"

///|
fn encode_utf8_bytes(s : String) -> Array[Byte] {
  let out : Array[Byte] = []
  for ch in s {
    let cp = ch.to_int()
    if cp < 0x80 {
      out.push(cp.to_byte())
    } else if cp < 0x800 {
      out.push((0xC0 | (cp >> 6)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp < 0x10000 {
      out.push((0xE0 | (cp >> 12)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      out.push((0xF0 | (cp >> 18)).to_byte())
      out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
  out
}

///|
fn pty_cstr(s : String) -> Bytes {
  let raw = encode_utf8_bytes(s)
  raw.push(b'\x00')
  Bytes::from_array(raw)
}

///|
fn pty_argv_pack(program : String, args : Array[String]) -> (Bytes, Int32) {
  let all : Array[String] = [program]
  for a in args {
    all.push(a)
  }
  let buf : Array[Byte] = []
  for item in all {
    let u = encode_utf8_bytes(item)
    for b in u {
      buf.push(b)
    }
    buf.push(b'\x00')
  }
  (Bytes::from_array(buf), all.length())
}

///|
fn pty_read_i32_le(b : FixedArray[Byte], off : Int32) -> Int32 {
  b[off].to_int() |
  (b[off + 1].to_int() << 8) |
  (b[off + 2].to_int() << 16) |
  (b[off + 3].to_int() << 24)
}

///|
pub struct PosixPtyHandle {
  priv mut master_fd : Int32
  priv proc_pid : Int32
  priv mut exit_code : Int32?
}

///|
pub impl PtyHandle for PosixPtyHandle with fn pid(self) {
  self.proc_pid
}

///|
pub impl PtyHandle for PosixPtyHandle with fn write(self, data) {
  if self.master_fd < 0 {
    return Err("posix pty closed")
  }
  let n = c_pty_write(self.master_fd, data)
  if n < 0 {
    Err("posix pty write failed: \{n}")
  } else {
    Ok(n)
  }
}

///|
pub impl PtyHandle for PosixPtyHandle with fn read(self, max_bytes) {
  if self.master_fd < 0 {
    return b""
  }
  c_pty_read(self.master_fd, max_bytes)
}

///|
pub impl PtyHandle for PosixPtyHandle with fn resize(self, cols, rows) {
  if self.master_fd < 0 {
    return Err("posix pty closed")
  }
  let rc = c_pty_resize(self.master_fd, cols, rows)
  if rc < 0 {
    Err("posix pty resize failed: \{rc}")
  } else {
    Ok(())
  }
}

///|
pub impl PtyHandle for PosixPtyHandle with fn try_wait(self) {
  match self.exit_code {
    Some(c) => Some(c)
    None => {
      let out_code = FixedArray::make(4, b'\x00')
      if c_pty_try_wait(self.proc_pid, out_code) != 0 {
        let code = pty_read_i32_le(out_code, 0)
        self.exit_code = Some(code)
        Some(code)
      } else {
        None
      }
    }
  }
}

///|
pub impl PtyHandle for PosixPtyHandle with fn close(self) {
  if self.master_fd >= 0 {
    c_pty_close(self.master_fd, self.proc_pid)
    self.master_fd = -1
  }
}

///|
pub struct PosixPtyDriver(Unit)

///|
pub fn PosixPtyDriver::new() -> PosixPtyDriver {
  PosixPtyDriver(())
}

///|
pub impl PtyDriver for PosixPtyDriver with fn is_supported(_self) {
  c_pty_supported() != 0
}

///|
pub impl PtyDriver for PosixPtyDriver with fn backend_name(_self) {
  "posix-pty"
}

///|
pub impl PtyDriver for PosixPtyDriver with fn spawn(_self, spec) {
  if c_pty_supported() == 0 {
    return Err("posix pty unsupported on this OS")
  }
  if spec.program == "" {
    return Err("pty program must not be empty")
  }
  let (argv_b, argc) = pty_argv_pack(spec.program, spec.args)
  let cwd_b = pty_cstr(spec.cwd.unwrap_or(""))
  let meta = FixedArray::make(8, b'\x00')
  let rc = c_pty_spawn(
    pty_cstr(spec.program),
    argv_b,
    argc,
    cwd_b,
    spec.cols,
    spec.rows,
    meta,
  )
  if rc < 0 {
    return Err("posix_openpt/forkpty failed: \{rc}")
  }
  let master_fd = pty_read_i32_le(meta, 0)
  let pid = pty_read_i32_le(meta, 4)
  Ok(PosixPtyHandle::{ master_fd, proc_pid: pid, exit_code: None, })
}
