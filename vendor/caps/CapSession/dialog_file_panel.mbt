///|
fn panel_split_file_name(path : String) -> String {
  match path.rev_find("/") {
    Some(i) =>
      if i + 1 < path.length() {
        path[i + 1:].to_owned()
      } else {
        path
      }
    None =>
      match path.rev_find("\\") {
        Some(i) =>
          if i + 1 < path.length() {
            path[i + 1:].to_owned()
          } else {
            path
          }
        None => path
      }
  }
}

///|
fn parse_mode_filters(obj : Map[String, Json]) -> Array[@DesktopIo.FileFilter] {
  let out : Array[@DesktopIo.FileFilter] = []
  match obj.get("filters") {
    Some(Array(items)) =>
      for item in items {
        if item is Object(fm) {
          let name = match fm.get("name") {
            Some(String(s)) if s != "" => s
            _ => continue
          }
          let exts : Array[String] = []
          if fm.get("extensions") is Some(Array(arr)) {
            for ext in arr {
              if ext is String(e) && e != "" {
                exts.push(e)
              }
            }
          }
          if !exts.is_empty() {
            out.push({ name, extensions: exts, })
          }
        }
      }
    _ => ()
  }
  out
}

///|
fn parse_open_spec(mode_json : String) -> @DesktopIo.OpenFileDialogSpec {
  let mut title = "Open"
  let mut default_path : String? = None
  let mut button_label : String? = None
  let mut multiple = false
  let mut can_choose_files = true
  let mut can_choose_directories = false
  let mut filters : Array[@DesktopIo.FileFilter] = []
  if mode_json != "" {
    let parsed : Result[Json, _] = Ok(@json.parse(mode_json)) catch {
      e => Err(e)
    }
    if parsed is Ok(Object(m)) {
      if m.get("title") is Some(String(s)) && s != "" {
        title = s
      }
      if m.get("defaultPath") is Some(String(s)) && s != "" {
        default_path = Some(s)
      }
      if m.get("buttonLabel") is Some(String(s)) && s != "" {
        button_label = Some(s)
      }
      if m.get("multiple") is Some(True) {
        multiple = true
      }
      if m.get("files") is Some(False) {
        can_choose_files = false
      }
      if m.get("directories") is Some(True) {
        can_choose_directories = true
      }
      if !can_choose_files && !can_choose_directories {
        can_choose_files = true
      }
      filters = parse_mode_filters(m)
    }
  }
  {
    title,
    default_path,
    button_label,
    filters,
    multi_select: multiple,
    can_choose_directories,
    can_choose_files,
  }
}

///|
fn parse_save_spec(mode_json : String) -> @DesktopIo.SaveFileDialogSpec {
  let mut title = "Save"
  let mut default_path : String? = None
  let mut default_name : String? = None
  let mut button_label : String? = None
  let mut filters : Array[@DesktopIo.FileFilter] = []
  if mode_json != "" {
    let parsed : Result[Json, _] = Ok(@json.parse(mode_json)) catch {
      e => Err(e)
    }
    if parsed is Ok(Object(m)) {
      if m.get("title") is Some(String(s)) && s != "" {
        title = s
      }
      if m.get("defaultPath") is Some(String(s)) && s != "" {
        default_path = Some(s)
      }
      if m.get("defaultName") is Some(String(s)) && s != "" {
        default_name = Some(s)
      }
      if m.get("buttonLabel") is Some(String(s)) && s != "" {
        button_label = Some(s)
      }
      filters = parse_mode_filters(m)
    }
  }
  { title, default_path, default_name, button_label, filters, }
}

