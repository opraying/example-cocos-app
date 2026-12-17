///|
/// Runtime capability-sandbox policy (`FileSandbox`) and audio cue port
/// (`AudioCuePort`), compiling identically on `native` and `js` with zero
/// source codegen (`effect/resources/*` + `guest-audio/*` replacement).

///|
#derive(Eq)
pub(all) enum AccessMode {
  ReadOnly
  ReadWrite
  WriteOnly
}

///|
#derive(Eq)
pub(all) suberror SandboxError {
  AccessDenied(String)
  PathEscape(String)
  UnmountedGrant(String)
  NotFound(String)
  QuotaExceeded(Int64, Int64)
  IoFailed(String)
}

///|
pub impl Show for SandboxError with fn output(self, logger) {
  match self {
    AccessDenied(m) => logger.write_string("AccessDenied(\{m})")
    PathEscape(p) => logger.write_string("PathEscape(\{p})")
    UnmountedGrant(p) => logger.write_string("UnmountedGrant(\{p})")
    NotFound(p) => logger.write_string("NotFound(\{p})")
    QuotaExceeded(got, cap) =>
      logger.write_string("QuotaExceeded(\{got}/\{cap})")
    IoFailed(m) => logger.write_string("IoFailed(\{m})")
  }
}

///|
pub(all) struct FsBackend {
  read_bytes : (String) -> Bytes raise SandboxError
  write_bytes : (String, Bytes) -> Unit raise SandboxError
  remove_file : (String) -> Unit raise SandboxError
  list_dir : (String) -> Array[String] raise SandboxError
  exists : (String) -> Bool
  total_bytes : () -> Int64
  stat_bytes : (String) -> Int64
}

///|
/// Deterministic in-memory `FsBackend` jailed under `root`.
pub fn mem_fs_backend() -> FsBackend {
  let files : Map[String, Bytes] = Map([])
  {
    read_bytes: fn(path) raise SandboxError {
      match files.get(path) {
        Some(b) => b
        None => raise NotFound(path)
      }
    },
    write_bytes: fn(path, data) { files.set(path, data) },
    remove_file: fn(path) raise SandboxError {
      if !files.contains(path) {
        raise NotFound(path)
      }
      files.remove(path)
    },
    list_dir: fn(dir_prefix) {
      let out : Array[String] = []
      let pfx = if dir_prefix == "" { "" } else { dir_prefix + "/" }
      files.each(fn(k, _v) { if pfx == "" || k.has_prefix(pfx) { out.push(k) } })
      out.sort()
      out
    },
    exists: fn(path) { files.contains(path) },
    total_bytes: fn() {
      let mut sum = 0L
      files.each(fn(_k, v) { sum = sum + v.length().to_int64() })
      sum
    },
    stat_bytes: fn(path) {
      match files.get(path) {
        Some(v) => v.length().to_int64()
        None => 0L
      }
    },
  }
}

///|
fn has_windows_drive(raw : String) -> Bool {
  if raw.length() < 2 {
    return false
  }
  let c0 = raw[0].to_int()
  let is_alpha = (c0 >= 65 && c0 <= 90) || (c0 >= 97 && c0 <= 122)
  is_alpha && raw[1].to_int() == 58
}

///|
/// Lexically validate & normalize a sandbox-relative path (`PathEscape` on
/// leading `/`, `\`, `\0`, drive letter, or `..` segments).
pub fn normalize_sandbox_path(raw : String) -> String raise SandboxError {
  if raw == "" {
    return ""
  }
  if raw.has_prefix("/") ||
    raw.contains("\\") ||
    raw.contains("\u0000") ||
    has_windows_drive(raw) {
    raise PathEscape(raw)
  }
  let parts : Array[String] = []
  for seg_view in raw.split("/") {
    let seg = seg_view.to_owned()
    if seg == "" || seg == "." {
      continue
    }
    if seg == ".." {
      raise PathEscape(raw)
    }
    parts.push(seg)
  }
  parts.join("/")
}

///|
pub struct FileSandbox {
  root_name : String
  mode : AccessMode
  quota_bytes : Int64?
  allowed_prefixes : Array[String]
  backend : FsBackend
}

