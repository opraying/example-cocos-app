///|
/// Portable `Hotkeys` host coordinator & driver trait (`native+js`, zero FFI).

///|
/// Platform backend trait implemented by macOS (`Carbon RegisterEventHotKey`),
/// Windows (`RegisterHotKey`), Linux (`org.freedesktop.portal.GlobalShortcuts`),
/// or unsupported/test drivers.
pub(open) trait HotkeyDriver {
  fn is_supported(Self) -> Bool
  fn register(Self, String, Accelerator, () -> Unit) -> Result[Unit, String]
  fn unregister(Self, String) -> Unit
  fn unregister_all(Self) -> Unit
}

///|
/// Default fallback driver for platforms without global hotkeys (Web, iOS, Android, headless).
pub struct NoopHotkeyDriver(Unit)

///|
pub fn NoopHotkeyDriver::new() -> NoopHotkeyDriver {
  NoopHotkeyDriver(())
}

///|
pub impl HotkeyDriver for NoopHotkeyDriver with fn is_supported(_self) {
  false
}

///|
pub impl HotkeyDriver for NoopHotkeyDriver with fn register(
  _self,
  _id,
  _accel,
  _on_trigger,
) {
  Err("global hotkeys unsupported on this platform")
}

///|
pub impl HotkeyDriver for NoopHotkeyDriver with fn unregister(_self, _id) {
  ()
}

///|
pub impl HotkeyDriver for NoopHotkeyDriver with fn unregister_all(_self) {
  ()
}

///|
priv struct MemHotkeyEntry {
  on_trigger : () -> Unit
}

///|
/// Deterministic in-memory driver for unit tests & session verification.
pub struct MemoryHotkeyDriver {
  priv entries : Map[String, MemHotkeyEntry]
  priv supported : Bool
}

///|
pub fn MemoryHotkeyDriver::new(supported~ : Bool = true) -> MemoryHotkeyDriver {
  { entries: Map([]), supported, }
}

///|
pub fn MemoryHotkeyDriver::registered_count(self : MemoryHotkeyDriver) -> Int32 {
  self.entries.length()
}

///|
pub fn MemoryHotkeyDriver::contains(
  self : MemoryHotkeyDriver,
  id : String,
) -> Bool {
  self.entries.contains(id)
}

///|
pub fn MemoryHotkeyDriver::ids(self : MemoryHotkeyDriver) -> Array[String] {
  self.entries.keys().collect()
}

///|
pub fn MemoryHotkeyDriver::simulate_trigger(
  self : MemoryHotkeyDriver,
  id : String,
) -> Bool {
  match self.entries.get(id) {
    Some(entry) => {
      (entry.on_trigger)()
      true
    }
    None => false
  }
}

///|
pub impl HotkeyDriver for MemoryHotkeyDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl HotkeyDriver for MemoryHotkeyDriver with fn register(
  self,
  id,
  _accel,
  on_trigger,
) {
  if !self.supported {
    return Err("global hotkeys unsupported on this platform")
  }
  self.entries.set(id, { on_trigger, })
  Ok(())
}

///|
pub impl HotkeyDriver for MemoryHotkeyDriver with fn unregister(self, id) {
  ignore(self.entries.remove(id))
}

///|
pub impl HotkeyDriver for MemoryHotkeyDriver with fn unregister_all(self) {
  self.entries.clear()
}

///|
let hotkey_session_seq : Ref[Int32] = { val: 0, }

///|
/// Session-scoped global hotkey manager.
///
/// A hotkey is a process-wide OS registration and every host talks to the
/// same `HotkeyDriver`, so a host made with `HotkeyHost::session` prefixes
/// the ids its guest picks with a process-unique `s<n>:` namespace: two
/// sessions registering `"main"` get two driver registrations, triggers come
/// back with the guest's own id, and `unregister_all` removes only this
/// session's hotkeys. `HotkeyHost::new` uses the ids as they are.
pub struct HotkeyHost {
  priv driver : &HotkeyDriver
  priv prefix : String
  priv active : Map[String, String]
  priv pending_events : Array[(String, String)]
}

