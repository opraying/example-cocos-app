///|
/// Portable updater host & driver trait (`supported_targets = "native+js"`):
/// bridges `check_release` + `Installation` staging/swapping into `NativeCapBundle`
/// and OS platform drivers.

///|
pub(open) trait UpdaterDriver {
  fn platform(Self) -> InstallPlatform
  fn is_supported(Self) -> Bool
  fn check_update(Self, UpdaterConfig, Bytes, String?, String) -> AvailableUpdate? raise UpdaterError
  fn install_update(Self, String, String, Bytes) -> String raise UpdaterError
}

///|
pub struct NoopUpdaterDriver(InstallPlatform)

///|
pub fn NoopUpdaterDriver::new(
  platform~ : InstallPlatform = default_platform(),
) -> NoopUpdaterDriver {
  NoopUpdaterDriver(platform)
}

///|
pub extend NoopUpdaterDriver with UpdaterDriver::{
  platform,
  is_supported,
  check_update,
  install_update,
}

///|
pub impl UpdaterDriver for NoopUpdaterDriver with fn platform(self) {
  self.0
}

///|
pub impl UpdaterDriver for NoopUpdaterDriver with fn is_supported(_self) {
  false
}

///|
pub impl UpdaterDriver for NoopUpdaterDriver with fn check_update(
  _self,
  _config,
  _manifest_bytes,
  _sig_b64,
  _target_os,
) {
  None
}

///|
pub impl UpdaterDriver for NoopUpdaterDriver with fn install_update(
  _self,
  _root_dir,
  _exe_path,
  _tar_bytes,
) {
  raise Unsupported("updater driver disabled")
}

///|
/// Deterministic in-memory updater driver for tests & headless hosts.
pub struct MemoryUpdaterDriver {
  priv target_platform : InstallPlatform
  priv fs : MemoryUpdaterFs
  priv mut install_count : Int32
  priv mut last_installed_exe : String?
}

///|
pub fn MemoryUpdaterDriver::new(
  platform~ : InstallPlatform = default_platform(),
  fs~ : MemoryUpdaterFs = MemoryUpdaterFs::new(),
) -> MemoryUpdaterDriver {
  { target_platform: platform, fs, install_count: 0, last_installed_exe: None, }
}

///|
pub fn MemoryUpdaterDriver::fs(self : MemoryUpdaterDriver) -> MemoryUpdaterFs {
  self.fs
}

///|
pub fn MemoryUpdaterDriver::install_count(self : MemoryUpdaterDriver) -> Int32 {
  self.install_count
}

///|
pub fn MemoryUpdaterDriver::last_installed_exe(
  self : MemoryUpdaterDriver,
) -> String? {
  self.last_installed_exe
}

///|
pub extend MemoryUpdaterDriver with UpdaterDriver::{
  platform,
  is_supported,
  check_update,
  install_update,
}

///|
pub impl UpdaterDriver for MemoryUpdaterDriver with fn platform(self) {
  self.target_platform
}

///|
pub impl UpdaterDriver for MemoryUpdaterDriver with fn is_supported(_self) {
  true
}

///|
pub impl UpdaterDriver for MemoryUpdaterDriver with fn check_update(
  _self,
  config,
  manifest_bytes,
  sig_b64,
  target_os,
) {
  check_release(config, manifest_bytes, sig_b64, target_os)
}

///|
pub impl UpdaterDriver for MemoryUpdaterDriver with fn install_update(
  self,
  root_dir,
  exe_path,
  tar_bytes,
) {
  let inst = Installation::directory(
    self.fs,
    root_dir,
    exe_path,
    platform=self.target_platform,
    pid=current_pid(),
  )
  let next_exe = inst.install(tar_bytes)
  self.install_count += 1
  self.last_installed_exe = Some(next_exe)
  next_exe
}