///|
pub fn FileSandbox::new(
  root_name~ : String,
  mode~ : AccessMode = ReadWrite,
  quota_bytes~ : Int64? = None,
  allowed_prefixes~ : Array[String] = [],
  backend~ : FsBackend = mem_fs_backend(),
) -> FileSandbox {
  { root_name, mode, quota_bytes, allowed_prefixes, backend, }
}

///|
fn FileSandbox::resolve_rel(
  self : FileSandbox,
  raw_path : String,
  require_non_empty~ : Bool,
) -> String raise SandboxError {
  let rel = normalize_sandbox_path(raw_path)
  if require_non_empty && rel == "" {
    raise PathEscape(raw_path)
  }
  if self.allowed_prefixes.length() > 0 && rel != "" {
    let mut matched = false
    for p in self.allowed_prefixes {
      if rel == p || rel.has_prefix(p + "/") {
        matched = true
        break
      }
    }
    if !matched {
      raise UnmountedGrant(rel)
    }
  }
  rel
}

///|
fn FileSandbox::full_key(self : FileSandbox, rel : String) -> String {
  if rel == "" {
    self.root_name
  } else {
    self.root_name + "/" + rel
  }
}

///|
fn FileSandbox::check_read(self : FileSandbox) -> Unit raise SandboxError {
  match self.mode {
    WriteOnly => raise AccessDenied("sandbox '\{self.root_name}' is write-only")
    ReadOnly | ReadWrite => ()
  }
}

///|
fn FileSandbox::check_write(self : FileSandbox) -> Unit raise SandboxError {
  match self.mode {
    ReadOnly => raise AccessDenied("sandbox '\{self.root_name}' is read-only")
    WriteOnly | ReadWrite => ()
  }
}

///|
pub fn FileSandbox::read_bytes(
  self : FileSandbox,
  path : String,
) -> Bytes raise SandboxError {
  self.check_read()
  let rel = self.resolve_rel(path, require_non_empty=true)
  (self.backend.read_bytes)(self.full_key(rel))
}

///|
pub fn FileSandbox::read_text(
  self : FileSandbox,
  path : String,
) -> String raise SandboxError {
  let bytes = self.read_bytes(path)
  @utf8.decode(bytes) catch {
    _ => raise IoFailed("invalid utf-8")
  }
}

///|
pub fn FileSandbox::write_bytes(
  self : FileSandbox,
  path : String,
  data : Bytes,
) -> Unit raise SandboxError {
  self.check_write()
  let rel = self.resolve_rel(path, require_non_empty=true)
  let key = self.full_key(rel)
  match self.quota_bytes {
    Some(limit) => {
      let existing = (self.backend.stat_bytes)(key)
      let projected = (self.backend.total_bytes)() -
        existing +
        data.length().to_int64()
      if projected > limit {
        raise QuotaExceeded(projected, limit)
      }
    }
    None => ()
  }
  (self.backend.write_bytes)(key, data)
}

///|
pub fn FileSandbox::write_text(
  self : FileSandbox,
  path : String,
  text : String,
) -> Unit raise SandboxError {
  self.write_bytes(path, @utf8.encode(text))
}

///|
pub fn FileSandbox::remove(
  self : FileSandbox,
  path : String,
) -> Unit raise SandboxError {
  self.check_write()
  let rel = self.resolve_rel(path, require_non_empty=true)
  (self.backend.remove_file)(self.full_key(rel))
}

///|
pub fn FileSandbox::list_dir(
  self : FileSandbox,
  dir~ : String = "",
) -> Array[String] raise SandboxError {
  self.check_read()
  let rel = self.resolve_rel(dir, require_non_empty=false)
  let base = self.full_key(rel)
  let items = (self.backend.list_dir)(base)
  let trim_pfx = self.root_name + "/"
  let out : Array[String] = []
  for item in items {
    if item.has_prefix(trim_pfx) {
      out.push(item[trim_pfx.length():].to_owned())
    } else {
      out.push(item)
    }
  }
  out
}

///|
pub fn FileSandbox::exists(self : FileSandbox, path : String) -> Bool {
  let rel = self.resolve_rel(path, require_non_empty=true) catch {
    _ => return false
  }
  (self.backend.exists)(self.full_key(rel))
}
