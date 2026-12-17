///|
/// Cross-platform app installation, staging, atomic swap, and leftover cleanup
/// (`native+js` via `UpdaterFs` trait + `MemoryUpdaterFs`; real OS ops via
/// `NativeUpdaterFs`).

///|
pub const OLD_PREFIX : String = ".updater-old-"

///|
pub const STAGED_PREFIX : String = ".updater-staged-"

///|
#derive(Eq, Debug)
pub(all) enum InstallPlatform {
  MacOS
  Linux
  Windows
}

///|
pub(open) trait UpdaterFs {
  fn exists(Self, String) -> Bool
  fn is_dir(Self, String) -> Bool
  fn is_file(Self, String) -> Bool
  fn is_symlink(Self, String) -> Bool
  fn is_executable(Self, String) -> Bool
  fn read_file(Self, String) -> Bytes raise UpdaterError
  fn write_file(Self, String, Bytes, executable~ : Bool) -> Unit raise UpdaterError
  fn write_symlink(Self, String, String) -> Unit raise UpdaterError
  fn read_link(Self, String) -> String raise UpdaterError
  fn create_dir(Self, String) -> Unit raise UpdaterError
  fn create_dir_all(Self, String) -> Unit raise UpdaterError
  fn list_dir(Self, String) -> Array[String] raise UpdaterError
  fn remove_file(Self, String) -> Unit raise UpdaterError
  fn remove_dir_all(Self, String) -> Unit raise UpdaterError
  fn rename(Self, String, String) -> Unit raise UpdaterError
  fn atomic_swap(Self, String, String) -> Unit raise UpdaterError
  fn set_executable(Self, String, Bool) -> Unit raise UpdaterError
}

///|
pub fn norm_path(path : String) -> String {
  let replaced = StringBuilder()
  for c in path {
    if c == '\\' {
      replaced.write_char('/')
    } else {
      replaced.write_char(c)
    }
  }
  let raw = replaced.to_string()
  let abs = raw.has_prefix("/")
  let segs : Array[String] = []
  for part in raw.split("/") {
    let s = part.to_owned()
    if s == "" || s == "." {
      continue
    }
    if s == ".." {
      if segs.length() > 0 && segs[segs.length() - 1] != ".." {
        ignore(segs.pop())
      } else if !abs {
        segs.push("..")
      }
    } else {
      segs.push(s)
    }
  }
  let out = segs.join("/")
  if abs {
    "/" + out
  } else if out == "" {
    "."
  } else {
    out
  }
}

///|
pub fn path_join(a : String, b : String) -> String {
  if b == "" || b == "." {
    return norm_path(a)
  }
  if a == "" || a == "." {
    return norm_path(b)
  }
  if b.has_prefix("/") {
    return norm_path(b)
  }
  norm_path("\{a}/\{b}")
}

///|
pub fn path_parent(path : String) -> String {
  let p = norm_path(path)
  if p == "/" || p == "." {
    return p
  }
  match p.rev_find("/") {
    Some(0) => "/"
    Some(idx) => p.clamped_view(end=idx).to_owned()
    None => "."
  }
}

///|
pub fn path_filename(path : String) -> String {
  let p = norm_path(path)
  if p == "/" || p == "." {
    return ""
  }
  match p.rev_find("/") {
    Some(idx) => p.clamped_view(start=idx + 1).to_owned()
    None => p
  }
}

///|
pub fn path_strip_prefix(path : String, root : String) -> String? {
  let p = norm_path(path)
  let r = norm_path(root)
  if p == r {
    return Some("")
  }
  let prefix = if r == "/" { "/" } else { "\{r}/" }
  if p.has_prefix(prefix) {
    Some(p.clamped_view(start=prefix.length()).to_owned())
  } else {
    None
  }
}