///|
/// Verify that a staged executable payload matches the expected OS binary magic
/// header (`Mach-O` / Universal Fat on macOS, `PE MZ` on Windows, `ELF` on Linux)
/// before atomic swap. Raises `UpdaterError::SignatureError` on corrupt or
/// mismatched binaries.
pub fn verify_executable_magic(
  platform : InstallPlatform,
  bytes : Bytes,
) -> Unit raise UpdaterError {
  if bytes.length() < 4 {
    raise SignatureError("staged executable is empty or truncated")
  }
  match platform {
    InstallPlatform::MacOS => {
      let b0 = bytes[0]
      let b1 = bytes[1]
      let b2 = bytes[2]
      let b3 = bytes[3]
      let is_macho64_le = b0 == b'\xCF' &&
        b1 == b'\xFA' &&
        b2 == b'\xED' &&
        b3 == b'\xFE'
      let is_macho64_be = b0 == b'\xFE' &&
        b1 == b'\xED' &&
        b2 == b'\xFA' &&
        b3 == b'\xCF'
      let is_fat_be = b0 == b'\xCA' &&
        b1 == b'\xFE' &&
        b2 == b'\xBA' &&
        b3 == b'\xBE'
      let is_fat_le = b0 == b'\xBE' &&
        b1 == b'\xBA' &&
        b2 == b'\xFE' &&
        b3 == b'\xCA'
      if !(is_macho64_le || is_macho64_be || is_fat_be || is_fat_le) {
        raise SignatureError("invalid Mach-O executable header")
      }
    }
    InstallPlatform::Windows =>
      if bytes[0] != b'\x4D' || bytes[1] != b'\x5A' {
        raise SignatureError("invalid PE MZ executable header")
      }
    InstallPlatform::Linux =>
      if bytes[0] != b'\x7F' ||
        bytes[1] != b'\x45' ||
        bytes[2] != b'\x4C' ||
        bytes[3] != b'\x46' {
        raise SignatureError("invalid ELF executable header")
      }
  }
}

///|
/// Native OS updater driver backed by `NativeUpdaterFs` and optional codesign verification.
pub struct NativeUpdaterDriver {
  priv target_platform : InstallPlatform
  priv headless : Bool
  priv codesign_check : (String) -> Unit raise UpdaterError
}

///|
pub fn NativeUpdaterDriver::new(
  platform~ : InstallPlatform = default_platform(),
  headless~ : Bool = false,
  codesign_check~ : (String) -> Unit raise UpdaterError = fn(_) { () },
) -> NativeUpdaterDriver {
  { target_platform: platform, headless, codesign_check, }
}

///|
pub extend NativeUpdaterDriver with UpdaterDriver::{
  platform,
  is_supported,
  check_update,
  install_update,
}

///|
pub impl UpdaterDriver for NativeUpdaterDriver with fn platform(self) {
  self.target_platform
}

///|
pub impl UpdaterDriver for NativeUpdaterDriver with fn is_supported(self) {
  !self.headless
}

///|
pub impl UpdaterDriver for NativeUpdaterDriver with fn check_update(
  _self,
  config,
  manifest_bytes,
  sig_b64,
  target_os,
) {
  check_release(config, manifest_bytes, sig_b64, target_os)
}

///|
pub impl UpdaterDriver for NativeUpdaterDriver with fn install_update(
  self,
  root_dir,
  exe_path,
  tar_bytes,
) {
  if self.headless {
    raise Unsupported("updater disabled in headless mode")
  }
  let fs = default_updater_fs()
  let inst = Installation::directory(
    fs,
    root_dir,
    exe_path,
    platform=self.target_platform,
    pid=current_pid(),
    codesign_check=self.codesign_check,
  )
  inst.install(tar_bytes)
}

///|
/// Coordinator around an `UpdaterDriver`.
pub struct UpdaterHost {
  priv driver : &UpdaterDriver
}

///|
pub fn[D : UpdaterDriver] UpdaterHost::new(driver : D) -> UpdaterHost {
  { driver, }
}

///|
pub fn UpdaterHost::new_dyn(driver : &UpdaterDriver) -> UpdaterHost {
  { driver, }
}

///|
pub fn UpdaterHost::platform(self : UpdaterHost) -> InstallPlatform {
  self.driver.platform()
}

///|
pub fn UpdaterHost::is_supported(self : UpdaterHost) -> Bool {
  self.driver.is_supported()
}

///|
pub fn UpdaterHost::check(
  self : UpdaterHost,
  config : UpdaterConfig,
  manifest_bytes : Bytes,
  sig_b64 : String?,
  target_os : String,
) -> AvailableUpdate? raise UpdaterError {
  self.driver.check_update(config, manifest_bytes, sig_b64, target_os)
}

///|
pub fn UpdaterHost::install(
  self : UpdaterHost,
  root_dir : String,
  exe_path : String,
  tar_bytes : Bytes,
) -> String raise UpdaterError {
  self.driver.install_update(root_dir, exe_path, tar_bytes)
}
