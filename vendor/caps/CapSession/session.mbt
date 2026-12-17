///|
/// Built-in typed slot for the per-session tray manager.
pub let tray_slot : @CapMount.CapSlot[@Tray.TraySession] = @CapMount.CapSlot::new(
  "tray",
)

///|
/// Built-in typed slot for the per-session global hotkey registry.
pub let hotkeys_slot : @CapMount.CapSlot[@Hotkeys.HotkeyHost] = @CapMount.CapSlot::new(
  "hotkeys",
)

///|
/// Built-in typed slot for the per-session deep-link stream.
pub let app_links_slot : @CapMount.CapSlot[@AppLinks.AppLinksSession] = @CapMount.CapSlot::new(
  "appLinks",
)

///|
/// Built-in typed slot for the per-session clipboard manager.
pub let clipboard_slot : @CapMount.CapSlot[@Clipboard.ClipboardSession] = @CapMount.CapSlot::new(
  "clipboard",
)

///|
/// Built-in typed slot for the per-session Intl / UAX #29 handle table.
pub let intl_slot : @CapMount.CapSlot[@Intl.IntlSession] = @CapMount.CapSlot::new(
  "intl",
)

///|
/// Built-in typed slot for the per-session file dialog / message box host.
pub let dialog_slot : @CapMount.CapSlot[@DesktopIo.DialogHost] = @CapMount.CapSlot::new(
  "dialog",
)

///|
/// Built-in typed slot for the per-session OS notification host.
pub let notifications_slot : @CapMount.CapSlot[@DesktopIo.NotificationHost] = @CapMount.CapSlot::new(
  "notifications",
)

///|
/// Built-in typed slot for the per-session window file drop stream.
pub let dnd_slot : @CapMount.CapSlot[@DesktopIo.DndSession] = @CapMount.CapSlot::new(
  "dnd",
)

///|
/// Built-in typed slot for the per-session SubtleCrypto/RNG/hash host.
pub let crypto_slot : @CapMount.CapSlot[@Crypto.CryptoCapHost] = @CapMount.CapSlot::new(
  "crypto",
)

///|
/// Built-in typed slot for the per-session primary & secondary window host.
pub let window_slot : @CapMount.CapSlot[@Window.WindowCapHost] = @CapMount.CapSlot::new(
  "window",
)

///|
/// Built-in typed slot for the per-session SQLite host.
pub let db_slot : @CapMount.CapSlot[@Db.DbSessionHost] = @CapMount.CapSlot::new(
  "db",
)

///|
/// Built-in typed slot for the per-session sandboxed filesystem host.
pub let fs_slot : @CapMount.CapSlot[@Fs.SessionFsHost] = @CapMount.CapSlot::new(
  "fs",
)

///|
/// Built-in typed slot for the per-session `sys` host.
pub let sys_slot : @CapMount.CapSlot[SysCapHost] = @CapMount.CapSlot::new("sys")

///|
/// Built-in typed slot for the per-session `locale` host.
pub let locale_slot : @CapMount.CapSlot[SysCapHost] = @CapMount.CapSlot::new(
  "locale",
)

///|
/// Built-in typed slot for the per-session `device` host.
pub let device_slot : @CapMount.CapSlot[SysCapHost] = @CapMount.CapSlot::new(
  "device",
)

///|
/// Built-in typed slot for the per-session WebAudio/PCM host.
pub let audio_slot : @CapMount.CapSlot[@Audio.AudioCapHost] = @CapMount.CapSlot::new(
  "audio",
)

///|
/// Built-in typed slot for the per-session `origin` KV/lock/info host.
pub let origin_slot : @CapMount.CapSlot[OriginCapHost] = @CapMount.CapSlot::new(
  "origin",
)

///|
/// Built-in typed slot for the per-session `defaults` preferences host.
pub let defaults_slot : @CapMount.CapSlot[OriginCapHost] = @CapMount.CapSlot::new(
  "defaults",
)

///|
/// Built-in typed slot for the per-session `secrets` keychain host.
pub let secrets_slot : @CapMount.CapSlot[SecretsCapHost] = @CapMount.CapSlot::new(
  "secrets",
)

///|
/// Built-in typed slot for the per-session `net` HTTP transport host.
pub let net_slot : @CapMount.CapSlot[NetCapHost] = @CapMount.CapSlot::new("net")

///|
/// Built-in typed slot for the per-session `io` socket transport host.
pub let io_slot : @CapMount.CapSlot[IoCapHost] = @CapMount.CapSlot::new("io")

///|
/// Built-in typed slot for the per-session `files` file panel host.
pub let files_slot : @CapMount.CapSlot[FilesCapHost] = @CapMount.CapSlot::new(
  "files",
)

///|
/// Built-in typed slot for the per-session `ecosystem` unified service dispatcher.
pub let ecosystem_slot : @CapMount.CapSlot[EcosystemCapHost] = @CapMount.CapSlot::new(
  "ecosystem",
)

///|
/// Event emitted by `CapSession::pump`, qualified by capability namespace.
#derive(Eq, Debug)
pub(all) struct NamespacedCapEvent {
  ns : String
  channel : String
  payload : Json
}

