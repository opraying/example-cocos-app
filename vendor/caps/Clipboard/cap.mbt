///|
pub const MAX_CLIPBOARD_SESSION_BLOBS : Int32 = 64

///|
/// Per-session clipboard manager wrapped around a platform `ClipboardDriver`.
/// Isolates typed-MIME payload caches, bounded image/MIME transfer blobs, and
/// change counters per session while forwarding reads/writes through `ClipboardHost`.
pub struct ClipboardSession {
  priv host : ClipboardHost
  priv mut changes : Int32
  priv typed : Map[String, Bytes]
  priv blobs : Map[Int32, Bytes]
  priv blob_order : Array[Int32]
  priv mut next_blob : Int32
}

///|
pub fn ClipboardSession::new(driver : &ClipboardDriver) -> ClipboardSession {
  {
    host: ClipboardHost::new_dyn(driver),
    changes: 0,
    typed: Map([]),
    blobs: Map([]),
    blob_order: [],
    next_blob: 1,
  }
}

///|
fn ClipboardSession::stash_blob(self : ClipboardSession, b : Bytes) -> Int32 {
  while self.blobs.length() >= MAX_CLIPBOARD_SESSION_BLOBS &&
        !self.blob_order.is_empty() {
    let old_id = self.blob_order.remove(0)
    self.blobs.remove(old_id)
  }
  let id = self.next_blob
  self.next_blob += 1
  self.blobs.set(id, b)
  self.blob_order.push(id)
  id
}

///|
pub fn ClipboardSession::host(self : ClipboardSession) -> ClipboardHost {
  self.host
}

///|
pub fn ClipboardSession::change_count(self : ClipboardSession) -> Int32 {
  self.changes
}

///|
/// Drop session-local MIME/blob caches on teardown/reload without clearing the
/// OS pasteboard.
pub fn ClipboardSession::clear_blobs(self : ClipboardSession) -> Unit {
  self.typed.clear()
  self.blobs.clear()
  self.blob_order.clear()
}

///|
pub fn ClipboardSession::read_text(self : ClipboardSession) -> String {
  self.host.read_text()
}

///|
pub fn ClipboardSession::write_text(
  self : ClipboardSession,
  s : String,
) -> Unit {
  self.typed.remove("text/plain")
  self.typed.remove("text/html")
  self.host.write_text(s)
  self.changes += 1
}

///|
pub fn ClipboardSession::read_type(
  self : ClipboardSession,
  mime : String,
) -> Int32? {
  let bytes_opt : Bytes? = if mime == "text/html" {
    match self.host.read_html() {
      Some(h) => Some(@utf8.encode(h))
      None => self.typed.get(mime)
    }
  } else if mime == "text/plain" {
    let t = self.host.read_text()
    if t != "" {
      Some(@utf8.encode(t))
    } else {
      self.typed.get(mime)
    }
  } else {
    self.typed.get(mime)
  }
  match bytes_opt {
    Some(b) => Some(self.stash_blob(b))
    None => None
  }
}

///|
pub fn ClipboardSession::write_type(
  self : ClipboardSession,
  mime : String,
  bytes : Bytes,
) -> Unit {
  if mime == "text/html" {
    let h = @utf8.decode_lossy(bytes[:])
    self.host.write_item(self.host.read_text(), html=Some(h))
  } else if mime == "text/plain" {
    self.host.write_text(@utf8.decode_lossy(bytes[:]))
  }
  self.typed.set(mime, bytes)
  self.changes += 1
}

///|
pub fn ClipboardSession::take_bytes(
  self : ClipboardSession,
  id : Int32,
) -> Bytes? {
  match self.blobs.get(id) {
    Some(b) => {
      self.blobs.remove(id)
      Some(b)
    }
    None => None
  }
}

///|
pub fn ClipboardSession::has_image(self : ClipboardSession) -> Bool {
  self.host.has_image()
}

///|
pub fn ClipboardSession::get_image_meta_json(
  self : ClipboardSession,
) -> String? {
  match self.host.read_image_rgba() {
    Some(img) => {
      let id = self.stash_blob(img.rgba)
      let meta = Json::object({
        "width": Json::number(img.width.to_double()),
        "height": Json::number(img.height.to_double()),
        "id": Json::number(id.to_double()),
      })
      Some(meta.stringify())
    }
    None => None
  }
}

///|
pub fn ClipboardSession::write_rgba(
  self : ClipboardSession,
  w : Int32,
  h : Int32,
  bytes : Bytes,
) -> Bool {
  let ok = match ClipboardImageRgba::new(w, h, bytes) {
    Ok(img) => self.host.write_image_rgba(img) is Ok(_)
    Err(_) => false
  }
  if ok {
    self.changes += 1
  }
  ok
}

///|
pub fn ClipboardSession::get_files_json(self : ClipboardSession) -> String {
  let arr : Array[Json] = self.host.read_files().map(fn(p) { Json::string(p) })
  Json::array(arr).stringify()
}

///|
pub fn ClipboardSession::has_text(self : ClipboardSession) -> Bool {
  self.host.has_text()
}

///|
pub fn ClipboardSession::has_html(self : ClipboardSession) -> Bool {
  self.host.has_html() || self.typed.contains("text/html")
}

