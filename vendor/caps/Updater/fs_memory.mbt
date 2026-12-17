///|
/// Pure-MoonBit in-memory virtual filesystem (`MemoryUpdaterFs`) for `native+js`
/// updater testing and simulation.

///|
priv struct MemFile {
  data : Bytes
  mut executable : Bool
}

///|
priv enum MemNode {
  Dir
  File(MemFile)
  Link(String)
}

///|
pub struct MemoryUpdaterFs {
  priv nodes : Map[String, MemNode]
  mut fail_rename_on : String?
  mut disable_atomic_swap : Bool
}

///|
pub fn MemoryUpdaterFs::new() -> MemoryUpdaterFs {
  let nodes : Map[String, MemNode] = Map([])
  nodes.set("/", Dir)
  { nodes, fail_rename_on: None, disable_atomic_swap: false, }
}

///|
pub fn MemoryUpdaterFs::set_fail_rename_on(
  self : MemoryUpdaterFs,
  path : String?,
) -> Unit {
  self.fail_rename_on = match path {
    Some(p) => Some(norm_path(p))
    None => None
  }
}

///|
pub fn MemoryUpdaterFs::set_disable_atomic_swap(
  self : MemoryUpdaterFs,
  disabled : Bool,
) -> Unit {
  self.disable_atomic_swap = disabled
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn exists(self, path) {
  self.nodes.contains(norm_path(path))
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn is_dir(self, path) {
  match self.nodes.get(norm_path(path)) {
    Some(Dir) => true
    _ => false
  }
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn is_file(self, path) {
  match self.nodes.get(norm_path(path)) {
    Some(File(_)) => true
    _ => false
  }
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn is_symlink(self, path) {
  match self.nodes.get(norm_path(path)) {
    Some(Link(_)) => true
    _ => false
  }
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn is_executable(self, path) {
  match self.nodes.get(norm_path(path)) {
    Some(File(f)) => f.executable
    _ => false
  }
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn read_file(self, path) {
  match self.nodes.get(norm_path(path)) {
    Some(File(f)) => f.data
    Some(_) => raise InstallError("not a regular file: \{path}")
    None => raise InstallError("file not found: \{path}")
  }
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn write_file(
  self,
  path,
  data,
  executable~,
) {
  let p = norm_path(path)
  let par = path_parent(p)
  if par != p && !UpdaterFs::is_dir(self, par) {
    raise InstallError("parent directory missing: \{par}")
  }
  self.nodes.set(p, File({ data, executable, }))
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn write_symlink(self, target, link) {
  let p = norm_path(link)
  let par = path_parent(p)
  if par != p && !UpdaterFs::is_dir(self, par) {
    raise InstallError("parent directory missing: \{par}")
  }
  self.nodes.set(p, Link(target))
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn read_link(self, path) {
  match self.nodes.get(norm_path(path)) {
    Some(Link(t)) => t
    _ => raise InstallError("not a symlink: \{path}")
  }
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn create_dir(self, path) {
  let p = norm_path(path)
  if self.nodes.contains(p) {
    raise InstallError("already exists: \{p}")
  }
  let par = path_parent(p)
  if par != p && par != "." && !UpdaterFs::is_dir(self, par) {
    raise InstallError("parent directory missing: \{par}")
  }
  self.nodes.set(p, Dir)
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn create_dir_all(self, path) {
  let p = norm_path(path)
  if p == "/" || p == "." {
    self.nodes.set(p, Dir)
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
    match self.nodes.get(cur) {
      Some(Dir) => ()
      Some(_) => raise InstallError("path component is not a directory: \{cur}")
      None => self.nodes.set(cur, Dir)
    }
  }
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn list_dir(self, path) {
  let p = norm_path(path)
  if !UpdaterFs::is_dir(self, p) {
    raise InstallError("not a directory: \{p}")
  }
  let prefix = if p == "/" { "/" } else { "\{p}/" }
  let out : Array[String] = []
  for k, _ in self.nodes {
    if k.has_prefix(prefix) {
      let rest = k.clamped_view(start=prefix.length()).to_owned()
      if rest != "" && !rest.contains("/") {
        out.push(rest)
      }
    }
  }
  out.sort_by(compare_lex_utf8)
  out
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn remove_file(self, path) {
  let p = norm_path(path)
  match self.nodes.get(p) {
    None => raise InstallError("not found: \{p}")
    Some(Dir) => {
      let children = UpdaterFs::list_dir(self, p)
      if children.length() > 0 {
        raise InstallError("directory not empty: \{p}")
      }
      ignore(self.nodes.remove(p))
    }
    Some(_) => ignore(self.nodes.remove(p))
  }
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn remove_dir_all(self, path) {
  let p = norm_path(path)
  if !self.nodes.contains(p) {
    return
  }
  let prefix = if p == "/" { "/" } else { "\{p}/" }
  let to_remove : Array[String] = [p]
  for k, _ in self.nodes {
    if k.has_prefix(prefix) {
      to_remove.push(k)
    }
  }
  for k in to_remove {
    ignore(self.nodes.remove(k))
  }
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn rename(self, src, dst) {
  let s = norm_path(src)
  let d = norm_path(dst)
  match self.fail_rename_on {
    Some(bad) =>
      if s == bad || d == bad {
        raise InstallError("injected rename failure for \{bad}")
      }
    None => ()
  }
  if !self.nodes.contains(s) {
    raise InstallError("rename source missing: \{s}")
  }
  if s == d {
    return
  }
  let s_prefix = if s == "/" { "/" } else { "\{s}/" }
  let moved : Array[(String, MemNode)] = []
  let keys : Array[String] = []
  for k, v in self.nodes {
    if k == s {
      moved.push((d, v))
      keys.push(k)
    } else if k.has_prefix(s_prefix) {
      let rel = k.clamped_view(start=s_prefix.length()).to_owned()
      moved.push(("\{d}/\{rel}", v))
      keys.push(k)
    }
  }
  if UpdaterFs::is_dir(self, d) {
    UpdaterFs::remove_dir_all(self, d)
  }
  for k in keys {
    ignore(self.nodes.remove(k))
  }
  for pair in moved {
    self.nodes.set(pair.0, pair.1)
  }
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn atomic_swap(self, a, b) {
  if self.disable_atomic_swap {
    raise Unsupported("atomic swap disabled in memory fs")
  }
  let pa = norm_path(a)
  let pb = norm_path(b)
  if !self.nodes.contains(pa) || !self.nodes.contains(pb) {
    raise InstallError("atomic_swap target missing")
  }
  if pa == pb {
    return
  }
  let tmp = "/__caps_mem_swap_tmp__"
  UpdaterFs::rename(self, pa, tmp)
  errdefer (UpdaterFs::rename(self, tmp, pa) catch { _ => () })
  UpdaterFs::rename(self, pb, pa)
  UpdaterFs::rename(self, tmp, pb)
}

///|
pub impl UpdaterFs for MemoryUpdaterFs with fn set_executable(self, path, exec) {
  let p = norm_path(path)
  match self.nodes.get(p) {
    Some(File(f)) => f.executable = exec
    _ => raise InstallError("not a file: \{p}")
  }
}
