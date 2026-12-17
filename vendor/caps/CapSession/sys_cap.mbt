///|
/// Shared host backing `sys`, `locale`, and `device` capability namespaces
/// from `AppSysInfo` and `SessionScope`.
pub struct SysCapHost {
  priv sys_info : () -> AppSysInfo
  priv env_var : (String) -> String?
  priv monotonic_nanos : () -> Int64
  priv started_ns : Int64
  priv get_app_id : () -> String
  priv sha256 : (Bytes) -> Bytes
}

///|
pub fn SysCapHost::new(
  sys_info~ : () -> AppSysInfo,
  env_var~ : (String) -> String?,
  monotonic_nanos~ : () -> Int64,
  get_app_id~ : () -> String,
  sha256~ : ((Bytes) -> Bytes)? = None,
) -> SysCapHost {
  let started_ns = monotonic_nanos()
  let sha256_impl = match sha256 {
    Some(f) => f
    None => @Crypto.sha256_bytes
  }
  {
    sys_info,
    env_var,
    monotonic_nanos,
    started_ns,
    get_app_id,
    sha256: sha256_impl,
  }
}

///|
pub fn SysCapHost::facts_json(self : SysCapHost) -> String {
  let i = (self.sys_info)()
  let uptime = (((self.monotonic_nanos)() - self.started_ns).to_double() /
  1_000_000_000.0).max(0.0)
  let env_obj : Map[String, Json] = Map([])
  for
    k in [
      "CAPS_CAPS_PROBE", "CAPS_CAPS_PROBE_URL", "CAPS_MOCK_FILE_PANEL_PATH", "NODE_ENV",
    ] {
    match (self.env_var)(k) {
      Some(v) => env_obj[k] = Json::string(v)
      None => ()
    }
  }
  let cpu : Json = {
    "model": "",
    "speed": 0,
    "times": { "user": 0, "nice": 0, "sys": 0, "idle": 0, "irq": 0 },
  }
  let facts : Json = {
    "cwd": "/",
    "env": Json::object(env_obj),
    "platform": if i.platform == "macos" || i.platform == "ios" {
      "darwin"
    } else {
      Json::string(i.platform)
    },
    "arch": Json::string(i.arch),
    "homedir": "/",
    "tmpdir": "/tmp",
    "hostname": Json::string(i.hostname),
    "locale": Json::string(i.locale),
    "osVersion": Json::string(i.os_version),
    "cpus": Json::array(Array::make(i.cpu_count.max(1), cpu)),
    "pid": 1,
    "uptime": Json::number(uptime),
    "argv": [],
  }
  facts.stringify()
}

///|
pub fn SysCapHost::locale_json(self : SysCapHost) -> String {
  let loc = (self.sys_info)().locale
  let out : Json = {
    "language": Json::string(loc),
    "languages": [Json::string(loc)],
  }
  out.stringify()
}

///|
pub fn SysCapHost::device_identity_json(self : SysCapHost) -> String {
  let i = (self.sys_info)()
  let app_id = (self.get_app_id)()
  let fingerprint = @Crypto.bytes_to_hex(
    (self.sha256)(@utf8.encode("\{app_id}\n\n\{i.platform}")),
  )
  let out : Json = {
    "deviceId": Json::string(fingerprint[:16].to_owned()),
    "fingerprint": Json::string(fingerprint),
    "hostname": Json::string(i.hostname),
    "modelIdentifier": Json::string(i.platform),
  }
  out.stringify()
}

