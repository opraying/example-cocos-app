///|
/// Portable OS Shell operations (`reveal_path` / `reveal_in_folder`,
/// `move_to_trash`, `open_with_default`, `quick_look_preview`)
/// for `caps/desktop_io` (`supported_targets = "native+js"`).

///|
pub(open) trait ShellOpsDriver {
  fn is_supported(Self) -> Bool
  fn reveal_path(Self, String) -> Result[Unit, String]
  fn move_to_trash(Self, String) -> Result[Unit, String]
  fn open_with_default(Self, String) -> Result[Unit, String]
  fn reveal_in_folder(Self, String) -> Result[Unit, String] = _
  fn quick_look_preview(Self, String) -> Result[Unit, String] = _
}

///|
impl ShellOpsDriver with fn reveal_in_folder(self, path) {
  self.reveal_path(path)
}

///|
impl ShellOpsDriver with fn quick_look_preview(_self, _path) {
  Err("quick look preview unsupported on this platform")
}

///|
pub struct NoopShellOpsDriver(Unit)

///|
pub fn NoopShellOpsDriver::new() -> NoopShellOpsDriver {
  NoopShellOpsDriver(())
}

///|
pub impl ShellOpsDriver for NoopShellOpsDriver with fn is_supported(_self) {
  false
}

///|
pub impl ShellOpsDriver for NoopShellOpsDriver with fn reveal_path(_self, _path) {
  Err("shell ops unsupported on this platform")
}

///|
pub impl ShellOpsDriver for NoopShellOpsDriver with fn move_to_trash(
  _self,
  _path,
) {
  Err("shell ops unsupported on this platform")
}

///|
pub impl ShellOpsDriver for NoopShellOpsDriver with fn open_with_default(
  _self,
  _path,
) {
  Err("shell ops unsupported on this platform")
}

///|
pub struct MemoryShellOpsDriver {
  priv revealed : Array[String]
  priv trashed : Array[String]
  priv opened : Array[String]
  priv quick_looked : Array[String]
}

///|
pub fn MemoryShellOpsDriver::new() -> MemoryShellOpsDriver {
  { revealed: [], trashed: [], opened: [], quick_looked: [], }
}

///|
pub fn MemoryShellOpsDriver::revealed_paths(
  self : MemoryShellOpsDriver,
) -> Array[String] {
  self.revealed.copy()
}

///|
pub fn MemoryShellOpsDriver::trashed_paths(
  self : MemoryShellOpsDriver,
) -> Array[String] {
  self.trashed.copy()
}

///|
pub fn MemoryShellOpsDriver::opened_paths(
  self : MemoryShellOpsDriver,
) -> Array[String] {
  self.opened.copy()
}

///|
pub fn MemoryShellOpsDriver::quick_looked_paths(
  self : MemoryShellOpsDriver,
) -> Array[String] {
  self.quick_looked.copy()
}

///|
pub impl ShellOpsDriver for MemoryShellOpsDriver with fn is_supported(_self) {
  true
}

///|
pub impl ShellOpsDriver for MemoryShellOpsDriver with fn reveal_path(self, path) {
  self.revealed.push(path)
  Ok(())
}

///|
pub impl ShellOpsDriver for MemoryShellOpsDriver with fn move_to_trash(
  self,
  path,
) {
  self.trashed.push(path)
  Ok(())
}

///|
pub impl ShellOpsDriver for MemoryShellOpsDriver with fn open_with_default(
  self,
  path,
) {
  self.opened.push(path)
  Ok(())
}

///|
pub impl ShellOpsDriver for MemoryShellOpsDriver with fn quick_look_preview(
  self,
  path,
) {
  self.quick_looked.push(path)
  Ok(())
}

///|
pub struct ShellOpsHost(&ShellOpsDriver)

///|
pub fn[D : ShellOpsDriver] ShellOpsHost::new(driver : D) -> ShellOpsHost {
  ShellOpsHost(driver)
}

///|
fn validate_shell_target(path : String) -> Result[String, String] {
  if path == "" || path.contains("\u0000") {
    return Err("invalid shell target path")
  }
  Ok(path)
}

///|
pub fn ShellOpsHost::is_supported(self : ShellOpsHost) -> Bool {
  self.0.is_supported()
}

///|
pub fn ShellOpsHost::reveal_path(
  self : ShellOpsHost,
  path : String,
) -> Result[Unit, String] {
  match validate_shell_target(path) {
    Ok(p) => self.0.reveal_path(p)
    Err(e) => Err(e)
  }
}

///|
pub fn ShellOpsHost::reveal_in_folder(
  self : ShellOpsHost,
  path : String,
) -> Result[Unit, String] {
  match validate_shell_target(path) {
    Ok(p) => self.0.reveal_in_folder(p)
    Err(e) => Err(e)
  }
}

///|
pub fn ShellOpsHost::move_to_trash(
  self : ShellOpsHost,
  path : String,
) -> Result[Unit, String] {
  match validate_shell_target(path) {
    Ok(p) => self.0.move_to_trash(p)
    Err(e) => Err(e)
  }
}

///|
pub fn ShellOpsHost::open_with_default(
  self : ShellOpsHost,
  path : String,
) -> Result[Unit, String] {
  match validate_shell_target(path) {
    Ok(p) => self.0.open_with_default(p)
    Err(e) => Err(e)
  }
}

///|
pub fn ShellOpsHost::quick_look_preview(
  self : ShellOpsHost,
  path : String,
) -> Result[Unit, String] {
  match validate_shell_target(path) {
    Ok(p) => self.0.quick_look_preview(p)
    Err(e) => Err(e)
  }
}