///|
/// Collect all `TarEntry` records under `root` in `fs`, skipping `._*` and
/// `.updater-*` entries.
pub fn collect_tree_entries(
  fs : &UpdaterFs,
  root : String,
) -> Array[TarEntry] raise UpdaterError {
  let r = norm_path(root)
  if !fs.is_dir(r) {
    raise InstallError("not a directory: \{r}")
  }
  let out : Array[TarEntry] = []
  fn walk(cur : String, rel_prefix : String) -> Unit raise UpdaterError {
    let names = fs.list_dir(cur)
    names.sort()
    for name in names {
      if tar_should_skip_path(name) {
        continue
      }
      let child_path = path_join(cur, name)
      let rel = if rel_prefix == "" { name } else { "\{rel_prefix}/\{name}" }
      if fs.is_symlink(child_path) {
        out.push(TarEntry::symlink(rel, fs.read_link(child_path)))
      } else if fs.is_dir(child_path) {
        out.push(TarEntry::dir(rel))
        walk(child_path, rel)
      } else if fs.is_file(child_path) {
        out.push(
          TarEntry::file(
            rel,
            fs.read_file(child_path),
            executable=fs.is_executable(child_path),
          ),
        )
      }
    }
  }
  walk(r, "")
  out
}

///|
/// Unpack a canonical ustar `.tar` archive into `dest_dir`, skipping `._*`
/// AppleDouble files and validating against path traversal.
pub fn unpack_tar_into(
  fs : &UpdaterFs,
  tar_bytes : Bytes,
  dest_dir : String,
) -> Unit raise UpdaterError {
  let entries = parse_tar_entries(tar_bytes)
  fs.create_dir_all(dest_dir)
  for e in entries {
    let out_path = path_join(dest_dir, e.path)
    match e.kind {
      Directory => fs.create_dir_all(out_path)
      Symlink => {
        fs.create_dir_all(path_parent(out_path))
        fs.write_symlink(e.link_target, out_path)
      }
      Regular => {
        fs.create_dir_all(path_parent(out_path))
        fs.write_file(out_path, e.data, executable=e.executable)
      }
    }
  }
}

///|
/// An installed app on disk (or in virtual FS) ready to verify, stage, and swap.
pub struct Installation {
  root : String
  executable : String
  platform : InstallPlatform
  pid : Int32
  fs : &UpdaterFs
  codesign_check : (String) -> Unit raise UpdaterError
}

///|
/// An update unpacked and verified beside the installed app, awaiting `finish()`.
pub struct StagedUpdate {
  installation : Installation
  scratch_dir : String
  new_app_dir : String
  target_root : String
  new_executable_rel : String
  mut consumed : Bool
}

///|
pub fn Installation::directory(
  fs : &UpdaterFs,
  root : String,
  executable : String,
  platform~ : InstallPlatform = default_platform(),
  pid~ : Int32 = current_pid(),
  codesign_check~ : (String) -> Unit raise UpdaterError = fn(_) { () },
) -> Installation raise UpdaterError {
  let r = norm_path(root)
  let e = norm_path(executable)
  let rel = match path_strip_prefix(e, r) {
    Some(s) if s != "" => s
    _ => raise InstallError("executable '\{e}' is not inside root '\{r}'")
  }
  { root: r, executable: rel, platform, pid, fs, codesign_check, }
}