///|
pub fn ClipboardSession::has_files(self : ClipboardSession) -> Bool {
  self.host.has_files()
}

///|
pub fn ClipboardSession::write_files_json(
  self : ClipboardSession,
  raw : String,
) -> Int32 {
  let paths : Array[String] = []
  let parsed : Json? = Some(@json.parse(raw)) catch { _ => None }
  match parsed {
    Some(Array(items)) =>
      for item in items {
        match item {
          String(p) if p != "" => paths.push(p)
          _ => ()
        }
      }
    _ => ()
  }
  self.host.write_files(paths)
  self.changes += 1
  paths.length()
}

///|
pub fn ClipboardSession::clear(self : ClipboardSession) -> Unit {
  self.host.write_text("")
  self.host.write_files([])
  self.typed.clear()
  self.blobs.clear()
  self.changes += 1
}

///|
/// Capability contract of `clipboard`. Drives argument checking, ordinal dispatch,
/// TypeScript declarations, and guest facades.
pub fn clipboard_cap_table() -> @cap_table.CapTable[ClipboardSession] {
  @cap_table.CapTable::new(
    "clipboard",
    doc="System clipboard text, typed payloads, RGBA images, and file paths.",
    [
      @cap_table.OpSpec::new("read", ret=Str, fn(s, _args) {
        Ok(Str(s.read_text()))
      }),
      @cap_table.OpSpec::new("write", args=[("text", Str)], ret=Void, fn(
        s,
        args,
      ) {
        s.write_text(@HostValue.arg_str(args, 0))
        Ok(Void)
      }),
      @cap_table.OpSpec::new("readType", args=[("mime", Str)], ret=Opt(Int), fn(
        s,
        args,
      ) {
        match s.read_type(@HostValue.arg_str(args, 0)) {
          Some(id) => Ok(Int(id))
          None => Ok(Undef)
        }
      }),
      @cap_table.OpSpec::new(
        "writeType",
        args=[("mime", Str), ("data", Bytes)],
        ret=Void,
        fn(s, args) {
          let bytes = match args.get(1) {
            Some(Bytes(b)) => b
            _ => b""
          }
          s.write_type(@HostValue.arg_str(args, 0), bytes)
          Ok(Void)
        },
      ),
      @cap_table.OpSpec::new("bytes", args=[("id", Int)], ret=Opt(Bytes), fn(
        s,
        args,
      ) {
        match s.take_bytes(@cap_table.arg_int(args, 0)) {
          Some(b) => Ok(ExternalBytes(b))
          None => Ok(Undef)
        }
      }),
      @cap_table.OpSpec::new("hasImage", ret=Bool, fn(s, _args) {
        Ok(Bool(s.has_image()))
      }),
      @cap_table.OpSpec::new("getImage", ret=Opt(Str), fn(s, _args) {
        match s.get_image_meta_json() {
          Some(meta) => Ok(Str(meta))
          None => Ok(Undef)
        }
      }),
      @cap_table.OpSpec::new(
        "writeRgba",
        args=[("width", Int), ("height", Int), ("rgba", Bytes)],
        ret=Bool,
        fn(s, args) {
          let bytes = match args.get(2) {
            Some(Bytes(b)) => b
            _ => b""
          }
          Ok(
            Bool(
              s.write_rgba(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                bytes,
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new("getFiles", ret=Str, fn(s, _args) {
        Ok(Str(s.get_files_json()))
      }),
      @cap_table.OpSpec::new("changeCount", ret=Int, fn(s, _args) {
        Ok(Int(s.change_count()))
      }),
      @cap_table.OpSpec::new("hasText", ret=Bool, fn(s, _args) {
        Ok(Bool(s.has_text()))
      }),
      @cap_table.OpSpec::new("hasHtml", ret=Bool, fn(s, _args) {
        Ok(Bool(s.has_html()))
      }),
      @cap_table.OpSpec::new("hasFiles", ret=Bool, fn(s, _args) {
        Ok(Bool(s.has_files()))
      }),
      @cap_table.OpSpec::new("writeFiles", args=[("pathsJson", Str)], ret=Int, fn(
        s,
        args,
      ) {
        Ok(Int(s.write_files_json(@HostValue.arg_str(args, 0))))
      }),
      @cap_table.OpSpec::new("clear", ret=Void, fn(s, _args) {
        s.clear()
        Ok(Void)
      }),
    ],
  )
}

///|
/// Package the `clipboard` capability for `CapSession::mount` or Hermes
/// `extension_of`. Defaults to `MemoryClipboardDriver` when `driver` is `None`.
pub fn clipboard_cap_mount(
  driver~ : &ClipboardDriver? = None,
) -> @cap_mount.CapMount[ClipboardSession] {
  @cap_mount.CapMount::new(
    clipboard_cap_table(),
    make_host=fn() {
      let drv : &ClipboardDriver = match driver {
        Some(d) => d
        None => MemoryClipboardDriver::new()
      }
      ClipboardSession::new(drv)
    },
    reload_host=Some(fn(s) { s.clear_blobs() }),
    destroy=fn(s) { s.clear_blobs() },
  )
}
