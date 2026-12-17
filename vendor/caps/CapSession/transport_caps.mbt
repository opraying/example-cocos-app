///|
/// Per-session `origin` / `defaults` key-value storage, locks, and metadata host.
pub struct OriginCapHost {
  priv kv_driver : &KvStorageDriver
  priv get_app_id : () -> String
  priv get_cpu_count : () -> Int32
  priv subs : Map[Int32, String]
  priv mut next_sub : Int32
  priv held_locks : Map[String, Int32]
  priv inbox : Array[String]
  priv used_bytes : Ref[Int32?]
}

///|
pub fn OriginCapHost::new(
  kv_driver~ : &KvStorageDriver? = None,
  get_app_id~ : () -> String = fn() { "app" },
  get_cpu_count~ : () -> Int32 = fn() { 1 },
  quota_bytes~ : Ref[Int32?] = { val: None, },
) -> OriginCapHost {
  let resolved_kv : &KvStorageDriver = match kv_driver {
    Some(d) => d
    None => (MemoryKvStorageDriver::new() : &KvStorageDriver)
  }
  {
    kv_driver: resolved_kv,
    get_app_id,
    get_cpu_count,
    subs: Map([]),
    next_sub: 1,
    held_locks: Map([]),
    inbox: [],
    used_bytes: quota_bytes,
  }
}

///|
fn OriginCapHost::recompute_used_bytes(self : OriginCapHost) -> Int32 {
  let mut total = 0
  for ek in self.kv_keys() {
    if ek.has_prefix("defaults:") {
      continue
    }
    if self.kv_get(ek) is Some(s) {
      total += ek.length() + s.length()
    }
  }
  let clamped = if total < 0 { 0 } else { total }
  self.used_bytes.val = Some(clamped)
  clamped
}

///|
fn OriginCapHost::ensure_used_bytes(self : OriginCapHost) -> Int32 {
  match self.used_bytes.val {
    Some(n) => if n < 0 { 0 } else { n }
    None => self.recompute_used_bytes()
  }
}

///|
fn OriginCapHost::kv_get(self : OriginCapHost, k : String) -> String? {
  self.kv_driver.kv_get(k)
}

///|
fn OriginCapHost::kv_set(
  self : OriginCapHost,
  k : String,
  v : String,
) -> Result[Unit, String] {
  if k.has_prefix("defaults:") {
    self.kv_driver.kv_set(k, v)
    return Ok(())
  }
  let quota = 5 * 1024 * 1024
  let new_size = k.length() + v.length()
  if new_size > quota {
    return Err("QuotaExceededError: localStorage quota exceeded")
  }
  let mut prev_total = self.ensure_used_bytes()
  let prev_entry = match self.kv_get(k) {
    Some(old_v) => k.length() + old_v.length()
    None => 0
  }
  let mut next_total = prev_total - prev_entry + new_size
  if next_total < 0 || next_total > quota {
    prev_total = self.recompute_used_bytes()
    next_total = prev_total - prev_entry + new_size
  }
  if next_total > quota {
    return Err("QuotaExceededError: localStorage quota exceeded")
  }
  let clamped_total = if next_total < 0 { 0 } else { next_total }
  self.kv_driver.kv_set(k, v)
  self.used_bytes.val = Some(clamped_total)
  Ok(())
}

///|
fn OriginCapHost::kv_remove(self : OriginCapHost, k : String) -> Unit {
  if !k.has_prefix("defaults:") {
    if self.used_bytes.val is Some(total) {
      if self.kv_get(k) is Some(old_v) {
        let next = total - (k.length() + old_v.length())
        self.kv_driver.kv_remove(k)
        self.used_bytes.val = Some(if next < 0 { 0 } else { next })
        return
      }
    }
  }
  self.kv_driver.kv_remove(k)
}

///|
fn OriginCapHost::kv_clear_origin(self : OriginCapHost) -> Unit {
  for k in self.kv_keys() {
    if !k.has_prefix("defaults:") {
      self.kv_driver.kv_remove(k)
    }
  }
  self.used_bytes.val = Some(0)
}