///|
/// A host using the guest ids as driver ids; `unregister_all` clears the
/// whole driver.
pub fn HotkeyHost::new(driver : &HotkeyDriver) -> HotkeyHost {
  { driver, prefix: "", active: Map([]), pending_events: [], }
}

///|
/// A host with its own `s<n>:` driver id namespace (see `HotkeyHost`).
pub fn HotkeyHost::session(
  driver : &HotkeyDriver,
  prefix? : String,
) -> HotkeyHost {
  let p = match prefix {
    Some(v) => v
    None => {
      hotkey_session_seq.val += 1
      "s\{hotkey_session_seq.val}:"
    }
  }
  { driver, prefix: p, active: Map([]), pending_events: [], }
}

///|
/// The driver-level id of the guest's hotkey `id`.
pub fn HotkeyHost::native_id(self : HotkeyHost, id : String) -> String {
  self.prefix + id
}

///|
pub fn HotkeyHost::is_supported(self : HotkeyHost) -> Bool {
  self.driver.is_supported()
}

///|
pub fn HotkeyHost::register(
  self : HotkeyHost,
  id : String,
  raw_accel : String,
) -> Result[String, String] {
  let clean_id = trim_ascii(id)
  if clean_id == "" {
    return Err("hotkey id must be non-empty")
  }
  let accel = parse_accelerator(raw_accel) catch {
    err => return Err("invalid accelerator: \{err}")
  }
  let canonical = accel.to_canonical_string()
  let native_id = self.native_id(clean_id)
  if self.active.contains(clean_id) {
    self.driver.unregister(native_id)
    ignore(self.active.remove(clean_id))
  }
  let events = self.pending_events
  match
    self.driver.register(native_id, accel, fn() {
      events.push((clean_id, canonical))
    }) {
    Ok(_) => {
      self.active.set(clean_id, canonical)
      Ok(canonical)
    }
    Err(e) => Err(e)
  }
}

///|
pub fn HotkeyHost::unregister(self : HotkeyHost, id : String) -> Bool {
  let had = self.active.contains(id)
  self.driver.unregister(self.native_id(id))
  ignore(self.active.remove(id))
  had
}

///|
/// Remove every hotkey of this host (of the whole driver for a host made
/// with `HotkeyHost::new`) and drop its pending triggers.
pub fn HotkeyHost::unregister_all(self : HotkeyHost) -> Unit {
  if self.prefix == "" {
    self.driver.unregister_all()
  } else {
    self.active.each(fn(id, _) { self.driver.unregister(self.native_id(id)) })
  }
  self.active.clear()
  self.pending_events.clear()
}

///|
pub fn HotkeyHost::list(self : HotkeyHost) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  self.active.each(fn(k, v) { out.push((k, v)) })
  out
}

///|
pub fn HotkeyHost::list_json(self : HotkeyHost) -> String {
  let arr : Array[Json] = []
  self.active.each(fn(id, accel) {
    let obj : Map[String, Json] = Map([])
    obj.set("id", Json::string(id))
    obj.set("accelerator", Json::string(accel))
    arr.push(Json::object(obj))
  })
  Json::array(arr).stringify()
}

///|
pub fn HotkeyHost::has_pending_events(self : HotkeyHost) -> Bool {
  self.pending_events.length() > 0
}

///|
/// Remove and return the pending `(id, canonical accelerator)` triggers.
pub fn HotkeyHost::take_events(self : HotkeyHost) -> Array[(String, String)] {
  let out = self.pending_events.copy()
  self.pending_events.clear()
  out
}

///|
pub fn HotkeyHost::poll_events_json(self : HotkeyHost) -> String {
  if self.pending_events.length() == 0 {
    return "[]"
  }
  let arr : Array[Json] = []
  for item in self.pending_events {
    let obj : Map[String, Json] = Map([])
    obj.set("id", Json::string(item.0))
    obj.set("accelerator", Json::string(item.1))
    arr.push(Json::object(obj))
  }
  self.pending_events.clear()
  Json::array(arr).stringify()
}
