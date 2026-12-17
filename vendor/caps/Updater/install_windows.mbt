///|
/// Windows install helpers: entry-by-entry directory swap moving old entries
/// (including the running `.exe`) to `.updater-old-<pid>-<name>`, full
/// rollback on error, and leftover cleanup sweep.

///|
/// Swap entries of `root` with entries of `new_dir`, descending into any
/// parent directory component containing `executable_rel`. Undoes all renames in
/// reverse order if any step fails.
pub fn windows_swap_entries(
  fs : &UpdaterFs,
  root : String,
  new_dir : String,
  executable_rel : String,
  pid : Int32,
) -> Unit raise UpdaterError {
  let renames : Array[(String, String)] = []
  errdefer {
    let mut i = renames.length() - 1
    while i >= 0 {
      let (orig_from, moved_to) = renames[i]
      fs.rename(moved_to, orig_from) catch {
        _ => ()
      }
      i = i - 1
    }
  }
  win_swap_into(fs, root, new_dir, executable_rel, pid, renames)
  for pair in renames {
    let dst = pair.1
    if path_filename(dst).has_prefix(OLD_PREFIX) {
      if fs.is_dir(dst) {
        fs.remove_dir_all(dst) catch {
          _ => ()
        }
      } else {
        fs.remove_file(dst) catch {
          _ => ()
        }
      }
    }
  }
}

///|
fn split_first_component(rel : String) -> (String, String) {
  let clean = norm_path(rel)
  if clean == "" || clean == "." {
    return ("", "")
  }
  match clean.find("/") {
    Some(idx) =>
      (
        clean.clamped_view(end=idx).to_owned(),
        clean.clamped_view(start=idx + 1).to_owned(),
      )
    None => (clean, "")
  }
}

///|
fn win_swap_into(
  fs : &UpdaterFs,
  root : String,
  new_dir : String,
  executable_rel : String,
  pid : Int32,
  renames : Array[(String, String)],
) -> Unit raise UpdaterError {
  let (first, rest) = split_first_component(executable_rel)
  let descend : String? = if first != "" &&
    rest != "" &&
    fs.is_dir(path_join(root, first)) &&
    fs.is_dir(path_join(new_dir, first)) {
    Some(first)
  } else {
    None
  }
  let do_rename = fn(src : String, dst : String) -> Unit raise UpdaterError {
    fs.rename(src, dst)
    renames.push((src, dst))
  }
  let root_entries = fs.list_dir(root)
  let new_entries = fs.list_dir(new_dir)
  for name in root_entries {
    if name.contains(OLD_PREFIX) || Some(name) == descend {
      continue
    }
    let old_path = path_join(root, "\{OLD_PREFIX}\{pid}-\{name}")
    do_rename(path_join(root, name), old_path)
  }
  for name in new_entries {
    if Some(name) == descend {
      continue
    }
    do_rename(path_join(new_dir, name), path_join(root, name))
  }
  match descend {
    Some(dir) =>
      win_swap_into(
        fs,
        path_join(root, dir),
        path_join(new_dir, dir),
        rest,
        pid,
        renames,
      )
    None => ()
  }
}