///|
/// Optional host primary-window control callbacks scoped to one window/session.
pub(all) struct PrimaryWindowHooks {
  window_id : String
  title : String
  chrome : @Window.WindowChromeState
  set_title : (String) -> Unit
  resize : (Double, Double) -> Unit
  minimize : () -> Unit
  toggle_maximize : () -> Unit
  start_drag : () -> Unit
  close : () -> Unit
  configure_chrome : (String) -> Unit
  dimensions : () -> (Double, Double, Double)
}

///|
pub fn PrimaryWindowHooks::noop(
  window_id~ : String = "main",
) -> PrimaryWindowHooks {
  {
    window_id,
    title: "App",
    chrome: @Window.WindowChromeState::default(),
    set_title: fn(_) { () },
    resize: fn(_, _) { () },
    minimize: fn() { () },
    toggle_maximize: fn() { () },
    start_drag: fn() { () },
    close: fn() { () },
    configure_chrome: fn(_) { () },
    dimensions: fn() { (0.0, 0.0, 1.0) },
  }
}

///|
let next_session_seq : Ref[Int32] = Ref(0)

///|
/// Per-session isolation metadata and runtime integration hooks.
pub(all) struct SessionScope {
  session_id : String
  app_id : String
  data_dir : String?
  fs_root : String?
  fs_disk : @Fs.FsDiskOps?
  primary_window : PrimaryWindowHooks?
  wake : () -> Unit
  monotonic_nanos : () -> Int64
  allowed_caps : Array[String]?
}

///|
pub fn SessionScope::new(
  session_id? : String,
  app_id~ : String = "app",
  data_dir? : String,
  fs_root? : String,
  fs_disk? : @Fs.FsDiskOps,
  primary_window? : PrimaryWindowHooks,
  wake~ : () -> Unit = fn() { () },
  monotonic_nanos~ : () -> Int64 = fn() { 0L },
  allowed_caps~ : Array[String]? = None,
) -> SessionScope {
  let sid = match session_id {
    Some(id) => id
    None => {
      next_session_seq.val += 1
      "s\{next_session_seq.val}"
    }
  }
  {
    session_id: sid,
    app_id,
    data_dir,
    fs_root,
    fs_disk,
    primary_window,
    wake,
    monotonic_nanos,
    allowed_caps: allowed_caps.map(fn(xs) { xs.copy() }),
  }
}

///|
/// Deterministic session prefix (`"<session_id>:"`) for shared OS resources.
pub fn SessionScope::prefix(self : SessionScope) -> String {
  "\{self.session_id}:"
}

///|
/// Create a child `SessionScope` inheriting parent `allowed_caps` without
/// ever escalating permissions: if `allowed_caps` is `Some(req)` and the parent
/// is restricted (`Some(parent)`), takes their intersection; if `allowed_caps`
/// is `None`, inherits a clone of `self.allowed_caps`.
pub fn SessionScope::child(
  self : SessionScope,
  session_id? : String,
  allowed_caps~ : Array[String]? = None,
) -> SessionScope {
  let effective_allowed : Array[String]? = match
    (self.allowed_caps, allowed_caps) {
    (None, None) => None
    (None, Some(req)) => Some(req.copy())
    (Some(parent), None) => Some(parent.copy())
    (Some(parent), Some(req)) => {
      let out : Array[String] = []
      let parent_has_eco_star = parent.contains("ecosystem.*")
      for c in req {
        let allowed_by_parent = parent.contains(c) ||
          (parent_has_eco_star && c.has_prefix("ecosystem."))
        if allowed_by_parent && !out.contains(c) {
          out.push(c)
        }
      }
      Some(out)
    }
  }
  SessionScope::new(
    session_id?,
    app_id=self.app_id,
    data_dir?=self.data_dir,
    fs_root?=self.fs_root,
    fs_disk?=self.fs_disk,
    primary_window?=self.primary_window,
    wake=self.wake,
    monotonic_nanos=self.monotonic_nanos,
    allowed_caps=effective_allowed,
  )
}

///|
priv struct ReloadStashItem {
  ns : String
  channel : String
  payload : Json
  deliver_to_subscribers : Bool
  emit_to_pump : Bool
}

///|
fn channel_backlog_key(ns : String, channel : String) -> String {
  "\{ns}::\{channel}"
}

///|
fn CapSession::take_backlog_key(self : CapSession, key : String) -> Array[Json] {
  match self.channel_backlogs.get(key) {
    Some(arr) => {
      let out = arr.copy()
      arr.clear()
      out
    }
    None => []
  }
}

