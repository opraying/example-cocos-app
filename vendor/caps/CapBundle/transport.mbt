///|
pub using @CapSession {
  type AppSysInfo,
  trait KvStorageDriver,
  trait SecretStoreDriver,
  trait NetIoDriver,
  trait FilePanelDriver,
  type MemoryKvStorageDriver,
  type MemorySecretStoreDriver,
  type DialogBackedFilePanel,
}

///|
/// Build a standard `CoreCapHooks` from fine-grained driver traits (`kv`,
/// `secrets`, `net_io`, optional `file_panel`, and `clipboard`).
pub fn CoreCapHooks::from_drivers(
  kv~ : &KvStorageDriver,
  secrets~ : &SecretStoreDriver,
  net_io~ : &NetIoDriver,
  file_panel? : &FilePanelDriver,
  clipboard~ : &@caps_clipboard.ClipboardDriver,
  sys_info~ : () -> AppSysInfo,
  dirty_ref~ : Ref[Bool] = { val: false, },
  wake_fn~ : () -> Unit = fn() { () },
  kv_quota_bytes~ : Ref[Int32?] = { val: None, },
) -> CoreCapHooks {
  let pending_net : Map[Int32, (Result[(Int32, Bytes), String]) -> Unit] = Map([])
  let pending_file_cb : Ref[((String?) -> Unit)?] = { val: None, }
  {
    clipboard_read: fn() { clipboard.read_text() },
    clipboard_write: fn(s) { clipboard.write_text(s) },
    kv_get: fn(k) { kv.kv_get(k) },
    kv_set: fn(k, v) {
      kv.kv_set(k, v)
      if !k.has_prefix("defaults:") {
        kv_quota_bytes.val = None
      }
    },
    kv_remove: fn(k) {
      kv.kv_remove(k)
      if !k.has_prefix("defaults:") {
        kv_quota_bytes.val = None
      }
    },
    secret_get: fn(k) {
      match secrets.secret_get(k) {
        Ok(v) => v
        Err(_) => None
      }
    },
    secret_set: fn(k, v) { secrets.secret_set(k, v) is Ok(_) },
    secret_delete: fn(k) {
      match secrets.secret_delete(k) {
        Ok(b) => b
        Err(_) => false
      }
    },
    sys_info,
    http_request: fn(url, meth, hdrs, body, cb) {
      let meta = encode_net_meta_json(url, meth, hdrs)
      let h = net_io.net_start(meta, body)
      if h < 0 {
        cb(Err(net_io.net_last_error()))
      } else {
        pending_net.set(h, cb)
        dirty_ref.val = true
        wake_fn()
      }
    },
    pick_open_file: match file_panel {
      Some(fp) =>
        fn(cb) {
          pending_file_cb.val = Some(cb)
          ignore(fp.file_panel_open("{\"files\":true,\"multiple\":false}"))
        }
      None => fn(cb) { cb(None) }
    },
    pick_save_file: match file_panel {
      Some(fp) =>
        fn(def_name, cb) {
          pending_file_cb.val = Some(cb)
          let spec = Json::object({ "defaultName": Json::string(def_name) }).stringify()
          ignore(fp.file_panel_save(spec))
        }
      None => fn(_d, cb) { cb(None) }
    },
    poll_tasks: fn() {
      // `dirty_ref` means "something settled since the last poll"; this poll
      // consumes it, and completions below set it again for one more frame.
      dirty_ref.val = false
      settle_cap_net_poll(
        net_io.net_poll(),
        fn(h) { net_io.net_take_buffer(h) },
        pending_net,
        fn() { dirty_ref.val = true },
      )
      match (file_panel, pending_file_cb.val) {
        (Some(fp), Some(cb)) =>
          match fp.file_panel_poll_done() {
            Some(st) => {
              pending_file_cb.val = None
              if st == "cancelled" {
                cb(None)
              } else {
                cb(parse_first_picked_file(fp.file_panel_info()))
              }
              dirty_ref.val = true
            }
            None => ()
          }
        _ => ()
      }
    },
    has_pending: fn() {
      let fp_pending = match file_panel {
        Some(fp) => fp.file_panel_has_pending()
        None => false
      }
      net_io.has_pending_io() ||
      pending_net.length() > 0 ||
      pending_file_cb.val is Some(_) ||
      fp_pending ||
      dirty_ref.val
    },
    env_var: fn(name) { @env.get_env_var(name) },
    sandbox_backend: fn(root_dir) {
      if root_dir == "" || root_dir == ":memory:" {
        @sandbox.mem_fs_backend()
      } else {
        @sandbox.native_jailed_fs_backend(root_dir)
      }
    },
    wake_fn,
    kv_quota_bytes,
  }
}

///|
/// Shared structured parser for `net.start(metaJson, body)` request metadata.
/// Replaces 5 duplicated per-platform `*_parse_net_meta` helpers.
pub fn parse_net_meta_json(
  meta_json : String,
) -> (String, String, Array[(String, String)], Int32) {
  let parsed : Result[Json, _] = Ok(@json.parse(meta_json)) catch {
    e => Err(e)
  }
  match parsed {
    Ok(Object(m)) => {
      let url = match m.get("url") {
        Some(String(u)) => u
        _ => meta_json
      }
      let meth = match m.get("method") {
        Some(String(s)) if s != "" => s
        _ => "GET"
      }
      let timeout_ms = match m.get("timeoutMs") {
        Some(Number(n, ..)) => n.to_int().max(100)
        _ => 30000
      }
      let hdrs : Array[(String, String)] = []
      match m.get("headers") {
        Some(Object(hm)) =>
          hm.each(fn(k, v) {
            match v {
              String(sv) => hdrs.push((k, sv))
              _ => ()
            }
          })
        _ => ()
      }
      (url, meth, hdrs, timeout_ms)
    }
    _ => (meta_json, "GET", [], 30000)
  }
}

///|
/// Shared structured JSON string literal encoder (replaces per-platform
/// hand-rolled `*_json_str` string-builder helpers).
pub fn encode_json_string(s : String) -> String {
  Json::string(s).stringify()
}

///|
/// Shared structured JSON encoder for HTTP response headers (lowercased keys).
/// Replaces 5 duplicated per-platform `*_headers_to_json` / `*_json_str` helpers.
pub fn encode_headers_json(hdrs : Array[(String, String)]) -> String {
  let m : Map[String, Json] = Map([])
  for pair in hdrs {
    m.set(pair.0.to_lower(), Json::string(pair.1))
  }
  Json::object(m).stringify()
}