///|
fn OriginCapHost::kv_keys(self : OriginCapHost) -> Array[String] {
  self.kv_driver.kv_keys()
}

///|
/// Capability contract of `origin` (session/disk KV, BroadcastChannel stubs, locks, info).
pub fn origin_cap_table() -> @CapTable.CapTable[OriginCapHost] {
  @CapTable.CapTable::new(
    "origin",
    doc="Origin-scoped key-value storage, channel subscriptions, and lock helpers.",
    [
      @CapTable.OpSpec::new("get", args=[("key", Str)], ret=Opt(Str), fn(
        h,
        args,
      ) {
        let k = @HostValue.arg_str(args, 0)
        if k.has_prefix("defaults:") {
          return Ok(Null)
        }
        match h.kv_get(k) {
          Some(v) => Ok(Str(v))
          None => Ok(Null)
        }
      }),
      @CapTable.OpSpec::new(
        "set",
        args=[("key", Str), ("value", Str)],
        ret=Void,
        fn(h, args) {
          let k = @HostValue.arg_str(args, 0)
          if k.has_prefix("defaults:") {
            return Err(
              @HostValue.HostError::bad_args("reserved key prefix: defaults:"),
            )
          }
          match h.kv_set(k, @HostValue.arg_str(args, 1)) {
            Ok(_) => Ok(Void)
            Err(e) => Err(@HostValue.HostError::internal(e))
          }
        },
      ),
      @CapTable.OpSpec::new("remove", args=[("key", Str)], ret=Void, fn(
        h,
        args,
      ) {
        let k = @HostValue.arg_str(args, 0)
        if !k.has_prefix("defaults:") {
          h.kv_remove(k)
        }
        Ok(Void)
      }),
      @CapTable.OpSpec::new("clear", ret=Void, fn(h, _args) {
        h.kv_clear_origin()
        Ok(Void)
      }),
      @CapTable.OpSpec::new("keys", ret=Str, fn(h, _args) {
        let arr : Array[Json] = []
        for k in h.kv_keys() {
          if !k.has_prefix("defaults:") {
            arr.push(Json::string(k))
          }
        }
        Ok(Str(Json::array(arr).stringify()))
      }),
      @CapTable.OpSpec::new("sub", args=[("channel", Str)], ret=Int, fn(
        h,
        args,
      ) {
        let id = h.next_sub
        h.next_sub += 1
        h.subs.set(id, @HostValue.arg_str(args, 0))
        Ok(Int(id))
      }),
      @CapTable.OpSpec::new("unsub", args=[("id", Int)], ret=Void, fn(h, args) {
        h.subs.remove(@CapTable.arg_int(args, 0))
        Ok(Void)
      }),
      @CapTable.OpSpec::new(
        "post",
        args=[
          ("name", Opt(Str)),
          ("fromSub", Opt(Int)),
          ("data", Opt(Str)),
          ("bytes", Opt(Bytes)),
        ],
        ret=Void,
        fn(_h, _args) { Ok(Void) },
      ),
      @CapTable.OpSpec::new(
        "lock",
        args=[
          ("id", Int),
          ("name", Str),
          ("mode", Opt(Str)),
          ("flags", Opt(Int)),
        ],
        ret=Str,
        fn(h, args) {
          let id = @CapTable.arg_int(args, 0)
          let name = @HostValue.arg_str(args, 1)
          h.held_locks.set(name, id)
          Ok(Str("granted"))
        },
      ),
      @CapTable.OpSpec::new("unlock", args=[("id", Int)], ret=Void, fn(
        h,
        args,
      ) {
        let id = @CapTable.arg_int(args, 0)
        let to_remove : Array[String] = []
        h.held_locks.each(fn(k, owner) { if owner == id { to_remove.push(k) } })
        for k in to_remove {
          h.held_locks.remove(k)
        }
        Ok(Void)
      }),
      @CapTable.OpSpec::new("cancel", args=[("id", Opt(Int))], ret=Bool, fn(
        _h,
        _args,
      ) {
        Ok(Bool(false))
      }),
      @CapTable.OpSpec::new("query", ret=Str, fn(_h, _args) {
        Ok(Str("{\"held\":[],\"pending\":[]}"))
      }),
      @CapTable.OpSpec::new("poll", ret=Opt(Str), fn(h, _args) {
        if h.inbox.is_empty() {
          Ok(Undef)
        } else {
          let batch = "[" + h.inbox.join(",") + "]"
          h.inbox.clear()
          Ok(Str(batch))
        }
      }),
      @CapTable.OpSpec::new("info", ret=Str, fn(h, _args) {
        let out = Json::object({
          "origin": Json::string((h.get_app_id)()),
          "cores": Json::number((h.get_cpu_count)().max(1).to_double()),
        })
        Ok(Str(out.stringify()))
      }),
      @CapTable.OpSpec::new("bytes", args=[("id", Opt(Int))], ret=Opt(Bytes), fn(
        _h,
        _args,
      ) {
        Ok(Undef)
      }),
    ],
  )
}