///|
/// Engine-agnostic, UI-agnostic session owning live capability mounts,
/// channel backlogs/subscriptions, reload state, and deterministic teardown.
pub struct CapSession {
  priv scope : SessionScope
  priv priv_allowed_caps : Array[String]?
  priv mut runtime_hook_epoch : Int32
  priv mut runtime_app_id : String?
  priv mut runtime_cpu_count : (() -> Int32)?
  priv mut primary_window : PrimaryWindowHooks?
  priv mut fallback_dimensions : (() -> (Double, Double, Double))?
  priv wake_fn : Ref[() -> Unit]
  priv wake_listeners : Array[(Int32, () -> Unit)]
  priv mut next_wake_id : Int32
  priv mount_defaults_fn : (CapSession) -> Unit
  priv poll_tasks_fn : () -> Unit
  priv has_pending_fn : () -> Bool
  priv mounts_by_ns : Map[String, @CapMount.AnyMountedCap]
  priv mounts_by_slot : Map[Int32, @CapMount.AnyMountedCap]
  priv mount_order : Array[String]
  priv channel_backlogs : Map[String, Array[Json]]
  priv reload_stash : Array[ReloadStashItem]
  priv subscribers : Map[String, Array[(Int32, (Json) -> Unit)]]
  priv ns_subscribers : Map[String, Array[(Int32, (Json) -> Unit)]]
  priv mut next_sub_id : Int32
  priv mut closed : Bool
}

///|
/// Construct an isolated capability session backed by any `CapSessionSource`.
/// When `mount_defaults=true` (default), populates default capabilities via `source.mount_into(self)`.
pub fn[S : CapSessionSource] CapSession::new(
  source : S,
  scope? : SessionScope,
  mount_defaults~ : Bool = true,
) -> CapSession {
  let raw_scope = match scope {
    Some(s) => s
    None => SessionScope::new()
  }
  let priv_allowed_caps = raw_scope.allowed_caps.map(fn(xs) { xs.copy() })
  let session_scope : SessionScope = {
    ..raw_scope,
    allowed_caps: priv_allowed_caps.map(fn(xs) { xs.copy() }),
  }
  let self : CapSession = {
    scope: session_scope,
    priv_allowed_caps,
    runtime_hook_epoch: 0,
    runtime_app_id: None,
    runtime_cpu_count: None,
    primary_window: session_scope.primary_window,
    fallback_dimensions: None,
    wake_fn: Ref(session_scope.wake),
    wake_listeners: [],
    next_wake_id: 1,
    mount_defaults_fn: fn(sess) { source.mount_into(sess) },
    poll_tasks_fn: fn() { source.poll_tasks() },
    has_pending_fn: fn() { source.has_pending() },
    mounts_by_ns: Map([]),
    mounts_by_slot: Map([]),
    mount_order: [],
    channel_backlogs: Map([]),
    reload_stash: [],
    subscribers: Map([]),
    ns_subscribers: Map([]),
    next_sub_id: 1,
    closed: false,
  }
  if mount_defaults {
    self.mount_default_caps()
  }
  self
}

///|
/// Alias for `CapSession::new(source, ...)`.
pub fn[S : CapSessionSource] CapSession::from_source(
  source : S,
  scope? : SessionScope,
  mount_defaults~ : Bool = true,
) -> CapSession {
  CapSession::new(source, scope?, mount_defaults~)
}

///|
/// Construct an empty capability session without mounting built-in defaults.
pub fn CapSession::empty(scope? : SessionScope) -> CapSession {
  CapSession::new(EmptyCapSource::new(), scope?, mount_defaults=false)
}

///|
/// Invoke the backing `CapSessionSource::mount_into` hook to mount default capabilities.
pub fn CapSession::mount_default_caps(self : CapSession) -> Unit {
  (self.mount_defaults_fn)(self)
}

///|
/// Replace the primary host-loop wake callback after session construction.
pub fn CapSession::set_wake(self : CapSession, wake : () -> Unit) -> Unit {
  self.wake_fn.val = wake
}

///|
/// Register an additional wake listener alongside the primary `wake_fn`,
/// returning an idempotent unsubscribe closure (safe for multi-window hosts).
pub fn CapSession::add_wake_listener(
  self : CapSession,
  cb : () -> Unit,
) -> () -> Unit {
  if self.closed {
    return fn() { () }
  }
  let id = self.next_wake_id
  self.next_wake_id += 1
  self.wake_listeners.push((id, cb))
  let active = Ref(true)
  fn() {
    if !active.val {
      return
    }
    active.val = false
    for i = 0; i < self.wake_listeners.length(); i = i + 1 {
      if self.wake_listeners[i].0 == id {
        ignore(self.wake_listeners.remove(i))
        break
      }
    }
  }
}

///|
/// Request the host loop and any registered wake listeners to wake up.
pub fn CapSession::wake(self : CapSession) -> Unit {
  if !self.closed {
    (self.wake_fn.val)()
    for entry in self.wake_listeners.copy() {
      (entry.1)()
    }
  }
}

///|
/// Deterministic in-memory session constructor for tests and headless verification.
pub fn CapSession::memory(
  app_id~ : String = "test.app",
  platform~ : String = "memory",
  mount_defaults~ : Bool = true,
) -> CapSession {
  CapSession::new(
    MemoryCapSource::new(platform~),
    scope=SessionScope::new(app_id~),
    mount_defaults~,
  )
}

///|
/// Mount or replace a strongly typed `CapMount[H]` under `slot`.
pub fn[H] CapSession::mount(
  self : CapSession,
  slot : @CapMount.CapSlot[H],
  cap_mount : @CapMount.CapMount[H],
) -> Unit {
  self.mount_erased(cap_mount.erase(slot~))
}