///|
fn disk_picked_file(
  ops : @Fs.FsDiskOps,
  path : String,
) -> @DesktopIo.PickedFile {
  let name = panel_split_file_name(path)
  {
    name,
    path: Some(path),
    size: fn() {
      match (ops.stat)(path) {
        Some((_, sz, _)) => sz.max(0L)
        None => 0L
      }
    },
    mime: None,
    is_dir: match (ops.stat)(path) {
      Some((d, _, _)) => d
      None => false
    },
    read_bytes: fn(offset, max) {
      if offset < 0L || max < 0 {
        return Err(
          @DesktopIo.DesktopIoError::InvalidSpec(
            "PickedFile::read_bytes: negative offset or length",
          ),
        )
      }
      if max == 0 {
        return Ok(b"")
      }
      if ops.read_at is Some(read_at_fn) {
        return match read_at_fn(path, offset, max) {
          Ok((raw, _)) =>
            Ok(if raw.length() > max { raw[:max].to_owned() } else { raw })
          Err(e) => Err(@DesktopIo.DesktopIoError::DriverError(e))
        }
      }
      match (ops.read_all)(path) {
        Ok(full) => {
          let len = full.length().to_int64()
          if offset >= len {
            return Ok(b"")
          }
          let start = offset.to_int()
          let avail = full.length() - start
          let take = if max < avail { max } else { avail }
          Ok(full[start:start + take].to_owned())
        }
        Err(e) => Err(@DesktopIo.DesktopIoError::DriverError(e))
      }
    },
    write_bytes: fn(offset, data) {
      if offset < 0L {
        return Err(
          @DesktopIo.DesktopIoError::InvalidSpec(
            "PickedFile::write_bytes: negative offset",
          ),
        )
      }
      if offset == 0L {
        return match (ops.write_all)(path, data) {
          Ok(_) => Ok(data.length())
          Err(e) => Err(@DesktopIo.DesktopIoError::DriverError(e))
        }
      }
      let prev = match (ops.read_all)(path) {
        Ok(b) => b
        Err(_) => b""
      }
      let max_bytes = 64 * 1024 * 1024
      if offset > max_bytes.to_int64() {
        return Err(
          @DesktopIo.DesktopIoError::InvalidSpec(
            "PickedFile::write_bytes: offset exceeds 64 MiB limit",
          ),
        )
      }
      let start = offset.to_int()
      if data.length() > max_bytes - start {
        return Err(
          @DesktopIo.DesktopIoError::InvalidSpec(
            "PickedFile::write_bytes: write exceeds 64 MiB limit",
          ),
        )
      }
      let needed = (start + data.length()).max(prev.length())
      let buf = Array::make(needed, b'\x00')
      for i = 0; i < prev.length(); i = i + 1 {
        buf[i] = prev[i]
      }
      for i = 0; i < data.length(); i = i + 1 {
        buf[start + i] = data[i]
      }
      let merged = Bytes::from_array(buf[:])
      match (ops.write_all)(path, merged) {
        Ok(_) => Ok(data.length())
        Err(e) => Err(@DesktopIo.DesktopIoError::DriverError(e))
      }
    },
  }
}

///|
/// Unified `FilePanelDriver` backed by `@DesktopIo.DialogDriver::show_dialog_async`
/// and `@DesktopIo.PickedFile` (replaces platform-specific open/save panel glue).
pub struct DialogBackedFilePanel {
  priv driver : &@DesktopIo.DialogDriver
  priv disk : @Fs.FsDiskOps?
  priv open_picked : ((String, Bool) -> Result[@DesktopIo.PickedFile, String])?
  priv wake : () -> Unit
  priv mut status : String
  priv mut picked : Array[@DesktopIo.PickedFile]
  priv done_queue : Array[String]
}

///|
pub fn DialogBackedFilePanel::new(
  driver : &@DesktopIo.DialogDriver,
  disk? : @Fs.FsDiskOps,
  open_picked? : (String, Bool) -> Result[@DesktopIo.PickedFile, String],
  wake~ : () -> Unit = fn() { () },
) -> DialogBackedFilePanel {
  {
    driver,
    disk,
    open_picked,
    wake,
    status: "empty",
    picked: [],
    done_queue: [],
  }
}

///|
fn DialogBackedFilePanel::resolve_picked(
  self : DialogBackedFilePanel,
  path : String,
  save_mode : Bool,
) -> @DesktopIo.PickedFile? {
  match self.open_picked {
    Some(f) =>
      match f(path, save_mode) {
        Ok(pf) => Some(pf)
        Err(_) => None
      }
    None =>
      match self.disk {
        Some(ops) => Some(disk_picked_file(ops, path))
        None =>
          Some(
            @DesktopIo.PickedFile::from_bytes(
              name=panel_split_file_name(path),
              path~,
              b"",
            ),
          )
      }
  }
}