///|
/// Capability contract of `defaults` (UserDefaults / app preferences KV store).
pub fn defaults_cap_table() -> @CapTable.CapTable[OriginCapHost] {
  @CapTable.CapTable::new(
    "defaults",
    doc="UserDefaults-backed preference key-value store.",
    [
      @CapTable.OpSpec::new("get", args=[("key", Str)], ret=Str, fn(h, args) {
        let k = "defaults:" + @HostValue.arg_str(args, 0)
        Ok(Str(h.kv_get(k).unwrap_or("")))
      }),
      @CapTable.OpSpec::new(
        "set",
        args=[("key", Str), ("value", Str)],
        ret=Str,
        fn(h, args) {
          let k = "defaults:" + @HostValue.arg_str(args, 0)
          let v = @HostValue.arg_str(args, 1)
          h.kv_driver.kv_set(k, v)
          Ok(Str(v))
        },
      ),
      @CapTable.OpSpec::new("remove", args=[("key", Str)], ret=Str, fn(
        h,
        args,
      ) {
        h.kv_remove("defaults:" + @HostValue.arg_str(args, 0))
        Ok(Str(""))
      }),
    ],
  )
}

///|
pub fn origin_cap_mount(
  host~ : OriginCapHost,
) -> @CapMount.CapMount[OriginCapHost] {
  @CapMount.CapMount::new(
    origin_cap_table(),
    make_host=fn() { host },
    on_reload=Keep,
  )
}

///|
pub fn defaults_cap_mount(
  host~ : OriginCapHost,
) -> @CapMount.CapMount[OriginCapHost] {
  @CapMount.CapMount::new(
    defaults_cap_table(),
    make_host=fn() { host },
    on_reload=Keep,
  )
}

///|
/// Per-session `secrets` host delegating to `SecretStoreDriver` or in-memory map.
pub struct SecretsCapHost {
  priv driver : &SecretStoreDriver?
  priv mem : Map[String, String]
}

///|
pub fn SecretsCapHost::new(
  driver~ : &SecretStoreDriver? = None,
) -> SecretsCapHost {
  { driver, mem: Map([]), }
}