///|
/// Validate namespace format (`validate_cap_ns`), reject duplicate namespaces
/// unless `replace=true`, and mount `cap_mount` under `slot`.
pub fn[H] CapSession::try_mount(
  self : CapSession,
  slot : @CapMount.CapSlot[H],
  cap_mount : @CapMount.CapMount[H],
  replace~ : Bool = false,
) -> Result[Unit, String] {
  self.try_mount_erased(cap_mount.erase(slot~), replace~)
}

///|
/// Whether capability namespace `ns` is permitted by `scope.allowed_caps`.
pub fn CapSession::is_cap_allowed(self : CapSession, ns : String) -> Bool {
  match self.priv_allowed_caps {
    Some(allowlist) => allowlist.contains(ns)
    None => true
  }
}

///|
/// Validate namespace format (`validate_cap_ns`), reject duplicate namespaces
/// unless `replace=true`, and mount `cap`.
pub fn CapSession::try_mount_erased(
  self : CapSession,
  cap : @CapMount.AnyMountedCap,
  replace~ : Bool = false,
) -> Result[Unit, String] {
  if self.closed {
    return Err("session is closed")
  }
  match @CapTable.validate_cap_ns(cap.ns) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if !self.is_cap_allowed(cap.ns) {
    return Err("capability not allowed by session scope: \{cap.ns}")
  }
  if !replace && self.mounts_by_ns.contains(cap.ns) {
    return Err("capability already registered: \{cap.ns}")
  }
  self.mount_erased(cap)
  Ok(())
}

///|
/// Mount or replace an already type-erased capability mount.
pub fn CapSession::mount_erased(
  self : CapSession,
  cap : @CapMount.AnyMountedCap,
) -> Unit {
  if self.closed || !self.is_cap_allowed(cap.ns) {
    return
  }
  match self.mounts_by_ns.get(cap.ns) {
    Some(prev) => {
      if !physical_equal(prev, cap) {
        (prev.close)()
      }
      if prev.slot_id is Some(old_id) {
        ignore(self.mounts_by_slot.remove(old_id))
      }
    }
    None => self.mount_order.push(cap.ns)
  }
  if cap.slot_id is Some(sid) {
    match self.mounts_by_slot.get(sid) {
      Some(other) if other.ns != cap.ns => {
        if !physical_equal(other, cap) {
          (other.close)()
        }
        ignore(self.mounts_by_ns.remove(other.ns))
        ignore(self.mounts_by_slot.remove(sid))
        let prefix = "\{other.ns}::"
        let stale_keys : Array[String] = []
        for k, _v in self.channel_backlogs {
          if k.has_prefix(prefix) {
            stale_keys.push(k)
          }
        }
        for k in stale_keys {
          ignore(self.channel_backlogs.remove(k))
        }
        let mut s_idx = self.reload_stash.length() - 1
        while s_idx >= 0 {
          if self.reload_stash[s_idx].ns == other.ns {
            ignore(self.reload_stash.remove(s_idx))
          }
          s_idx -= 1
        }
        for i = 0; i < self.mount_order.length(); i = i + 1 {
          if self.mount_order[i] == other.ns {
            ignore(self.mount_order.remove(i))
            break
          }
        }
      }
      _ => ()
    }
  }
  self.mounts_by_ns.set(cap.ns, cap)
  if cap.slot_id is Some(sid) {
    self.mounts_by_slot.set(sid, cap)
  }
  if cap.eager {
    (cap.ensure_live)()
  }
}

///|
/// Recover the typed host `H` for `slot` (lazily instantiating it if needed).
/// Returns `None` if this session is closed or `slot` is not mounted.
pub fn[H] CapSession::host(
  self : CapSession,
  slot : @CapMount.CapSlot[H],
) -> H? {
  if self.closed {
    return None
  }
  let entry = match self.mounts_by_slot.get(slot.id()) {
    Some(m) => Some(m)
    None => self.mounts_by_ns.get(slot.ns)
  }
  match entry {
    Some(m) => m.host(slot)
    None => None
  }
}

///|
fn CapSession::route_event(
  self : CapSession,
  cap : @CapMount.AnyMountedCap,
  ev : @CapMount.CapEvent,
) -> Unit {
  let key = channel_backlog_key(cap.ns, ev.channel)
  let mut delivered = false
  match self.ns_subscribers.get(key) {
    Some(subs) if !subs.is_empty() => {
      delivered = true
      for sub in subs.copy() {
        (sub.1)(ev.payload)
      }
    }
    _ => ()
  }
  match self.subscribers.get(ev.channel) {
    Some(subs) if !subs.is_empty() => {
      delivered = true
      for sub in subs.copy() {
        (sub.1)(ev.payload)
      }
    }
    _ => ()
  }
  if delivered {
    return
  }
  let spec = cap.event(ev.channel)
  let buf = match self.channel_backlogs.get(key) {
    Some(arr) => arr
    None => {
      let arr : Array[Json] = []
      self.channel_backlogs.set(key, arr)
      arr
    }
  }
  match spec {
    Some({ kind: State, .. }) => {
      buf.clear()
      buf.push(ev.payload)
    }
    _ => {
      let keep = match spec {
        Some(s) => s.buffer.max(1)
        None => 256
      }
      buf.push(ev.payload)
      while buf.length() > keep {
        ignore(buf.remove(0))
      }
    }
  }
}

