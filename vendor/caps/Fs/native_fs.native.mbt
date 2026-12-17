///|
/// Native OS symlink-safe jailed `FsBackend` backed by `openat(O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)`
/// (`os_jail_posix.c`) and Win32 `FILE_FLAG_OPEN_REPARSE_POINT` + `GetFinalPathNameByHandleW` (`os_jail_win32.c`).

///|
#borrow(root_b, rel_b, err_out)
extern "C" fn c_jail_read_file(
  root_b : Bytes,
  rel_b : Bytes,
  err_out : FixedArray[Byte],
) -> Bytes = "caps_jail_read_file"

///|
#borrow(root_b, rel_b, data_b)
extern "C" fn c_jail_write_file(
  root_b : Bytes,
  rel_b : Bytes,
  data_b : Bytes,
) -> Int32 = "caps_jail_write_file"

///|
#borrow(root_b, rel_b)
extern "C" fn c_jail_remove_file(root_b : Bytes, rel_b : Bytes) -> Int32 = "caps_jail_remove_file"

///|
#borrow(root_b, rel_b)
extern "C" fn c_jail_exists(root_b : Bytes, rel_b : Bytes) -> Int32 = "caps_jail_exists"

///|
#borrow(root_b, rel_b)
extern "C" fn c_jail_stat_bytes(root_b : Bytes, rel_b : Bytes) -> Int64 = "caps_jail_stat_bytes"

///|
#borrow(root_b, rel_dir_b, err_out)
extern "C" fn c_jail_list_dir(
  root_b : Bytes,
  rel_dir_b : Bytes,
  err_out : FixedArray[Byte],
) -> Bytes = "caps_jail_list_dir"

///|
#borrow(root_b)
extern "C" fn c_jail_total_bytes(root_b : Bytes) -> Int64 = "caps_jail_total_bytes"

///|
fn read_i32_le(b : FixedArray[Byte]) -> Int32 {
  let u = b[0].to_int() |
    (b[1].to_int() << 8) |
    (b[2].to_int() << 16) |
    (b[3].to_int() << 24)
  u
}

///|
fn raise_errno(code : Int32, path : String) -> Unit raise SandboxError {
  // ELOOP: macOS=62, Linux=40, Win32 UCRT=114; EPERM=1, EXDEV=18, ENOENT=2, EACCES=13
  if code == -62 || code == -40 || code == -114 || code == -1 || code == -18 {
    raise PathEscape(path)
  }
  if code == -2 {
    raise NotFound(path)
  }
  if code == -13 {
    raise AccessDenied(path)
  }
  if code == -21 || code == -22 || code == -20 {
    raise PathEscape(path)
  }
  raise IoFailed("os jail error \{code} for '\{path}'")
}

///|
/// Construct a symlink-safe OS `FsBackend` confined strictly inside `root_dir`.
pub fn native_jailed_fs_backend(root_dir : String) -> FsBackend {
  let root_c = @utf8.encode(root_dir)
  {
    read_bytes: fn(path) raise SandboxError {
      let rel = normalize_sandbox_path(path)
      if rel == "" {
        raise PathEscape(path)
      }
      let err_buf : FixedArray[Byte] = [b'\x00', b'\x00', b'\x00', b'\x00']
      let bytes = c_jail_read_file(root_c, @utf8.encode(rel), err_buf)
      let rc = read_i32_le(err_buf)
      if rc < 0 {
        raise_errno(rc, path)
      }
      bytes
    },
    write_bytes: fn(path, data) raise SandboxError {
      let rel = normalize_sandbox_path(path)
      if rel == "" {
        raise PathEscape(path)
      }
      let rc = c_jail_write_file(root_c, @utf8.encode(rel), data)
      if rc < 0 {
        raise_errno(rc, path)
      }
    },
    remove_file: fn(path) raise SandboxError {
      let rel = normalize_sandbox_path(path)
      if rel == "" {
        raise PathEscape(path)
      }
      let rc = c_jail_remove_file(root_c, @utf8.encode(rel))
      if rc < 0 {
        raise_errno(rc, path)
      }
    },
    list_dir: fn(dir_prefix) raise SandboxError {
      let rel = normalize_sandbox_path(dir_prefix)
      let err_buf : FixedArray[Byte] = [b'\x00', b'\x00', b'\x00', b'\x00']
      let raw = c_jail_list_dir(root_c, @utf8.encode(rel), err_buf)
      let rc = read_i32_le(err_buf)
      if rc < 0 {
        raise_errno(rc, dir_prefix)
      }
      let txt = @utf8.decode_lossy(raw)
      let out : Array[String] = []
      for line in txt.split("\n") {
        let s = line.to_owned()
        if s != "" {
          out.push(s)
        }
      }
      out.sort()
      out
    },
    exists: fn(path) {
      let rel = normalize_sandbox_path(path) catch { _ => return false }
      if rel == "" {
        return false
      }
      c_jail_exists(root_c, @utf8.encode(rel)) != 0
    },
    total_bytes: fn() { c_jail_total_bytes(root_c) },
    stat_bytes: fn(path) {
      let rel = normalize_sandbox_path(path) catch { _ => return 0L }
      if rel == "" {
        return 0L
      }
      c_jail_stat_bytes(root_c, @utf8.encode(rel))
    },
  }
}
