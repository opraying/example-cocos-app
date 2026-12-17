///|
/// Pure-MoonBit `__host.fs` capability engine over optional native `FsDiskOps`
/// (NSFileManager / GLib / libc / Win32 Fileapi / Android JavaIo) with a
/// deterministic in-memory VFS fallback. Zero C/POSIX glue.

///|
pub(all) struct FsDiskOps {
  ensure_dir : (String) -> Bool
  read_all : (String) -> Result[Bytes, String]
  read_at : ((String, Int64, Int32) -> Result[(Bytes, Int64), String])?
  write_all : (String, Bytes) -> Result[Unit, String]
  stat : (String) -> (Bool, Int64, Int64)?
  list : ((String) -> Result[Array[(String, Bool)], String])?
  remove : (String, Bool) -> Result[Unit, String]
  rename : (String, String) -> Result[Unit, String]
}

///|
pub fn FsDiskOps::new(
  ensure_dir~ : (String) -> Bool,
  read_all~ : (String) -> Result[Bytes, String],
  write_all~ : (String, Bytes) -> Result[Unit, String],
  stat~ : (String) -> (Bool, Int64, Int64)?,
  remove~ : (String, Bool) -> Result[Unit, String],
  rename~ : (String, String) -> Result[Unit, String],
  list~ : ((String) -> Result[Array[(String, Bool)], String])? = None,
  read_at~ : ((String, Int64, Int32) -> Result[(Bytes, Int64), String])? = None,
) -> FsDiskOps {
  { ensure_dir, read_all, read_at, write_all, stat, list, remove, rename, }
}

///|
/// Unified filesystem access mode shared by native hosts and Guest (`__host.fs` / node-compat).
/// - `Sandboxed(root)`: confined strictly inside `root` with lexical canonicalization + OS symlink jail (mandatory on iOS/mobile, default on desktop).
/// - `Direct`: unrestricted host filesystem access over `FsDiskOps` (opt-in on desktop/CLI hosts; guests cannot elevate into this mode themselves).
/// - `Memory`: deterministic in-memory VFS (tests, JS/web fallback, ephemeral sessions).
#derive(Eq, Debug)
pub(all) enum FsMode {
  Sandboxed(String)
  Direct
  Memory
}

///|
pub(all) struct SessionFsHost {
  mode : FsMode
  fs_root : String?
  disk : FsDiskOps?
  mem_files : Map[String, Bytes]
  mem_dirs : Map[String, Bool]
  staged : Map[String, Array[Bytes]]
  mut last_error : String
  mut next_id : Int32
  pending : Array[Bytes]
  open_fds : Map[Int32, (String, String)]
  mut next_fd : Int32
}

///|
pub fn SessionFsHost::new(
  data_dir : String?,
  fs_root_override : String?,
  disk : FsDiskOps?,
) -> SessionFsHost {
  let fs_root = match (fs_root_override, data_dir, disk) {
    (Some(r), _, Some(ops)) if r != "" => {
      ignore((ops.ensure_dir)(r))
      Some(r)
    }
    (_, Some(d), Some(ops)) if d != "" => {
      let root = "\{d}/fs"
      ignore((ops.ensure_dir)(root))
      Some(root)
    }
    _ => None
  }
  let mode = match fs_root {
    Some(r) => Sandboxed(r)
    None => Memory
  }
  {
    mode,
    fs_root,
    disk,
    mem_files: Map([]),
    mem_dirs: Map([("", true)]),
    staged: Map([]),
    last_error: "",
    next_id: 1,
    pending: [],
    open_fds: Map([]),
    next_fd: 3,
  }
}

///|
/// Construct an unrestricted (direct host-disk) `SessionFsHost` for desktop/CLI hosts.
pub fn SessionFsHost::new_direct(disk : FsDiskOps) -> SessionFsHost {
  {
    mode: Direct,
    fs_root: None,
    disk: Some(disk),
    mem_files: Map([]),
    mem_dirs: Map([("", true)]),
    staged: Map([]),
    last_error: "",
    next_id: 1,
    pending: [],
    open_fds: Map([]),
    next_fd: 3,
  }
}