///|
/// Capability contract of `secrets` (OS keychain / encrypted secret store).
pub fn secrets_cap_table() -> @CapTable.CapTable[SecretsCapHost] {
  @CapTable.CapTable::new(
    "secrets",
    doc="Platform keychain / encrypted credential storage.",
    [
      @CapTable.OpSpec::new("get", args=[("key", Str)], ret=Opt(Str), fn(
        h,
        args,
      ) {
        let k = @HostValue.arg_str(args, 0)
        match h.driver {
          Some(t) =>
            match t.secret_get(k) {
              Ok(Some(v)) => Ok(Str(v))
              Ok(None) => Ok(Null)
              Err(e) => Err(@HostValue.HostError::internal(e))
            }
          None =>
            match h.mem.get(k) {
              Some(v) => Ok(Str(v))
              None => Ok(Null)
            }
        }
      }),
      @CapTable.OpSpec::new(
        "set",
        args=[("key", Str), ("value", Str)],
        ret=Bool,
        fn(h, args) {
          let k = @HostValue.arg_str(args, 0)
          let v = @HostValue.arg_str(args, 1)
          match h.driver {
            Some(t) =>
              match t.secret_set(k, v) {
                Ok(_) => Ok(Bool(true))
                Err(e) => Err(@HostValue.HostError::internal(e))
              }
            None => {
              h.mem.set(k, v)
              Ok(Bool(true))
            }
          }
        },
      ),
      @CapTable.OpSpec::new("delete", args=[("key", Str)], ret=Bool, fn(
        h,
        args,
      ) {
        let k = @HostValue.arg_str(args, 0)
        match h.driver {
          Some(t) =>
            match t.secret_delete(k) {
              Ok(b) => Ok(Bool(b))
              Err(e) => Err(@HostValue.HostError::internal(e))
            }
          None => {
            let had = h.mem.contains(k)
            h.mem.remove(k)
            Ok(Bool(had))
          }
        }
      }),
    ],
  )
}

///|
pub fn secrets_cap_mount(
  driver~ : &SecretStoreDriver? = None,
) -> @CapMount.CapMount[SecretsCapHost] {
  @CapMount.CapMount::new(
    secrets_cap_table(),
    make_host=fn() { SecretsCapHost::new(driver~) },
    on_reload=Keep,
  )
}

///|
/// Per-session `net` HTTP transport host.
pub struct NetCapHost {
  priv driver : &NetIoDriver?
}

///|
pub fn NetCapHost::new(driver~ : &NetIoDriver? = None) -> NetCapHost {
  { driver, }
}

///|
pub fn NetCapHost::has_pending(self : NetCapHost) -> Bool {
  match self.driver {
    Some(t) => t.has_pending_io()
    None => false
  }
}

///|
fn pack_transport_blobs(
  s : String,
  id_key : String,
  take_blob : (Int32) -> Bytes?,
) -> Bytes {
  let blobs : Array[Bytes] = []
  let parsed : Json? = Some(@json.parse(s)) catch { _ => None }
  match parsed {
    Some(Array(items)) =>
      for item in items {
        if item is Object(m) && m.get(id_key) is Some(Number(n, ..)) {
          if take_blob(n.to_int()) is Some(b) {
            blobs.push(b)
          }
        }
      }
    _ => ()
  }
  @packet.capability_result_pack(s, blobs)
}

