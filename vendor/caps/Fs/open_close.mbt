///|
/// File-descriptor `open` / `close` ops for `SessionFsHost` (`__host.fs`).

///|
pub fn SessionFsHost::open_fd(
  self : SessionFsHost,
  raw_path : String,
  flags : String,
) -> Int32 {
  let rel = match self.normalize_path(raw_path) {
    Ok(r) => r
    Err(e) => {
      self.last_error = e
      return -1
    }
  }
  let f = if flags == "" { "r" } else { flags }
  if f == "r" || f == "r+" {
    let st = self.stat_json(raw_path)
    if st.contains("\"error\":") || st.contains("\"isDir\":true") {
      self.last_error = "ENOENT"
      return -1
    }
  } else if f == "w" || f == "w+" {
    if self.write(raw_path, b"", 0) != 0 {
      return -1
    }
  } else if f == "a" || f == "a+" {
    let st = self.stat_json(raw_path)
    if st.contains("\"error\":") {
      if self.write(raw_path, b"", 0) != 0 {
        return -1
      }
    }
  } else {
    self.last_error = "invalid open flags"
    return -1
  }
  let fd = self.next_fd
  self.next_fd = fd + 1
  self.open_fds.set(fd, (rel, f))
  fd
}

///|
pub fn SessionFsHost::close_fd(self : SessionFsHost, fd : Int32) -> Int32 {
  if self.open_fds.contains(fd) {
    self.open_fds.remove(fd)
    0
  } else {
    self.last_error = "bad file descriptor"
    -1
  }
}