///|
/// Adapt `FsDiskOps` into an unrestricted `FsBackend` for native consumers.
pub fn direct_fs_backend(disk : FsDiskOps) -> FsBackend {
  {
    read_bytes: fn(path) raise SandboxError {
      match (disk.read_all)(path) {
        Ok(b) => b
        Err(e) => raise IoFailed(e)
      }
    },
    write_bytes: fn(path, data) raise SandboxError {
      match (disk.write_all)(path, data) {
        Ok(_) => ()
        Err(e) => raise IoFailed(e)
      }
    },
    remove_file: fn(path) raise SandboxError {
      match (disk.remove)(path, false) {
        Ok(_) => ()
        Err(e) => raise IoFailed(e)
      }
    },
    list_dir: fn(dir_prefix) raise SandboxError {
      match disk.list {
        Some(list_fn) =>
          match list_fn(dir_prefix) {
            Ok(items) => {
              let out : Array[String] = []
              for item in items {
                out.push(item.0)
              }
              out.sort()
              out
            }
            Err(e) => raise IoFailed(e)
          }
        None => raise IoFailed("list_dir not supported by disk backend")
      }
    },
    exists: fn(path) { (disk.stat)(path) is Some(_) },
    total_bytes: fn() { 0L },
    stat_bytes: fn(path) {
      match (disk.stat)(path) {
        Some((_, sz, _)) => sz
        None => 0L
      }
    },
  }
}

///|
pub fn fs_json_quote(s : String) -> String {
  Json::string(s).stringify()
}

///|
pub fn fs_b64_encode(b : Bytes) -> String {
  @base64.encode(b[:])
}