///|
/// Capability contract of `net` (async HTTP requests & `HLT1` completion packets).
pub fn net_cap_table() -> @CapTable.CapTable[NetCapHost] {
  @CapTable.CapTable::new(
    "net",
    doc="Async HTTP fetch transport and HLT1 completion packet poller.",
    [
      @CapTable.OpSpec::new(
        "start",
        args=[("metaJson", Str), ("body", Opt(BytesOrStr))],
        ret=Int,
        fn(h, args) {
          let meta = @HostValue.arg_str(args, 0)
          let body = match args.get(1) {
            Some(Bytes(b)) => b
            Some(Str(s)) => @utf8.encode(s)
            _ => b""
          }
          let id = match h.driver {
            Some(t) => t.net_start(meta, body)
            None => -1
          }
          Ok(Int(id))
        },
      ),
      @CapTable.OpSpec::new("take", args=[("handle", Opt(Int))], ret=Int, fn(
        _h,
        _args,
      ) {
        Ok(Int(-1))
      }),
      @CapTable.OpSpec::new(
        "takeBuffer",
        args=[("handle", Int)],
        ret=Opt(Bytes),
        fn(h, args) {
          let id = @CapTable.arg_int(args, 0)
          match h.driver {
            Some(t) =>
              match t.net_take_buffer(id) {
                Some(b) => Ok(ExternalBytes(b))
                None => Ok(Undef)
              }
            None => Ok(Undef)
          }
        },
      ),
      @CapTable.OpSpec::new("cancel", args=[("handle", Int)], ret=Void, fn(
        h,
        args,
      ) {
        let id = @CapTable.arg_int(args, 0)
        if h.driver is Some(t) {
          t.net_cancel(id)
        }
        Ok(Void)
      }),
      @CapTable.OpSpec::new("poll", ret=Opt(Str), fn(h, _args) {
        match h.driver {
          Some(t) =>
            match t.net_poll() {
              Some(s) if s != "" && s != "[]" => Ok(Str(s))
              _ => Ok(Undef)
            }
          None => Ok(Undef)
        }
      }),
      @CapTable.OpSpec::new("pollPacket", ret=Opt(Bytes), fn(h, _args) {
        match h.driver {
          Some(t) =>
            match t.net_poll() {
              Some(s) if s != "" && s != "[]" =>
                Ok(
                  ExternalBytes(
                    pack_transport_blobs(s, "id", fn(id) {
                      t.net_take_buffer(id)
                    }),
                  ),
                )
              _ => Ok(Undef)
            }
          None => Ok(Undef)
        }
      }),
      @CapTable.OpSpec::new("lastError", ret=Str, fn(h, _args) {
        let msg = match h.driver {
          Some(t) => t.net_last_error()
          None => "unavailable: net transport is not mounted"
        }
        Ok(Str(msg))
      }),
      @CapTable.OpSpec::new("completionWake", ret=Bool, fn(h, _args) {
        Ok(Bool(h.driver is Some(_)))
      }),
    ],
  )
}

///|
pub fn net_cap_mount(
  driver~ : &NetIoDriver? = None,
) -> @CapMount.CapMount[NetCapHost] {
  @CapMount.CapMount::new(
    net_cap_table(),
    make_host=fn() { NetCapHost::new(driver~) },
    has_pending=fn(h) { h.has_pending() },
    on_reload=Keep,
  )
}

///|
/// Per-session `io` socket/WebSocket transport host.
pub struct IoCapHost {
  priv driver : &NetIoDriver?
}

///|
pub fn IoCapHost::new(driver~ : &NetIoDriver? = None) -> IoCapHost {
  { driver, }
}

///|
pub fn IoCapHost::has_pending(self : IoCapHost) -> Bool {
  match self.driver {
    Some(t) => t.has_pending_io()
    None => false
  }
}