///|
/// Discover an installed app from its executable path, verifying its config
/// asset and app id match.
pub fn Installation::of(
  fs : &UpdaterFs,
  executable_path : String,
  app_id : String,
  config_bytes : Bytes,
  platform~ : InstallPlatform = default_platform(),
  pid~ : Int32 = current_pid(),
  codesign_check~ : (String) -> Unit raise UpdaterError = fn(_) { () },
) -> Installation raise UpdaterError {
  let exe_clean = match platform {
    Linux => linux_clean_exe_path(norm_path(executable_path))
    _ => norm_path(executable_path)
  }
  let parent = path_parent(exe_clean)
  let root = match platform {
    MacOS =>
      match macos_bundle_root_from_exe(exe_clean) {
        Some(bundle) => bundle
        None =>
          raise InstallError(
            "executable '\{exe_clean}' is not inside a .app bundle",
          )
      }
    Linux | Windows => parent
  }
  let rel = match path_strip_prefix(exe_clean, root) {
    Some(s) if s != "" => s
    _ => raise InstallError("cannot relativize executable under root")
  }
  let res_assets = match platform {
    MacOS => path_join(root, "Contents/Resources/assets")
    Linux | Windows => path_join(root, "assets")
  }
  let cfg_path = path_join(res_assets, CONFIG_ASSET)
  let held = fs.read_file(cfg_path) catch {
    _ => raise InstallError("missing updater config asset at \{cfg_path}")
  }
  if held != config_bytes {
    raise InstallError("updater config asset bytes mismatch")
  }
  let app_json_path = match platform {
    MacOS => path_join(root, "Contents/Resources/app.json")
    Linux | Windows => path_join(root, "app.json")
  }
  let actual_id = match read_app_json_id(fs, app_json_path) {
    Some(id) => id
    None =>
      match read_app_json_id(fs, path_join(res_assets, "app.json")) {
        Some(id) => id
        None => raise InstallError("missing app.json id under \{root}")
      }
  }
  if actual_id != app_id {
    raise InstallError(
      "app id mismatch: expected '\{app_id}', got '\{actual_id}'",
    )
  }
  { root, executable: rel, platform, pid, fs, codesign_check, }
}

///|
fn read_app_json_id(fs : &UpdaterFs, path : String) -> String? {
  let bytes = fs.read_file(path) catch { _ => return None }
  let text = @utf8.decode_lossy(bytes)
  let parsed = @json.parse(text) catch { _ => return None }
  match parsed {
    Object(m) =>
      match m.get("id") {
        Some(String(s)) => Some(s)
        _ => None
      }
    _ => None
  }
}

///|
pub fn Installation::root_dir(self : Installation) -> String {
  self.root
}

///|
pub fn Installation::executable_rel(self : Installation) -> String {
  self.executable
}

///|
pub fn Installation::scratch_parent(self : Installation) -> String {
  path_parent(self.root)
}

///|
pub fn Installation::staged_dir_path(
  self : Installation,
) -> String raise UpdaterError {
  let name = path_filename(self.root)
  if name == "" {
    raise InstallError("installation root has no directory name")
  }
  path_join(self.scratch_parent(), "\{STAGED_PREFIX}\{self.pid}-\{name}")
}

///|
pub fn Installation::can_install(self : Installation) -> Bool {
  let parent = self.scratch_parent()
  for attempt in 0..<16 {
    let probe = path_join(
      parent,
      "\{STAGING_PREFIX}probe-\{self.pid}-\{attempt}",
    )
    if self.fs.exists(probe) {
      continue
    }
    try {
      self.fs.create_dir(probe)
      self.fs.remove_file(probe)
      return true
    } catch {
      _ => return false
    }
  }
  false
}

///|
/// Serialize the installed app into a canonical patch reference `.tar`
/// (`root = "app"`, normalized modes) and return `(tar_bytes, sha256_hex)`.
pub fn Installation::delta_base(
  self : Installation,
) -> (Bytes, String) raise UpdaterError {
  let entries = collect_tree_entries(self.fs, self.root)
  serialize_base_tar(entries)
}

///|
/// Remove leftover staging directories from crashed runs of *this* app
/// (different PID) and `.updater-old-*` entries inside the app dir.
pub fn Installation::remove_leftovers(self : Installation) -> Unit {
  let own_staged = self.staged_dir_path() catch { _ => "" }
  let app_name = path_filename(self.root)
  if app_name != "" {
    let entries = self.fs.list_dir(self.scratch_parent()) catch { _ => [] }
    for entry in entries {
      if entry.has_prefix(STAGED_PREFIX) {
        let rest = entry.clamped_view(start=STAGED_PREFIX.length()).to_owned()
        match rest.find("-") {
          Some(dash) => {
            let pid_part = rest.clamped_view(end=dash).to_owned()
            let name_part = rest.clamped_view(start=dash + 1).to_owned()
            if is_all_ascii_digits(pid_part) && name_part == app_name {
              let full = path_join(self.scratch_parent(), entry)
              if full != own_staged {
                self.fs.remove_dir_all(full) catch {
                  _ => ()
                }
              }
            }
          }
          None => ()
        }
      }
    }
  }
  sweep_old_entries(self.fs, self.root, self.executable)
}