///|
fn CapSession::dispatch_poll_op(
  self : CapSession,
  ns : String,
  cap : @CapMount.AnyMountedCap,
  op : String,
) -> @HostValue.HostRet? {
  for ev in cap.events {
    if ev.poll_op == Some(op) {
      let items = self.take_ns_channel(ns, ev.channel)
      for pending in (cap.pump)() {
        if pending.channel == ev.channel {
          items.push(pending.payload)
        } else {
          self.route_event(cap, pending)
        }
      }
      return Some(Str(Json::array(items).stringify()))
    }
  }
  None
}

///|
/// Route a dynamic `(ns, op, args)` invocation to the matching mounted capability,
/// coordinating `poll_op` pulls with channel backlogs so push and pull never split.
pub fn CapSession::dispatch(
  self : CapSession,
  ns : String,
  op : String,
  args : Array[@HostValue.HostArg],
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  if self.closed {
    return Err(@HostValue.HostError::closed("CapSession is closed"))
  }
  if !self.is_cap_allowed(ns) {
    return Err(
      @HostValue.HostError::denied(
        "capability not allowed by session scope: \{ns}",
      ),
    )
  }
  guard self.mounts_by_ns.get(ns) is Some(cap) else {
    return Err(@HostValue.HostError::unsupported_op("\{ns}.\{op}"))
  }
  if self.dispatch_poll_op(ns, cap, op) is Some(ret) {
    return Ok(ret)
  }
  (cap.dispatch)(op, args)
}

///|
/// Dynamic `(ns, op, args, output)` dispatch resolving `op` at runtime and
/// binding `output` for ops declaring `output_arg >= 0`, enforcing `is_cap_allowed`.
pub fn CapSession::dispatch_with_output(
  self : CapSession,
  ns : String,
  op : String,
  args : Array[@HostValue.HostArg],
  output : @CapTable.OutputBuffer?,
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  if self.closed {
    return Err(@HostValue.HostError::closed("CapSession is closed"))
  }
  if !self.is_cap_allowed(ns) {
    return Err(
      @HostValue.HostError::denied(
        "capability not allowed by session scope: \{ns}",
      ),
    )
  }
  guard self.mounts_by_ns.get(ns) is Some(cap) else {
    return Err(@HostValue.HostError::unsupported_op("\{ns}.\{op}"))
  }
  if self.dispatch_poll_op(ns, cap, op) is Some(ret) {
    return Ok(ret)
  }
  match cap.ops.search_by(fn(meta) { meta.name == op }) {
    Some(ord) => (cap.dispatch_ordinal_with_output)(ord, args, output)
    None => Err(@HostValue.HostError::unsupported_op("\{ns}.\{op}"))
  }
}

///|
/// O(1) ordinal-indexed dispatch into `ns`'s capability table, preserving
/// `poll_op` coordination with channel backlogs.
pub fn CapSession::dispatch_ordinal(
  self : CapSession,
  ns : String,
  ord : Int32,
  args : Array[@HostValue.HostArg],
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  self.dispatch_ordinal_with_output(ns, ord, args, None)
}

///|
/// O(1) ordinal-indexed dispatch with an optional scoped `OutputBuffer`,
/// preserving `poll_op` coordination with channel backlogs.
pub fn CapSession::dispatch_ordinal_with_output(
  self : CapSession,
  ns : String,
  ord : Int32,
  args : Array[@HostValue.HostArg],
  output : @CapTable.OutputBuffer?,
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  if self.closed {
    return Err(@HostValue.HostError::closed("CapSession is closed"))
  }
  if !self.is_cap_allowed(ns) {
    return Err(
      @HostValue.HostError::denied(
        "capability not allowed by session scope: \{ns}",
      ),
    )
  }
  guard self.mounts_by_ns.get(ns) is Some(cap) else {
    return Err(@HostValue.HostError::unsupported_op("\{ns}.#\{ord}"))
  }
  if !cap.events.is_empty() && ord >= 0 && ord < cap.ops.length() {
    if self.dispatch_poll_op(ns, cap, cap.ops[ord].name) is Some(ret) {
      return Ok(ret)
    }
  }
  (cap.dispatch_ordinal_with_output)(ord, args, output)
}

///|
/// Poll async driver completion queues on the backing capability source.
pub fn CapSession::poll_tasks(self : CapSession) -> Unit {
  if !self.closed {
    (self.poll_tasks_fn)()
  }
}