///|
/// Capability contract of `sys` (system metadata, monotonic clock, environment variables).
pub fn sys_cap_table() -> @CapTable.CapTable[SysCapHost] {
  @CapTable.CapTable::new(
    "sys",
    doc="Platform system facts, clock, and environment variable accessors.",
    [
      @CapTable.OpSpec::new("facts", ret=Str, fn(h, _args) {
        Ok(Str(h.facts_json()))
      }),
      @CapTable.OpSpec::new("lookup", args=[("host", Opt(Str))], ret=Str, fn(
        _h,
        _args,
      ) {
        Ok(Str("{\"addresses\":[]}"))
      }),
      @CapTable.OpSpec::new("os", ret=Str, fn(h, _args) {
        Ok(Str((h.sys_info)().platform))
      }),
      @CapTable.OpSpec::new("platform", ret=Str, fn(h, _args) {
        Ok(Str((h.sys_info)().platform))
      }),
      @CapTable.OpSpec::new("monotonicNanos", ret=Num, fn(h, _args) {
        Ok(Number((h.monotonic_nanos)().to_double()))
      }),
      @CapTable.OpSpec::new("locale", ret=Str, fn(h, _args) {
        Ok(Str((h.sys_info)().locale))
      }),
      @CapTable.OpSpec::new("hostname", ret=Str, fn(h, _args) {
        Ok(Str((h.sys_info)().hostname))
      }),
      @CapTable.OpSpec::new("osVersion", ret=Str, fn(h, _args) {
        Ok(Str((h.sys_info)().os_version))
      }),
      @CapTable.OpSpec::new("arch", ret=Str, fn(h, _args) {
        Ok(Str((h.sys_info)().arch))
      }),
      @CapTable.OpSpec::new("env", args=[("key", Opt(Str))], ret=Opt(Str), fn(
        h,
        args,
      ) {
        match @CapTable.arg_opt_str(args, 0) {
          Some(k) if k != "" =>
            match (h.env_var)(k) {
              Some(v) => Ok(Str(v))
              None => Ok(Undef)
            }
          _ => Ok(Undef)
        }
      }),
    ],
  )
}

///|
/// Capability contract of `locale` (`get()` language preferences JSON).
pub fn locale_cap_table() -> @CapTable.CapTable[SysCapHost] {
  @CapTable.CapTable::new(
    "locale",
    doc="Active OS locale and language preference tags.",
    [
      @CapTable.OpSpec::new("get", ret=Str, fn(h, _args) {
        Ok(Str(h.locale_json()))
      }),
    ],
  )
}

///|
/// Capability contract of `device` (`identity()` stable session device fingerprint JSON).
pub fn device_cap_table() -> @CapTable.CapTable[SysCapHost] {
  @CapTable.CapTable::new(
    "device",
    doc="Deterministic device identity fingerprint derived from app_id and platform.",
    [
      @CapTable.OpSpec::new("identity", ret=Str, fn(h, _args) {
        Ok(Str(h.device_identity_json()))
      }),
    ],
  )
}

///|
/// Package the `sys` capability for `CapSession::mount` or Hermes `extension_of`.
pub fn sys_cap_mount(
  sys_info~ : () -> AppSysInfo,
  env_var~ : (String) -> String?,
  monotonic_nanos~ : () -> Int64,
  get_app_id~ : () -> String = fn() { "app" },
  sha256~ : ((Bytes) -> Bytes)? = None,
) -> @CapMount.CapMount[SysCapHost] {
  @CapMount.CapMount::new(
    sys_cap_table(),
    make_host=fn() {
      SysCapHost::new(
        sys_info~,
        env_var~,
        monotonic_nanos~,
        get_app_id~,
        sha256~,
      )
    },
    on_reload=Keep,
  )
}

///|
/// Package the `locale` capability for `CapSession::mount` or Hermes `extension_of`.
pub fn locale_cap_mount(
  sys_info~ : () -> AppSysInfo,
  env_var~ : (String) -> String? = fn(_) { None },
  monotonic_nanos~ : () -> Int64 = fn() { 0L },
  get_app_id~ : () -> String = fn() { "app" },
  sha256~ : ((Bytes) -> Bytes)? = None,
) -> @CapMount.CapMount[SysCapHost] {
  @CapMount.CapMount::new(
    locale_cap_table(),
    make_host=fn() {
      SysCapHost::new(
        sys_info~,
        env_var~,
        monotonic_nanos~,
        get_app_id~,
        sha256~,
      )
    },
    on_reload=Keep,
  )
}

///|
/// Package the `device` capability for `CapSession::mount` or Hermes `extension_of`.
pub fn device_cap_mount(
  sys_info~ : () -> AppSysInfo,
  env_var~ : (String) -> String? = fn(_) { None },
  monotonic_nanos~ : () -> Int64 = fn() { 0L },
  get_app_id~ : () -> String = fn() { "app" },
  sha256~ : ((Bytes) -> Bytes)? = None,
) -> @CapMount.CapMount[SysCapHost] {
  @CapMount.CapMount::new(
    device_cap_table(),
    make_host=fn() {
      SysCapHost::new(
        sys_info~,
        env_var~,
        monotonic_nanos~,
        get_app_id~,
        sha256~,
      )
    },
    on_reload=Keep,
  )
}
