///|
/// Linux install helpers: `/proc/self/exe` `" (deleted)"` suffix normalization
/// and 2-rename atomic directory swap preserving the installed launcher path.

///|
pub fn linux_clean_exe_path(path : String) -> String {
  let suffix = " (deleted)"
  if path.has_suffix(suffix) {
    path.clamped_view(end=path.length() - suffix.length()).to_owned()
  } else {
    path
  }
}

///|
pub fn linux_swap_directory(
  fs : &UpdaterFs,
  root : String,
  new_dir : String,
  pid : Int32,
) -> Unit raise UpdaterError {
  two_rename_swap(fs, root, new_dir, root, pid)
}