///|
/// Flush reloaded stashed events and pump all live capability mounts.
pub fn CapSession::pump(self : CapSession) -> Array[NamespacedCapEvent] {
  if self.closed {
    return []
  }
  let emitted : Array[NamespacedCapEvent] = []
  if !self.reload_stash.is_empty() {
    let saved = self.reload_stash.copy()
    self.reload_stash.clear()
    for stashed in saved {
      if stashed.deliver_to_subscribers {
        if self.mounts_by_ns.get(stashed.ns) is Some(cap) {
          self.route_event(cap, {
            channel: stashed.channel,
            payload: stashed.payload,
          })
        }
      }
      if stashed.emit_to_pump {
        emitted.push({
          ns: stashed.ns,
          channel: stashed.channel,
          payload: stashed.payload,
        })
      }
    }
  }
  for ns in self.mount_order {
    guard self.mounts_by_ns.get(ns) is Some(cap) else { continue }
    for ev in (cap.pump)() {
      self.route_event(cap, ev)
      emitted.push({ ns: cap.ns, channel: ev.channel, payload: ev.payload, })
    }
  }
  emitted
}

///|
/// Flush reloaded stashed events and pump all live capability mounts into
/// MoonBit subscribers without allocating a `NamespacedCapEvent` array.
/// Returns the number of events routed to subscribers.
pub fn CapSession::pump_subscribers(self : CapSession) -> Int32 {
  if self.closed {
    return 0
  }
  let mut routed : Int32 = 0
  if !self.reload_stash.is_empty() {
    let saved = self.reload_stash.copy()
    self.reload_stash.clear()
    for stashed in saved {
      if stashed.deliver_to_subscribers {
        if self.mounts_by_ns.get(stashed.ns) is Some(cap) {
          self.route_event(cap, {
            channel: stashed.channel,
            payload: stashed.payload,
          })
          routed += 1
        }
      }
    }
  }
  for ns in self.mount_order {
    guard self.mounts_by_ns.get(ns) is Some(cap) else { continue }
    for ev in (cap.pump)() {
      self.route_event(cap, ev)
      routed += 1
    }
  }
  routed
}

///|
/// Step continuous frame-synchronized capability work; returns `true` when any
/// mount asks to keep the host frame loop awake.
pub fn CapSession::step_frame(self : CapSession) -> Bool {
  if self.closed {
    return false
  }
  let mut keep_awake = false
  for ns in self.mount_order {
    if self.mounts_by_ns.get(ns) is Some(cap) {
      if (cap.step_frame)() {
        keep_awake = true
      }
    }
  }
  keep_awake
}

///|
/// Whether pending async work, stashed reload events, or live mount events await
/// pumping. Passive unsubscribed `channel_backlogs` wait for late
/// `subscribe()` / `take_*` without busy-spinning host frame loops.
pub fn CapSession::has_pending(self : CapSession) -> Bool {
  if self.closed {
    return false
  }
  if !self.reload_stash.is_empty() || (self.has_pending_fn)() {
    return true
  }
  for ns in self.mount_order {
    if self.mounts_by_ns.get(ns) is Some(cap) && (cap.has_pending)() {
      return true
    }
  }
  false
}

///|
/// Subscribe to push events on `channel`, optionally draining buffered events
/// immediately; returns an idempotent unsubscribe closure.
pub fn CapSession::subscribe(
  self : CapSession,
  channel : String,
  on_event : (Json) -> Unit,
  replay_backlog~ : Bool = true,
) -> () -> Unit {
  if self.closed {
    return fn() { () }
  }
  let sub_id = self.next_sub_id
  self.next_sub_id += 1
  let list = match self.subscribers.get(channel) {
    Some(arr) => arr
    None => {
      let arr : Array[(Int32, (Json) -> Unit)] = []
      self.subscribers.set(channel, arr)
      arr
    }
  }
  list.push((sub_id, on_event))
  if replay_backlog {
    for payload in self.take_channel(channel) {
      on_event(payload)
    }
  }
  let active = Ref(true)
  fn() {
    if !active.val {
      return
    }
    active.val = false
    if self.subscribers.get(channel) is Some(arr) {
      for i = 0; i < arr.length(); i = i + 1 {
        if arr[i].0 == sub_id {
          ignore(arr.remove(i))
          break
        }
      }
    }
  }
}

///|
/// Subscribe to push events on `(ns, channel)` without cross-namespace interference,
/// optionally draining buffered events for that namespace immediately.
pub fn CapSession::subscribe_ns(
  self : CapSession,
  ns : String,
  channel : String,
  on_event : (Json) -> Unit,
  replay_backlog~ : Bool = true,
) -> () -> Unit {
  if self.closed {
    return fn() { () }
  }
  let key = channel_backlog_key(ns, channel)
  let sub_id = self.next_sub_id
  self.next_sub_id += 1
  let list = match self.ns_subscribers.get(key) {
    Some(arr) => arr
    None => {
      let arr : Array[(Int32, (Json) -> Unit)] = []
      self.ns_subscribers.set(key, arr)
      arr
    }
  }
  list.push((sub_id, on_event))
  if replay_backlog {
    for payload in self.take_ns_channel(ns, channel) {
      on_event(payload)
    }
  }
  let active = Ref(true)
  fn() {
    if !active.val {
      return
    }
    active.val = false
    if self.ns_subscribers.get(key) is Some(arr) {
      for i = 0; i < arr.length(); i = i + 1 {
        if arr[i].0 == sub_id {
          ignore(arr.remove(i))
          break
        }
      }
    }
  }
}