///|
/// Capability contract of `io` (WebSocket / streaming socket I/O).
pub fn io_cap_table() -> @CapTable.CapTable[IoCapHost] {
  @CapTable.CapTable::new(
    "io",
    doc="Streaming socket/WebSocket transport with HLT1 packet polling.",
    [
      @CapTable.OpSpec::new(
        "open",
        args=[("kind", Str), ("url", Str), ("metaJson", Opt(Str))],
        ret=Int,
        fn(h, args) {
          let kind = @HostValue.arg_str(args, 0)
          let url = @HostValue.arg_str(args, 1)
          let meta = @CapTable.arg_opt_str(args, 2).unwrap_or("")
          let id = match h.driver {
            Some(t) => t.io_open(kind, url, meta)
            None => -1
          }
          Ok(Int(id))
        },
      ),
      @CapTable.OpSpec::new(
        "send",
        args=[("handle", Int), ("data", BytesOrStr)],
        ret=Void,
        fn(h, args) {
          let handle = @CapTable.arg_int(args, 0)
          if h.driver is Some(t) {
            match args.get(1) {
              Some(Bytes(b)) => t.io_send_bytes(handle, b)
              _ => t.io_send_text(handle, @HostValue.arg_str(args, 1))
            }
          }
          Ok(Void)
        },
      ),
      @CapTable.OpSpec::new(
        "close",
        args=[("handle", Int), ("code", Opt(Int)), ("reason", Opt(Str))],
        ret=Void,
        fn(h, args) {
          if h.driver is Some(t) {
            t.io_close(
              @CapTable.arg_int(args, 0),
              @CapTable.arg_int(args, 1),
              @CapTable.arg_opt_str(args, 2).unwrap_or(""),
            )
          }
          Ok(Void)
        },
      ),
      @CapTable.OpSpec::new("poll", ret=Opt(Str), fn(h, _args) {
        match h.driver {
          Some(t) =>
            match t.io_poll() {
              Some(s) if s != "" && s != "[]" => Ok(Str(s))
              _ => Ok(Undef)
            }
          None => Ok(Undef)
        }
      }),
      @CapTable.OpSpec::new("pollPacket", ret=Opt(Bytes), fn(h, _args) {
        match h.driver {
          Some(t) =>
            match t.io_poll() {
              Some(s) if s != "" && s != "[]" =>
                Ok(
                  ExternalBytes(
                    pack_transport_blobs(s, "bytesId", fn(id) { t.io_bytes(id) }),
                  ),
                )
              _ => Ok(Undef)
            }
          None => Ok(Undef)
        }
      }),
      @CapTable.OpSpec::new("consume", args=[("count", Int)], ret=Void, fn(
        h,
        args,
      ) {
        if h.driver is Some(t) {
          t.io_consume(@CapTable.arg_int(args, 0))
        }
        Ok(Void)
      }),
      @CapTable.OpSpec::new("bytes", args=[("id", Int)], ret=Opt(Bytes), fn(
        h,
        args,
      ) {
        let id = @CapTable.arg_int(args, 0)
        match h.driver {
          Some(t) =>
            match t.io_bytes(id) {
              Some(b) => Ok(ExternalBytes(b))
              None => Ok(Undef)
            }
          None => Ok(Undef)
        }
      }),
    ],
  )
}

///|
pub fn io_cap_mount(
  driver~ : &NetIoDriver? = None,
) -> @CapMount.CapMount[IoCapHost] {
  @CapMount.CapMount::new(
    io_cap_table(),
    make_host=fn() { IoCapHost::new(driver~) },
    has_pending=fn(h) { h.has_pending() },
    on_reload=Keep,
  )
}

///|
/// Per-session `files` host backing native open/save file panels and streamed slices.
pub struct FilesCapHost {
  priv driver : &FilePanelDriver?
}

///|
pub fn FilesCapHost::new(driver~ : &FilePanelDriver? = None) -> FilesCapHost {
  { driver, }
}

///|
pub fn FilesCapHost::poll_done(self : FilesCapHost) -> String? {
  match self.driver {
    Some(t) => t.file_panel_poll_done()
    None => None
  }
}

///|
pub fn FilesCapHost::has_pending(self : FilesCapHost) -> Bool {
  match self.driver {
    Some(t) => t.file_panel_has_pending()
    None => false
  }
}

