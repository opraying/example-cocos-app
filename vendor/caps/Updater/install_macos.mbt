///|
/// macOS `.app` bundle layout helpers, `CFBundleExecutable` parser, and
/// `renameatx_np(..., RENAME_SWAP)` / 2-rename atomic directory swap.

///|
pub fn macos_bundle_root_from_exe(exe_path : String) -> String? {
  let macos_dir = path_parent(exe_path)
  if path_filename(macos_dir) != "MacOS" {
    return None
  }
  let contents_dir = path_parent(macos_dir)
  if path_filename(contents_dir) != "Contents" {
    return None
  }
  let root = path_parent(contents_dir)
  if path_filename(root).has_suffix(".app") {
    Some(root)
  } else {
    None
  }
}

///|
/// Extract `CFBundleExecutable` from a bundle's XML `Contents/Info.plist`.
pub fn macos_plist_bundle_executable(plist_text : String) -> String? {
  let key = "<key>CFBundleExecutable</key>"
  let idx = match plist_text.find(key) {
    Some(i) => i + key.length()
    None => return None
  }
  let rest = plist_text
    .clamped_view(start=idx)
    .to_owned()
    .trim_start(chars=" \t\r\n")
    .to_owned()
  if !rest.has_prefix("<string>") {
    return None
  }
  let after_open = rest.clamped_view(start=8).to_owned()
  let close_idx = match after_open.find("</string>") {
    Some(i) => i
    None => return None
  }
  let name = after_open.clamped_view(end=close_idx).to_owned()
  if name == "" || name.contains("/") {
    None
  } else {
    Some(name)
  }
}

///|
pub fn macos_find_executable(
  fs : &UpdaterFs,
  new_app_dir : String,
  installed_exe_rel : String,
) -> String raise UpdaterError {
  let plist_path = path_join(new_app_dir, "Contents/Info.plist")
  let plist_opt : Bytes? = Some(fs.read_file(plist_path)) catch { _ => None }
  match plist_opt {
    Some(bytes) => {
      let text = @utf8.decode_lossy(bytes)
      match macos_plist_bundle_executable(text) {
        Some(name) => {
          let rel = "Contents/MacOS/\{name}"
          if fs.is_file(path_join(new_app_dir, rel)) {
            return rel
          }
        }
        None => ()
      }
    }
    None => ()
  }
  find_single_runnable_in_dir(fs, new_app_dir, installed_exe_rel, false)
}

///|
/// On macOS, a renamed `.app` (`Pal.app` -> `Endless.app`) takes its new name
/// beside the old one when that destination path is free.
pub fn macos_target_path(
  fs : &UpdaterFs,
  installed_root : String,
  new_app_dir : String,
) -> String {
  let new_name = path_filename(new_app_dir)
  let old_name = path_filename(installed_root)
  if new_name != "" && new_name != old_name && new_name.has_suffix(".app") {
    let candidate = path_join(path_parent(installed_root), new_name)
    if !fs.exists(candidate) {
      return candidate
    }
  }
  installed_root
}

///|
/// Atomically swap `root` with `new_dir`. When `target == root`, tries single
/// kernel `renameatx_np(..., RENAME_SWAP)` first and falls back to 2-rename
/// atomic directory swap if unsupported; when `target != root` (renamed `.app`),
/// uses 2-rename atomic directory swap.
pub fn macos_swap_directory(
  fs : &UpdaterFs,
  root : String,
  new_dir : String,
  target : String,
  pid : Int32,
) -> Unit raise UpdaterError {
  if target == root {
    let swapped = try {
      fs.atomic_swap(root, new_dir)
      true
    } catch {
      _ => false
    }
    if swapped {
      return
    }
  }
  two_rename_swap(fs, root, new_dir, target, pid)
}
