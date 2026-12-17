///|
/// JS fallback for `native_jailed_fs_backend`: enforces lexical path jail over `mem_fs_backend()`.

///|
pub fn native_jailed_fs_backend(_root_dir : String) -> FsBackend {
  let mem = mem_fs_backend()
  {
    read_bytes: fn(path) raise SandboxError {
      let rel = normalize_sandbox_path(path)
      if rel == "" {
        raise PathEscape(path)
      }
      (mem.read_bytes)(rel)
    },
    write_bytes: fn(path, data) raise SandboxError {
      let rel = normalize_sandbox_path(path)
      if rel == "" {
        raise PathEscape(path)
      }
      (mem.write_bytes)(rel, data)
    },
    remove_file: fn(path) raise SandboxError {
      let rel = normalize_sandbox_path(path)
      if rel == "" {
        raise PathEscape(path)
      }
      (mem.remove_file)(rel)
    },
    list_dir: fn(dir_prefix) raise SandboxError {
      let rel = normalize_sandbox_path(dir_prefix)
      (mem.list_dir)(rel)
    },
    exists: fn(path) {
      let rel = normalize_sandbox_path(path) catch { _ => return false }
      if rel == "" {
        return false
      }
      (mem.exists)(rel)
    },
    total_bytes: mem.total_bytes,
    stat_bytes: fn(path) {
      let rel = normalize_sandbox_path(path) catch { _ => return 0L }
      if rel == "" {
        return 0L
      }
      (mem.stat_bytes)(rel)
    },
  }
}
