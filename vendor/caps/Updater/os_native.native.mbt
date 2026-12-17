///|
/// Native OS filesystem backend for `opraying/caps/Updater` backed by `updater_os.c`.

///|
pub fn default_updater_fs() -> &UpdaterFs {
  NativeUpdaterFs::new()
}

///|
extern "C" fn c_upd_platform_code() -> Int32 = "caps_upd_platform_code"

///|
extern "C" fn c_upd_get_pid() -> Int32 = "caps_upd_get_pid"

///|
#borrow(path_b)
extern "C" fn c_upd_exists(path_b : Bytes) -> Int32 = "caps_upd_exists"

///|
#borrow(path_b)
extern "C" fn c_upd_is_dir(path_b : Bytes) -> Int32 = "caps_upd_is_dir"

///|
#borrow(path_b)
extern "C" fn c_upd_is_dir_follow(path_b : Bytes) -> Int32 = "caps_upd_is_dir_follow"

///|
#borrow(path_b)
extern "C" fn c_upd_is_file(path_b : Bytes) -> Int32 = "caps_upd_is_file"

///|
#borrow(path_b)
extern "C" fn c_upd_is_symlink(path_b : Bytes) -> Int32 = "caps_upd_is_symlink"

///|
#borrow(path_b)
extern "C" fn c_upd_is_executable(path_b : Bytes) -> Int32 = "caps_upd_is_executable"

///|
#borrow(path_b)
extern "C" fn c_upd_set_executable(path_b : Bytes, exec : Int32) -> Int32 = "caps_upd_set_executable"

///|
#borrow(path_b)
extern "C" fn c_upd_mkdir(path_b : Bytes) -> Int32 = "caps_upd_mkdir"

///|
#borrow(src_b, dst_b)
extern "C" fn c_upd_rename(src_b : Bytes, dst_b : Bytes) -> Int32 = "caps_upd_rename"

///|
#borrow(a_b, b_b)
extern "C" fn c_upd_atomic_swap(a_b : Bytes, b_b : Bytes) -> Int32 = "caps_upd_atomic_swap"

///|
#borrow(path_b)
extern "C" fn c_upd_remove_file(path_b : Bytes) -> Int32 = "caps_upd_remove_file"

///|
#borrow(path_b)
extern "C" fn c_upd_rmdir_rf(path_b : Bytes) -> Int32 = "caps_upd_rmdir_rf"

///|
#borrow(path_b, err_out)
extern "C" fn c_upd_read_file(
  path_b : Bytes,
  err_out : FixedArray[Byte],
) -> Bytes = "caps_upd_read_file"

///|
#borrow(path_b, data_b)
extern "C" fn c_upd_write_file(
  path_b : Bytes,
  data_b : Bytes,
  exec : Int32,
) -> Int32 = "caps_upd_write_file"

///|
#borrow(target_b, link_b)
extern "C" fn c_upd_symlink(target_b : Bytes, link_b : Bytes) -> Int32 = "caps_upd_symlink"

///|
#borrow(path_b, err_out)
extern "C" fn c_upd_readlink(
  path_b : Bytes,
  err_out : FixedArray[Byte],
) -> Bytes = "caps_upd_readlink"

///|
#borrow(path_b, err_out)
extern "C" fn c_upd_list_dir(
  path_b : Bytes,
  err_out : FixedArray[Byte],
) -> Bytes = "caps_upd_list_dir"

///|
extern "C" fn c_upd_temp_dir() -> Bytes = "caps_upd_temp_dir"

///|
fn c_str(s : String) -> Bytes {
  let raw = @utf8.encode(s)
  Bytes::makei(raw.length() + 1, fn(i) {
    if i < raw.length() {
      raw[i]
    } else {
      b'\x00'
    }
  })
}

///|
fn read_err_i32(b : FixedArray[Byte]) -> Int32 {
  b[0].to_int() |
  (b[1].to_int() << 8) |
  (b[2].to_int() << 16) |
  (b[3].to_int() << 24)
}

///|
pub fn default_platform() -> InstallPlatform {
  match c_upd_platform_code() {
    0 => MacOS
    2 => Windows
    _ => Linux
  }
}

///|
pub fn current_pid() -> Int32 {
  c_upd_get_pid()
}

///|
pub fn native_temp_dir() -> String {
  @utf8.decode_lossy(c_upd_temp_dir())
}

///|
pub struct NativeUpdaterFs(Unit)