///|
fn is_all_ascii_digits(s : String) -> Bool {
  if s == "" {
    return false
  }
  for c in s {
    let cp = c.to_int()
    if cp < '0'.to_int() || cp > '9'.to_int() {
      return false
    }
  }
  true
}

///|
fn sweep_old_entries(
  fs : &UpdaterFs,
  root : String,
  executable_rel : String,
) -> Unit {
  let mut cur = root
  let parts : Array[String] = []
  for seg in executable_rel.split("/") {
    let s = seg.to_owned()
    if s != "" {
      parts.push(s)
    }
  }
  let dir_count = if parts.length() > 0 { parts.length() - 1 } else { 0 }
  for i in 0..<=dir_count {
    let entries = fs.list_dir(cur) catch { _ => [] }
    for entry in entries {
      if entry.contains(OLD_PREFIX) {
        let p = path_join(cur, entry)
        if fs.is_dir(p) {
          fs.remove_dir_all(p) catch {
            _ => ()
          }
        } else {
          fs.remove_file(p) catch {
            _ => ()
          }
        }
      }
    }
    if i < dir_count {
      cur = path_join(cur, parts[i])
    }
  }
}

///|
/// Stage a canonical `.tar` update beside the installed app, verify its single
/// root directory, single runnable executable, and optional code-signature hook.
pub fn Installation::stage(
  self : Installation,
  tar_bytes : Bytes,
) -> StagedUpdate raise UpdaterError {
  let scratch = self.staged_dir_path()
  self.fs.remove_dir_all(scratch) catch {
    _ => ()
  }
  self.fs.create_dir(scratch)
  errdefer (self.fs.remove_dir_all(scratch) catch { _ => () })
  unpack_tar_into(self.fs, tar_bytes, scratch)
  let top = self.fs.list_dir(scratch)
  if top.length() != 1 {
    raise InstallError("update archive must contain exactly one root directory")
  }
  let new_app_dir = path_join(scratch, top[0])
  if !self.fs.is_dir(new_app_dir) {
    raise InstallError("update archive root entry must be a directory")
  }
  let new_exe_rel = self.check_new_app(new_app_dir)
  let target_root = match self.platform {
    MacOS => macos_target_path(self.fs, self.root, new_app_dir)
    Linux | Windows => self.root
  }
  {
    installation: self,
    scratch_dir: scratch,
    new_app_dir,
    target_root,
    new_executable_rel: new_exe_rel,
    consumed: false,
  }
}

///|
fn Installation::check_new_app(
  self : Installation,
  new_app_dir : String,
) -> String raise UpdaterError {
  let candidate = path_join(new_app_dir, self.executable)
  let exe_rel = if self.fs.is_file(candidate) {
    self.executable
  } else {
    match self.platform {
      MacOS => macos_find_executable(self.fs, new_app_dir, self.executable)
      Linux =>
        find_single_runnable_in_dir(
          self.fs,
          new_app_dir,
          self.executable,
          false,
        )
      Windows =>
        find_single_runnable_in_dir(self.fs, new_app_dir, self.executable, true)
    }
  }
  let full_exe = path_join(new_app_dir, exe_rel)
  match self.platform {
    MacOS | Linux =>
      if !self.fs.is_executable(full_exe) {
        raise InstallError("new app executable is not executable: \{full_exe}")
      }
    Windows =>
      if !exe_rel.has_suffix(".exe") && !exe_rel.has_suffix(".EXE") {
        raise InstallError("new Windows app executable must end in .exe")
      }
  }
  (self.codesign_check)(new_app_dir)
  exe_rel
}