///|
fn DialogBackedFilePanel::settle_dialog_result(
  self : DialogBackedFilePanel,
  res : Result[@DesktopIo.DialogResult, @DesktopIo.DesktopIoError],
  save_mode : Bool,
) -> Unit {
  let next_picked : Array[@DesktopIo.PickedFile] = []
  match res {
    Ok(Paths(paths)) =>
      for p in paths {
        if self.resolve_picked(p, save_mode) is Some(pf) {
          next_picked.push(pf)
        }
      }
    Ok(SavedPath(Some(p))) if p != "" =>
      if self.resolve_picked(p, true) is Some(pf) {
        next_picked.push(pf)
      }
    _ => ()
  }
  if next_picked.is_empty() {
    self.picked = []
    self.status = "cancelled"
    self.done_queue.push("cancelled")
  } else {
    self.picked = next_picked
    self.status = "ready"
    self.done_queue.push("ready")
  }
  (self.wake)()
}

///|
pub extend DialogBackedFilePanel with FilePanelDriver::{
  file_panel_open,
  file_panel_save,
  file_panel_info,
  file_panel_read_bytes,
  file_panel_write,
  file_panel_poll_done,
  file_panel_release,
  file_panel_has_pending,
}

///|
pub impl FilePanelDriver for DialogBackedFilePanel with fn file_panel_open(
  self,
  mode_json,
) {
  self.picked = []
  self.status = "pending"
  let spec = @DesktopIo.DialogSpec::OpenFile(parse_open_spec(mode_json))
  @DesktopIo.validate_dialog_spec(spec) catch {
    _ => {
      self.status = "cancelled"
      self.done_queue.push("cancelled")
      (self.wake)()
      return "{\"opened\":false}"
    }
  }
  self.driver.show_dialog_async(spec, fn(res) {
    self.settle_dialog_result(res, false)
  })
  "{\"opened\":true}"
}

///|
pub impl FilePanelDriver for DialogBackedFilePanel with fn file_panel_save(
  self,
  mode_json,
) {
  self.picked = []
  self.status = "pending"
  let spec = @DesktopIo.DialogSpec::SaveFile(parse_save_spec(mode_json))
  @DesktopIo.validate_dialog_spec(spec) catch {
    _ => {
      self.status = "cancelled"
      self.done_queue.push("cancelled")
      (self.wake)()
      return "{\"opened\":false}"
    }
  }
  self.driver.show_dialog_async(spec, fn(res) {
    self.settle_dialog_result(res, true)
  })
  "{\"opened\":true}"
}

///|
pub impl FilePanelDriver for DialogBackedFilePanel with fn file_panel_info(self) {
  if self.status != "ready" {
    return self.status
  }
  let items : Array[Json] = []
  for pf in self.picked {
    let m : Map[String, Json] = Map([])
    m["name"] = Json::string(pf.name)
    m["path"] = match pf.path {
      Some(p) => Json::string(p)
      None => Json::null()
    }
    m["size"] = Json::number((pf.size)().to_double())
    m["directory"] = Json::boolean(pf.is_dir)
    m["downloading"] = Json::boolean(false)
    items.push(Json::object(m))
  }
  Json::object({ "items": Json::array(items) }).stringify()
}

///|
pub impl FilePanelDriver for DialogBackedFilePanel with fn file_panel_read_bytes(
  self,
  index,
  offset,
  length,
) {
  if index < 0 || index >= self.picked.length() || offset < 0L || length <= 0 {
    return b""
  }
  match (self.picked[index].read_bytes)(offset, length) {
    Ok(b) => b
    Err(_) => b""
  }
}

///|
/// Write `data` to picked file `index` at byte `offset`:
/// - `offset == 0L` replaces/truncates the file with `data`;
/// - `offset > 0L` patches/overwrites in-place starting at `offset` (zero-padding gaps if needed).
pub impl FilePanelDriver for DialogBackedFilePanel with fn file_panel_write(
  self,
  index,
  offset,
  data,
) {
  if index < 0 || index >= self.picked.length() || offset < 0L {
    return -1
  }
  match (self.picked[index].write_bytes)(offset, data) {
    Ok(n) => n
    Err(_) => -1
  }
}

///|
pub impl FilePanelDriver for DialogBackedFilePanel with fn file_panel_poll_done(
  self,
) {
  if self.done_queue.is_empty() {
    None
  } else {
    Some(self.done_queue.remove(0))
  }
}

///|
pub impl FilePanelDriver for DialogBackedFilePanel with fn file_panel_release(
  self,
) {
  self.picked = []
  self.status = "empty"
  self.done_queue.clear()
}

///|
pub impl FilePanelDriver for DialogBackedFilePanel with fn file_panel_has_pending(
  self,
) {
  !self.done_queue.is_empty()
}