///|
fn fs_cstr(s : String) -> Bytes {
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
fn fs_has_drive_prefix(raw : String) -> Bool {
  if raw.length() < 2 {
    return false
  }
  let c0 = raw.code_unit_at(0)
  let c1 = raw.code_unit_at(1)
  let is_alpha = (c0 >= 65 && c0 <= 90) || (c0 >= 97 && c0 <= 122)
  is_alpha && c1 == 58
}

///|
fn fs_has_control_chars(raw : String) -> Bool {
  for i in 0..<raw.length() {
    let cu = raw.code_unit_at(i)
    if cu < 32 {
      return true
    }
  }
  false
}

///|
pub fn fs_norm_rel(raw : String) -> Result[String, String] {
  if raw == "" || raw == "." || raw == "./" || raw == "/" {
    return Ok("")
  }
  if fs_has_control_chars(raw) ||
    raw.contains("\\") ||
    raw.contains("Library/Application Support") ||
    fs_has_drive_prefix(raw) ||
    raw == "~" ||
    raw.has_prefix("~/") {
    return Err("invalid path")
  }
  if raw.has_prefix("/") {
    return Err("absolute path outside sandbox")
  }
  let parts : Array[String] = []
  for seg_v in raw.split("/") {
    let seg = seg_v.to_owned()
    if seg == "" || seg == "." {
      continue
    }
    if seg == ".." {
      return Err("path escape '..' not allowed")
    }
    parts.push(seg)
  }
  Ok(parts.join("/"))
}

///|
/// Canonicalize a guest relative path for the `__host.fs` sandbox, rejecting
/// `..` escape segments, absolute paths, drive letters, backslashes, and control chars.
pub fn canonicalize_session_fs_path(raw : String) -> Result[String, String] {
  fs_norm_rel(raw)
}

///|
/// Canonicalize `raw` and verify that resolving under `root` does not traverse
/// any symlink outside `root` (including dangling symlinks).
pub fn verify_session_fs_jail(
  root : String,
  raw : String,
) -> Result[String, String] {
  let rel = match fs_norm_rel(raw) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if c_session_fs_verify_jail(fs_cstr(root), fs_cstr(rel)) != 0 {
    return Err("symlink traversal outside sandbox root")
  }
  Ok(if rel == "" { root } else { "\{root}/\{rel}" })
}

///|
fn fs_parent_rel(rel : String) -> String {
  match rel.rev_find("/") {
    Some(i) => rel[:i].to_owned()
    None => ""
  }
}

///|
pub fn SessionFsHost::normalize_path(
  self : SessionFsHost,
  raw : String,
) -> Result[String, String] {
  match self.mode {
    Direct => {
      if fs_has_control_chars(raw) {
        return Err("invalid path")
      }
      if raw == "" {
        return Ok("")
      }
      Ok(raw)
    }
    Sandboxed(_) | Memory => fs_norm_rel(raw)
  }
}

///|
pub fn SessionFsHost::disk_path(self : SessionFsHost, rel : String) -> String? {
  match self.mode {
    Direct => if rel == "" { None } else { Some(rel) }
    Sandboxed(root) => Some(if rel == "" { root } else { "\{root}/\{rel}" })
    Memory => None
  }
}

///|
pub fn SessionFsHost::resolve_disk_path(
  self : SessionFsHost,
  rel : String,
) -> Result[String?, String] {
  match (self.mode, self.disk) {
    (Direct, Some(_)) => Ok(if rel == "" { None } else { Some(rel) })
    (Sandboxed(root), Some(_)) => {
      let dp = if rel == "" { root } else { "\{root}/\{rel}" }
      if c_session_fs_verify_jail(fs_cstr(root), fs_cstr(rel)) != 0 {
        Err("symlink traversal outside sandbox root")
      } else {
        Ok(Some(dp))
      }
    }
    _ => Ok(None)
  }
}

///|
pub fn SessionFsHost::ensure_parents_mem(
  self : SessionFsHost,
  rel : String,
) -> Unit {
  let p = fs_parent_rel(rel)
  if p != "" && !self.mem_dirs.contains(p) {
    self.ensure_parents_mem(p)
    self.mem_dirs.set(p, true)
  }
}

///|
pub fn SessionFsHost::stat_json(self : SessionFsHost, raw : String) -> String {
  let rel = match self.normalize_path(raw) {
    Ok(r) => r
    Err(e) => return "{\"error\":" + fs_json_quote(e) + "}"
  }
  let dp_opt = match self.resolve_disk_path(rel) {
    Ok(p) => p
    Err(e) => return "{\"error\":" + fs_json_quote(e) + "}"
  }
  match (dp_opt, self.disk) {
    (Some(dp), Some(ops)) =>
      match (ops.stat)(dp) {
        Some((true, _, mt)) =>
          "{\"kind\":\"dir\",\"size\":0,\"mtime\":\{mt},\"mode\":16877}"
        Some((false, sz, mt)) =>
          "{\"kind\":\"file\",\"size\":\{sz},\"mtime\":\{mt},\"mode\":33188}"
        None => "{\"error\":\"not found\"}"
      }
    _ =>
      if rel == "" || self.mem_dirs.contains(rel) {
        "{\"kind\":\"dir\",\"size\":0,\"mtime\":0,\"mode\":16877}"
      } else {
        match self.mem_files.get(rel) {
          Some(b) =>
            "{\"kind\":\"file\",\"size\":\{b.length()},\"mtime\":0,\"mode\":33188}"
          None => "{\"error\":\"not found\"}"
        }
      }
  }
}

///|
pub fn SessionFsHost::list_json(
  self : SessionFsHost,
  raw : String,
  offset : Int32,
) -> String {
  let rel = match self.normalize_path(raw) {
    Ok(r) => r
    Err(e) => return "{\"error\":" + fs_json_quote(e) + "}"
  }
  let dp_opt = match self.resolve_disk_path(rel) {
    Ok(p) => p
    Err(e) => return "{\"error\":" + fs_json_quote(e) + "}"
  }
  let entries : Array[(String, Bool)] = match (dp_opt, self.disk) {
    (Some(dp), Some(ops)) =>
      match ops.list {
        Some(list_fn) =>
          match list_fn(dp) {
            Ok(items) => items
            Err(e) => return "{\"error\":" + fs_json_quote(e) + "}"
          }
        None => {
          // Tracked virtual index when disk lacks opendir wrapper (headless)
          if self.mem_files.contains(rel) {
            return "{\"error\":\"not a directory\"}"
          }
          let out : Array[(String, Bool)] = []
          let prefix = if rel == "" { "" } else { rel + "/" }
          let seen : Map[String, Bool] = Map([])
          self.mem_dirs.each((d, _) => {
            if d != "" && d.has_prefix(prefix) {
              let rest = d[prefix.length():]
              let name = match rest.find("/") {
                Some(i) => rest[:i].to_owned()
                None => rest.to_owned()
              }
              if name != "" {
                seen.set(name, true)
              }
            }
          })
          self.mem_files.each((f, _) => {
            if f.has_prefix(prefix) {
              let rest = f[prefix.length():]
              match rest.find("/") {
                Some(i) => seen.set(rest[:i].to_owned(), true)
                None =>
                  if rest.length() > 0 {
                    seen.set(rest.to_owned(), false)
                  }
              }
            }
          })
          seen.each((k, v) => out.push((k, v)))
          out
        }
      }
    _ => {
      if self.mem_files.contains(rel) {
        return "{\"error\":\"not a directory\"}"
      }
      if rel != "" && !self.mem_dirs.contains(rel) {
        return "{\"error\":\"not found\"}"
      }
      let prefix = if rel == "" { "" } else { rel + "/" }
      let seen : Map[String, Bool] = Map([])
      self.mem_dirs.each((d, _) => {
        if d != "" && d.has_prefix(prefix) {
          let rest = d[prefix.length():]
          let name = match rest.find("/") {
            Some(i) => rest[:i].to_owned()
            None => rest.to_owned()
          }
          if name != "" {
            seen.set(name, true)
          }
        }
      })
      self.mem_files.each((f, _) => {
        if f.has_prefix(prefix) {
          let rest = f[prefix.length():]
          match rest.find("/") {
            Some(i) => seen.set(rest[:i].to_owned(), true)
            None => if rest.length() > 0 { seen.set(rest.to_owned(), false) }
          }
        }
      })
      let out : Array[(String, Bool)] = []
      seen.each((k, v) => out.push((k, v)))
      out
    }
  }
  entries.sort_by(fn(a, b) { a.0.compare(b.0) })
  let start = if offset < 0 { 0 } else { offset }
  let sb = StringBuilder()
  sb.write_string("{\"entries\":[")
  let mut emitted = 0
  for i in start..<entries.length() {
    if emitted >= 256 {
      break
    }
    if emitted > 0 {
      sb.write_char(',')
    }
    let (nm, is_d) = entries[i]
    let kd = if is_d { "dir" } else { "file" }
    sb.write_string(
      "{\"name\":" + fs_json_quote(nm) + ",\"kind\":" + fs_json_quote(kd) + "}",
    )
    emitted = emitted + 1
  }
  let eof = start + emitted >= entries.length()
  sb.write_string("],\"eof\":\{eof}}")
  sb.to_string()
}

///|
pub fn SessionFsHost::mkdir(self : SessionFsHost, raw : String) -> Int32 {
  let rel = match self.normalize_path(raw) {
    Ok(r) => r
    Err(e) => {
      self.last_error = e
      return 1
    }
  }
  if rel == "" {
    return 0
  }
  let dp_opt = match self.resolve_disk_path(rel) {
    Ok(p) => p
    Err(e) => {
      self.last_error = e
      return 1
    }
  }
  self.ensure_parents_mem(rel)
  self.mem_dirs.set(rel, true)
  match (dp_opt, self.disk) {
    (Some(dp), Some(ops)) =>
      if !(ops.ensure_dir)(dp) {
        self.last_error = "mkdir failed"
        return 1
      }
    _ => ()
  }
  self.last_error = ""
  0
}

///|
fn slice_chunk_bounds(
  full : Bytes,
  offset : Int64,
  max : Int32,
) -> (Bytes, Int64, Bool) {
  let total = full.length().to_int64()
  if offset >= total {
    return (b"", total, true)
  }
  if max == 0 {
    return (b"", total, false)
  }
  let start = offset.to_int()
  let avail = full.length() - start
  let take = if max < avail { max } else { avail }
  let end = start + take
  (full[start:end].to_owned(), total, end.to_int64() >= total)
}

///|
pub fn SessionFsHost::read_chunk(
  self : SessionFsHost,
  raw : String,
  offset : Int64,
  max : Int32,
) -> Result[(Bytes, Int64, Bool), String] {
  if offset < 0L {
    return Err("invalid offset")
  }
  if max < 0 {
    return Err("invalid maxBytes")
  }
  let rel = match self.normalize_path(raw) {
    Ok(r) if r != "" => r
    Ok(_) => return Err("not found")
    Err(e) => return Err(e)
  }
  let dp_opt = match self.resolve_disk_path(rel) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  match (dp_opt, self.disk) {
    (Some(dp), Some(ops)) => {
      if max == 0 {
        return match (ops.stat)(dp) {
          Some((true, _, _)) => Err("is a directory")
          Some((false, total, _)) => Ok((b"", total, offset >= total))
          None => Err("not found")
        }
      }
      if ops.read_at is Some(read_at_fn) {
        return match read_at_fn(dp, offset, max) {
          Ok((raw_slice, raw_total)) => {
            let total = raw_total.max(0L)
            let slice = if raw_slice.length() > max {
              raw_slice[:max].to_owned()
            } else {
              raw_slice
            }
            let eof = offset >= total ||
              slice.length().to_int64() >= total - offset
            Ok((slice, total, eof))
          }
          Err(e) => Err(e)
        }
      }
      let full = match (ops.read_all)(dp) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      Ok(slice_chunk_bounds(full, offset, max))
    }
    _ => {
      if self.mem_dirs.contains(rel) {
        return Err("is a directory")
      }
      match self.mem_files.get(rel) {
        Some(full) => Ok(slice_chunk_bounds(full, offset, max))
        None => Err("not found")
      }
    }
  }
}

///|
pub fn SessionFsHost::write(
  self : SessionFsHost,
  raw : String,
  data : Bytes,
  mode : Int32,
) -> Int32 {
  let rel = match self.normalize_path(raw) {
    Ok(r) if r != "" => r
    Ok(_) => {
      self.last_error = "invalid path"
      return 1
    }
    Err(e) => {
      self.last_error = e
      return 1
    }
  }
  let dp_opt = match self.resolve_disk_path(rel) {
    Ok(p) => p
    Err(e) => {
      self.last_error = e
      return 1
    }
  }
  if mode == 2 {
    self.staged.set(rel, [data])
    self.last_error = ""
    return 0
  }
  if mode == 3 {
    let chunks = self.staged.get(rel).unwrap_or([])
    chunks.push(data)
    self.staged.set(rel, chunks)
    self.last_error = ""
    return 0
  }
  let out_bytes = if mode == 4 {
    let chunks = self.staged.get(rel).unwrap_or([])
    self.staged.remove(rel)
    let mut total = 0
    for c in chunks {
      total = total + c.length()
    }
    let arr : Array[Byte] = Array::make(total, b'\x00')
    let mut pos = 0
    for c in chunks {
      for j in 0..<c.length() {
        arr[pos + j] = c[j]
      }
      pos = pos + c.length()
    }
    Bytes::from_array(arr[:])
  } else if mode == 1 {
    match self.read_chunk(rel, 0L, 16 * 1048576) {
      Ok((prev, _, _)) => prev + data
      Err(_) => data
    }
  } else {
    data
  }
  self.ensure_parents_mem(rel)
  self.mem_files.set(rel, out_bytes)
  match (dp_opt, self.disk) {
    (Some(dp), Some(ops)) => {
      match dp.rev_find("/") {
        Some(idx) if idx > 0 => ignore((ops.ensure_dir)(dp[:idx].to_owned()))
        _ => ()
      }
      match (ops.write_all)(dp, out_bytes) {
        Ok(_) => ()
        Err(e) => {
          self.last_error = e
          return 1
        }
      }
    }
    _ => ()
  }
  self.last_error = ""
  0
}

///|
pub fn SessionFsHost::remove(
  self : SessionFsHost,
  raw : String,
  recursive : Bool,
) -> Int32 {
  let rel = match self.normalize_path(raw) {
    Ok(r) if r != "" => r
    Ok(_) => {
      self.last_error = "invalid path"
      return 1
    }
    Err(e) => {
      self.last_error = e
      return 1
    }
  }
  let dp_opt = match self.resolve_disk_path(rel) {
    Ok(p) => p
    Err(e) => {
      self.last_error = e
      return 1
    }
  }
  self.mem_files.remove(rel)
  self.mem_dirs.remove(rel)
  match (dp_opt, self.disk) {
    (Some(dp), Some(ops)) =>
      match (ops.remove)(dp, recursive) {
        Ok(_) => {
          self.last_error = ""
          0
        }
        Err(e) => {
          self.last_error = e
          1
        }
      }
    _ => {
      self.last_error = ""
      0
    }
  }
}

///|
pub fn SessionFsHost::rename(
  self : SessionFsHost,
  src_raw : String,
  dst_raw : String,
) -> Int32 {
  let src = match self.normalize_path(src_raw) {
    Ok(r) if r != "" => r
    Ok(_) => {
      self.last_error = "invalid path"
      return 1
    }
    Err(e) => {
      self.last_error = e
      return 1
    }
  }
  let dst = match self.normalize_path(dst_raw) {
    Ok(r) if r != "" => r
    Ok(_) => {
      self.last_error = "invalid path"
      return 1
    }
    Err(e) => {
      self.last_error = e
      return 1
    }
  }
  let src_dp = match self.resolve_disk_path(src) {
    Ok(p) => p
    Err(e) => {
      self.last_error = e
      return 1
    }
  }
  let dst_dp = match self.resolve_disk_path(dst) {
    Ok(p) => p
    Err(e) => {
      self.last_error = e
      return 1
    }
  }
  match self.mem_files.get(src) {
    Some(b) => {
      self.mem_files.remove(src)
      self.ensure_parents_mem(dst)
      self.mem_files.set(dst, b)
    }
    None => ()
  }
  match (src_dp, dst_dp, self.disk) {
    (Some(sp), Some(dp), Some(ops)) =>
      match (ops.rename)(sp, dp) {
        Ok(_) => {
          self.last_error = ""
          0
        }
        Err(e) => {
          self.last_error = e
          1
        }
      }
    _ => {
      self.last_error = ""
      0
    }
  }
}

///|
pub fn SessionFsHost::usage_json(self : SessionFsHost) -> String {
  let mut used = 0L
  self.mem_files.each((_, b) => used = used + b.length().to_int64())
  "{\"usedBytes\":\{used},\"quotaBytes\":1073741824}"
}

///|
pub fn SessionFsHost::push_packet(
  self : SessionFsHost,
  meta_json : String,
  blobs : Array[Bytes],
) -> Unit {
  self.pending.push(@engine.capability_result_pack(meta_json, blobs))
}

///|
pub fn SessionFsHost::ready(self : SessionFsHost) -> Bool {
  self.pending.length() > 0
}

///|
pub fn SessionFsHost::poll_packet(self : SessionFsHost) -> Bytes? {
  if self.pending.length() > 0 {
    Some(self.pending.remove(0))
  } else {
    None
  }
}

///|
pub fn SessionFsHost::alloc_async_id(self : SessionFsHost) -> Int32 {
  let id = self.next_id
  self.next_id = id + 1
  id
}