///|
/// Capability contract of `files` (file panels + `filePanel` raw completion event).
pub fn files_cap_table() -> @CapTable.CapTable[FilesCapHost] {
  @CapTable.CapTable::new(
    "files",
    doc="Native open/save file panel host with streamed slice I/O.",
    [
      @CapTable.OpSpec::new("open", args=[("modeJson", Opt(Str))], ret=Str, fn(
        h,
        args,
      ) {
        let res = match h.driver {
          Some(t) =>
            t.file_panel_open(@CapTable.arg_opt_str(args, 0).unwrap_or(""))
          None => "{\"opened\":false}"
        }
        Ok(Str(res))
      }),
      @CapTable.OpSpec::new("save", args=[("modeJson", Opt(Str))], ret=Str, fn(
        h,
        args,
      ) {
        let res = match h.driver {
          Some(t) =>
            t.file_panel_save(@CapTable.arg_opt_str(args, 0).unwrap_or(""))
          None => "{\"opened\":false}"
        }
        Ok(Str(res))
      }),
      @CapTable.OpSpec::new("info", ret=Str, fn(h, _args) {
        let res = match h.driver {
          Some(t) => t.file_panel_info()
          None => "empty"
        }
        Ok(Str(res))
      }),
      @CapTable.OpSpec::new(
        "readBytes",
        args=[("index", Int), ("offset", Int53), ("length", Int)],
        ret=Bytes,
        fn(h, args) {
          let bytes = match h.driver {
            Some(t) =>
              t.file_panel_read_bytes(
                @CapTable.arg_int(args, 0),
                @CapTable.arg_int64(args, 1),
                @CapTable.arg_int(args, 2),
              )
            None => b""
          }
          Ok(ExternalBytes(bytes))
        },
      ),
      @CapTable.OpSpec::new(
        "readBytesInto",
        args=[("index", Int), ("offset", Int53), ("dest", Bytes)],
        ret=Int,
        doc="Read up to dest.length bytes from picked file `index` starting at non-negative byte `offset` into `dest`.",
        output_arg=2,
        fn(h, args) {
          let index = @CapTable.arg_int(args, 0)
          let offset = @CapTable.arg_int64(args, 1)
          if index < 0 || offset < 0L {
            return Err(
              @HostValue.HostError::bad_args(
                "files.readBytesInto: negative index or offset",
              ),
            )
          }
          match @CapTable.active_output_buffer() {
            Some(out) => {
              let cap = match (out.byte_length)() {
                Ok(n) => if n < 0 { 0 } else { n }
                Err(e) =>
                  return Err(
                    @HostValue.HostError::bad_args(
                      "files.readBytesInto: argument 3 (dest) \{e}",
                    ),
                  )
              }
              if cap == 0 {
                return Ok(Int(0))
              }
              let slice = match h.driver {
                Some(t) => t.file_panel_read_bytes(index, offset, cap)
                None => b""
              }
              match (out.write)(slice) {
                Ok(written) => Ok(Int(written))
                Err(e) =>
                  Err(
                    @HostValue.HostError::bad_args(
                      "files.readBytesInto: argument 3 (dest) \{e}",
                    ),
                  )
              }
            }
            None =>
              Err(
                @HostValue.HostError::internal(
                  "files.readBytesInto: output buffer unavailable",
                ),
              )
          }
        },
      ),
      @CapTable.OpSpec::new(
        "write",
        args=[("index", Int), ("offset", Int53), ("data", BytesOrStr)],
        ret=Int,
        doc="Write `data` to picked file `index`: `offset === 0` replaces/truncates the file; `offset > 0` patches in-place from `offset`.",
        fn(h, args) {
          let bytes = match args.get(2) {
            Some(Bytes(b)) => b
            Some(Str(s)) => @utf8.encode(s)
            _ => b""
          }
          let n = match h.driver {
            Some(t) =>
              t.file_panel_write(
                @CapTable.arg_int(args, 0),
                @CapTable.arg_int64(args, 1),
                bytes,
              )
            None => -1
          }
          Ok(Int(n))
        },
      ),
      @CapTable.OpSpec::new("release", ret=Void, fn(h, _args) {
        match h.driver {
          Some(t) => t.file_panel_release()
          None => ()
        }
        Ok(Void)
      }),
    ],
    events=[
      @CapTable.EventSpec::new(
        "filePanel",
        Str,
        raw_payload=true,
        doc="File panel completion status ('ready' | 'cancelled').",
      ),
    ],
  )
}

///|
pub fn files_cap_mount(
  driver~ : &FilePanelDriver? = None,
) -> @CapMount.CapMount[FilesCapHost] {
  @CapMount.CapMount::new(
    files_cap_table(),
    make_host=fn() { FilesCapHost::new(driver~) },
    take_events=fn(h) {
      let out : Array[@CapMount.CapEvent] = []
      while h.poll_done() is Some(status) {
        if status != "" {
          out.push({ channel: "filePanel", payload: Json::string(status), })
        }
      }
      out
    },
    destroy=fn(h) {
      match h.driver {
        Some(t) => t.file_panel_release()
        None => ()
      }
    },
    on_reload=Keep,
    has_pending=fn(h) { h.has_pending() },
    eager=true,
  )
}