///|
/// Whether any live MoonBit subscriber is listening specifically on `(ns, channel)`.
pub fn CapSession::has_ns_subscribers(
  self : CapSession,
  ns : String,
  channel : String,
) -> Bool {
  match self.ns_subscribers.get(channel_backlog_key(ns, channel)) {
    Some(subs) => !subs.is_empty()
    None => false
  }
}

///|
/// Drain undelivered queued payloads for `(ns, channel)` without affecting
/// another mount declaring the same channel name.
pub fn CapSession::take_ns_channel(
  self : CapSession,
  ns : String,
  channel : String,
) -> Array[Json] {
  self.take_backlog_key(channel_backlog_key(ns, channel))
}

///|
/// Whether any live MoonBit subscriber is currently listening on `channel`.
pub fn CapSession::has_subscribers(self : CapSession, channel : String) -> Bool {
  match self.subscribers.get(channel) {
    Some(subs) => !subs.is_empty()
    None => false
  }
}

///|
/// Stash an external reload-surviving payload (e.g. rescued from a guest event
/// router) inside this session's `reload_stash` so subsequent `pump()` / late
/// subscribers consume from one source of truth.
pub fn CapSession::stash_reload_event(
  self : CapSession,
  ns : String,
  channel : String,
  payload : Json,
  deliver_to_subscribers~ : Bool = false,
) -> Unit {
  if !self.closed {
    self.reload_stash.push({
      ns,
      channel,
      payload,
      deliver_to_subscribers,
      emit_to_pump: true,
    })
  }
}

///|
/// Drain undelivered queued payloads for `channel` across mounted capabilities.
pub fn CapSession::take_channel(
  self : CapSession,
  channel : String,
) -> Array[Json] {
  let out : Array[Json] = []
  for ns in self.mount_order {
    out.append(self.take_backlog_key(channel_backlog_key(ns, channel)))
  }
  out
}

///|
/// Apply reload policies across all mounts while stashing `survives_reload` backlogs.
pub fn CapSession::reload(self : CapSession) -> Unit {
  if self.closed {
    return
  }
  for ns in self.mount_order {
    if self.mounts_by_ns.get(ns) is Some(cap) {
      for ev in cap.events {
        if ev.survives_reload {
          for payload in self.take_ns_channel(cap.ns, ev.channel) {
            self.reload_stash.push({
              ns: cap.ns,
              channel: ev.channel,
              payload,
              deliver_to_subscribers: true,
              emit_to_pump: false,
            })
          }
        }
      }
      if (cap.is_live)() {
        for e in (cap.take_events)() {
          if cap.event(e.channel) is Some(ev) && ev.survives_reload {
            self.reload_stash.push({
              ns: cap.ns,
              channel: e.channel,
              payload: e.payload,
              deliver_to_subscribers: true,
              emit_to_pump: true,
            })
          }
        }
      }
    }
  }
  self.channel_backlogs.clear()
  for ns in self.mount_order {
    if self.mounts_by_ns.get(ns) is Some(cap) {
      (cap.reload)()
    }
  }
}

///|
/// Deterministically close all mounted capabilities in reverse mount order (idempotent).
pub fn CapSession::close(self : CapSession) -> Unit {
  if self.closed {
    return
  }
  self.closed = true
  let mut i = self.mount_order.length() - 1
  while i >= 0 {
    let ns = self.mount_order[i]
    if self.mounts_by_ns.get(ns) is Some(cap) {
      (cap.close)()
    }
    i -= 1
  }
  self.channel_backlogs.clear()
  self.reload_stash.clear()
  self.subscribers.clear()
  self.ns_subscribers.clear()
  self.wake_listeners.clear()
}

///|
pub fn CapSession::mounts(self : CapSession) -> Array[@CapMount.AnyMountedCap] {
  let out : Array[@CapMount.AnyMountedCap] = []
  for ns in self.mount_order {
    if self.mounts_by_ns.get(ns) is Some(cap) {
      out.push(cap)
    }
  }
  out
}

///|
pub fn CapSession::mount_by_ns(
  self : CapSession,
  ns : String,
) -> @CapMount.AnyMountedCap? {
  self.mounts_by_ns.get(ns)
}

///|
/// Return the namespace declaring bare event `channel` among mounted non-dotted
/// capabilities, or `None` when unclaimed (generic event-bus collision guard).
pub fn CapSession::has_bare_event_channel(
  self : CapSession,
  channel : String,
) -> String? {
  for ns in self.mount_order {
    if !ns.contains(".") {
      if self.mounts_by_ns.get(ns) is Some(cap) && cap.event(channel) is Some(_) {
        return Some(cap.ns)
      }
    }
  }
  None
}

///|
pub fn CapSession::scope(self : CapSession) -> SessionScope {
  {
    ..self.scope,
    allowed_caps: self.priv_allowed_caps.map(fn(xs) { xs.copy() }),
  }
}

