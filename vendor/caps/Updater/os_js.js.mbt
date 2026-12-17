///|
/// JS-target fallback helpers for `opraying/caps/Updater` (`supported_targets = "native+js"`).

///|
pub fn default_platform() -> InstallPlatform {
  Linux
}

///|
pub fn current_pid() -> Int32 {
  1
}

///|
pub fn default_updater_fs() -> &UpdaterFs {
  MemoryUpdaterFs::new()
}