///|
pub fn find_single_runnable_in_dir(
  fs : &UpdaterFs,
  new_app_dir : String,
  installed_exe_rel : String,
  windows_exe : Bool,
) -> String raise UpdaterError {
  let rel_dir = path_parent(installed_exe_rel)
  let search_dir = if rel_dir == "." || rel_dir == "" {
    new_app_dir
  } else {
    path_join(new_app_dir, rel_dir)
  }
  let entries = fs.list_dir(search_dir) catch {
    _ => raise InstallError("missing executable directory \{search_dir}")
  }
  let found : Array[String] = []
  for name in entries {
    let full = path_join(search_dir, name)
    if !fs.is_file(full) {
      continue
    }
    let ok = if windows_exe {
      name.has_suffix(".exe") || name.has_suffix(".EXE")
    } else {
      fs.is_executable(full)
    }
    if ok {
      let rel = if rel_dir == "." || rel_dir == "" {
        name
      } else {
        "\{rel_dir}/\{name}"
      }
      found.push(rel)
    }
  }
  if found.length() != 1 {
    raise InstallError(
      "expected a single app executable in '\{rel_dir}', found \{found.length()}",
    )
  }
  found[0]
}

///|
/// Swap the staged update into place, returning the path to the new executable
/// to restart. Cleans up scratch on completion or failure.
pub fn StagedUpdate::finish(self : StagedUpdate) -> String raise UpdaterError {
  if self.consumed {
    raise InstallError("staged update already consumed")
  }
  self.consumed = true
  let inst = self.installation
  if !inst.fs.exists(inst.root) {
    inst.fs.remove_dir_all(self.scratch_dir) catch {
      _ => ()
    }
    raise InstallError("installed app moved or disappeared: \{inst.root}")
  }
  if self.target_root != inst.root {
    inst.remove_leftovers()
  }
  defer (inst.fs.remove_dir_all(self.scratch_dir) catch { _ => () })
  match inst.platform {
    MacOS =>
      macos_swap_directory(
        inst.fs,
        inst.root,
        self.new_app_dir,
        self.target_root,
        inst.pid,
      )
    Linux =>
      linux_swap_directory(inst.fs, inst.root, self.new_app_dir, inst.pid)
    Windows =>
      windows_swap_entries(
        inst.fs,
        inst.root,
        self.new_app_dir,
        inst.executable,
        inst.pid,
      )
  }
  path_join(self.target_root, self.new_executable_rel)
}

///|
pub fn StagedUpdate::discard(self : StagedUpdate) -> Unit {
  if !self.consumed {
    self.consumed = true
    self.installation.fs.remove_dir_all(self.scratch_dir) catch {
      _ => ()
    }
  }
}

///|
/// Convenience helper: stage and finish an update tar in one call.
pub fn Installation::install(
  self : Installation,
  tar_bytes : Bytes,
) -> String raise UpdaterError {
  let staged = self.stage(tar_bytes)
  staged.finish()
}

///|
/// Generic 2-rename atomic directory swap (`root -> old`, `new -> target`),
/// rolling back `old -> root` if the second rename fails, then removing `old`.
pub fn two_rename_swap(
  fs : &UpdaterFs,
  root : String,
  new_dir : String,
  target : String,
  pid : Int32,
) -> Unit raise UpdaterError {
  let name = path_filename(root)
  if name == "" {
    raise InstallError("root has no directory name")
  }
  let old = path_join(path_parent(root), "\{OLD_PREFIX}\{pid}-\{name}")
  fs.rename(root, old)
  errdefer (fs.rename(old, root) catch { _ => () })
  fs.rename(new_dir, target)
  fs.remove_dir_all(old) catch {
    _ => ()
  }
}