///|
pub fn NativeUpdaterFs::new() -> NativeUpdaterFs {
  NativeUpdaterFs(())
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn exists(_self, path) {
  c_upd_exists(c_str(path)) != 0
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn is_dir(_self, path) {
  c_upd_is_dir(c_str(path)) != 0
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn is_file(_self, path) {
  c_upd_is_file(c_str(path)) != 0
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn is_symlink(_self, path) {
  c_upd_is_symlink(c_str(path)) != 0
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn is_executable(_self, path) {
  c_upd_is_executable(c_str(path)) != 0
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn read_file(_self, path) {
  let err_buf = FixedArray::make(4, b'\x00')
  let bytes = c_upd_read_file(c_str(path), err_buf)
  let rc = read_err_i32(err_buf)
  if rc < 0 {
    raise InstallError("read_file failed (\{rc}) for \{path}")
  }
  bytes
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn write_file(
  _self,
  path,
  data,
  executable~,
) {
  let rc = c_upd_write_file(c_str(path), data, if executable { 1 } else { 0 })
  if rc < 0 {
    raise InstallError("write_file failed (\{rc}) for \{path}")
  }
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn write_symlink(
  _self,
  target,
  link,
) {
  let rc = c_upd_symlink(c_str(target), c_str(link))
  if rc < 0 {
    raise InstallError("symlink failed (\{rc}) for \{link} -> \{target}")
  }
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn read_link(_self, path) {
  let err_buf = FixedArray::make(4, b'\x00')
  let bytes = c_upd_readlink(c_str(path), err_buf)
  let rc = read_err_i32(err_buf)
  if rc < 0 {
    raise InstallError("readlink failed (\{rc}) for \{path}")
  }
  @utf8.decode_lossy(bytes)
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn create_dir(_self, path) {
  let rc = c_upd_mkdir(c_str(path))
  if rc < 0 {
    raise InstallError("mkdir failed (\{rc}) for \{path}")
  }
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn create_dir_all(self, path) {
  let p = norm_path(path)
  if p == "/" || p == "." || c_upd_is_dir_follow(c_str(p)) != 0 {
    return
  }
  let abs = p.has_prefix("/")
  let mut cur = ""
  for seg in p.split("/") {
    let s = seg.to_owned()
    if s == "" {
      continue
    }
    cur = if cur == "" { if abs { "/\{s}" } else { s } } else { "\{cur}/\{s}" }
    if !UpdaterFs::exists(self, cur) {
      let rc = c_upd_mkdir(c_str(cur))
      if rc < 0 && c_upd_is_dir_follow(c_str(cur)) == 0 {
        raise InstallError("mkdir failed (\{rc}) for \{cur}")
      }
    } else if c_upd_is_dir_follow(c_str(cur)) == 0 {
      raise InstallError("path component is not a directory: \{cur}")
    }
  }
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn list_dir(_self, path) {
  let err_buf = FixedArray::make(4, b'\x00')
  let raw = c_upd_list_dir(c_str(path), err_buf)
  let rc = read_err_i32(err_buf)
  if rc < 0 {
    raise InstallError("list_dir failed (\{rc}) for \{path}")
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
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn remove_file(_self, path) {
  let rc = c_upd_remove_file(c_str(path))
  if rc < 0 {
    raise InstallError("remove_file failed (\{rc}) for \{path}")
  }
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn remove_dir_all(_self, path) {
  let rc = c_upd_rmdir_rf(c_str(path))
  if rc < 0 {
    raise InstallError("remove_dir_all failed (\{rc}) for \{path}")
  }
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn rename(_self, src, dst) {
  let rc = c_upd_rename(c_str(src), c_str(dst))
  if rc < 0 {
    raise InstallError("rename failed (\{rc}) for \{src} -> \{dst}")
  }
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn atomic_swap(_self, a, b) {
  let rc = c_upd_atomic_swap(c_str(a), c_str(b))
  if rc == 0 {
    return
  }
  if rc == -45 || rc == -95 || rc == -38 || rc == -22 {
    raise Unsupported("atomic_swap not supported (\{rc})")
  }
  raise InstallError("atomic_swap failed (\{rc}) for \{a} <-> \{b}")
}

///|
pub impl UpdaterFs for NativeUpdaterFs with fn set_executable(_self, path, exec) {
  let rc = c_upd_set_executable(c_str(path), if exec { 1 } else { 0 })
  if rc < 0 {
    raise InstallError("set_executable failed (\{rc}) for \{path}")
  }
}