///|
/// Return the currently attached primary-window hooks (either from
/// `SessionScope` at construction or dynamically attached via
/// `set_primary_window`).
pub fn CapSession::primary_window(self : CapSession) -> PrimaryWindowHooks? {
  self.primary_window
}

///|
/// Dynamically attach or clear primary-window control callbacks after
/// `CapSession::new` (for example after an Effect UI root creates its window).
pub fn CapSession::set_primary_window(
  self : CapSession,
  hooks : PrimaryWindowHooks?,
) -> Unit {
  self.primary_window = hooks
}

///|
/// Effective `app_id` (latest attached runtime override or initial `scope.app_id`).
pub fn CapSession::effective_app_id(self : CapSession) -> String {
  self.runtime_app_id.unwrap_or(self.scope.app_id)
}

///|
/// Effective CPU count (latest attached runtime reader or `fallback.max(1)`).
pub fn CapSession::effective_cpu_count(
  self : CapSession,
  fallback : Int32,
) -> Int32 {
  match self.runtime_cpu_count {
    Some(f) => f()
    None => fallback.max(1)
  }
}

///|
/// Effective fallback viewport dimensions `(width, height, scale)`.
pub fn CapSession::effective_fallback_dimensions(
  self : CapSession,
) -> (Double, Double, Double) {
  match self.fallback_dimensions {
    Some(f) => f()
    None => (0.0, 0.0, 1.0)
  }
}

///|
/// Atomically attach runtime identity/CPU/viewport hooks for a mounted guest
/// and return an ownership `epoch` for `detach_runtime_hooks`.
pub fn CapSession::attach_runtime_hooks(
  self : CapSession,
  app_id~ : String?,
  cpu_count~ : (() -> Int32)?,
  fallback_dimensions~ : (() -> (Double, Double, Double))?,
) -> Int32 {
  self.runtime_hook_epoch += 1
  self.runtime_app_id = app_id
  self.runtime_cpu_count = cpu_count
  self.fallback_dimensions = fallback_dimensions
  self.runtime_hook_epoch
}

///|
/// Clear runtime identity/CPU/viewport hooks ONLY if `epoch` matches the latest
/// active registration, preventing an older closing guest from clobbering a
/// newer live guest's hooks on a shared session.
pub fn CapSession::detach_runtime_hooks(
  self : CapSession,
  epoch : Int32,
) -> Bool {
  if self.runtime_hook_epoch != epoch {
    return false
  }
  self.runtime_hook_epoch += 1
  self.runtime_app_id = None
  self.runtime_cpu_count = None
  self.fallback_dimensions = None
  true
}

///|
/// Provide or clear a live fallback viewport dimensions reader used by
/// `window.info()` when `primary_window.dimensions()` is zeroed or unset.
pub fn CapSession::set_fallback_dimensions(
  self : CapSession,
  f : (() -> (Double, Double, Double))?,
) -> Unit {
  self.fallback_dimensions = f
}

///|
/// Override or clear the runtime `app_id` used for device identity hashing and `origin.info()`.
pub fn CapSession::set_runtime_app_id(
  self : CapSession,
  app_id : String?,
) -> Unit {
  self.runtime_app_id = app_id
}

///|
/// Provide or clear a live runtime CPU count reader used by `origin.info()`.
pub fn CapSession::set_runtime_cpu_count(
  self : CapSession,
  f : (() -> Int32)?,
) -> Unit {
  self.runtime_cpu_count = f
}

///|
pub fn CapSession::is_closed(self : CapSession) -> Bool {
  self.closed
}

///|
/// Render TypeScript declarations (`HostCaps` + namespaces) for all mounted
/// capabilities in deterministic mount order.
pub fn CapSession::to_host_caps_dts(
  self : CapSession,
  header? : String,
) -> String {
  @CapMount.render_host_caps_dts(self.mounts(), header?)
}

///|
/// Render `(ns, source)` MoonBit `--target js` guest facades for all mounted
/// capabilities in deterministic mount order, deduplicating colliding prefixes.
pub fn CapSession::to_mbt_js_facades(
  self : CapSession,
  zero_copy_input_bytes~ : Bool = false,
) -> Array[(String, String)] {
  let used_prefixes : Map[String, Bool] = Map([])
  self
  .mounts()
  .map(fn(m) {
    let prefix = @CapTable.unique_mbt_ns_prefix(m.ns, used_prefixes)
    (m.ns, m.to_mbt_js_facade(zero_copy_input_bytes~, ns_prefix=prefix))
  })
}

///|
/// Render `(ns, source)` pure-MoonBit native facades over `@CapSession.CapSession`
/// for all mounted capabilities in deterministic mount order, deduplicating colliding prefixes.
pub fn CapSession::to_mbt_native_facades(
  self : CapSession,
) -> Array[(String, String)] {
  let used_prefixes : Map[String, Bool] = Map([])
  self
  .mounts()
  .map(fn(m) {
    let prefix = @CapTable.unique_mbt_ns_prefix(m.ns, used_prefixes)
    (m.ns, m.to_mbt_native_facade(ns_prefix=prefix))
  })
}
