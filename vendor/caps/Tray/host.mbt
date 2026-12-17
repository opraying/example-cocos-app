///|
/// Portable `Tray` host coordinator & driver trait (`native+js`, zero FFI).

///|
/// Platform system tray backend trait (macOS `SystemTrayItem`, Windows
/// `Shellapi.TrayIcon`, Linux `StatusNotifierItem`, or noop/test drivers).
pub(open) trait TrayDriver {
  fn is_supported(Self) -> Bool
  fn create(Self, String, String, String, String?, (TrayEvent) -> Unit) -> Result[
    Unit,
    String,
  ]
  fn set_title(Self, String, String) -> Result[Unit, String]
  fn set_tooltip(Self, String, String) -> Result[Unit, String]
  fn set_icon_name(Self, String, String?) -> Result[Unit, String]
  fn set_icon_rgba8(Self, String, Int32, Int32, Bytes) -> Result[Unit, String]
  fn set_status(Self, String, TrayStatus) -> Result[Unit, String]
  fn set_menu(Self, String, Array[TrayMenuItem], (String) -> Unit) -> Result[
    Unit,
    String,
  ]
  fn set_visible(Self, String, Bool) -> Result[Unit, String]
  fn destroy(Self, String) -> Unit
  fn destroy_all(Self) -> Unit
}

///|
/// Fallback driver for unsupported targets (iOS, Android, headless Linux, Web).
pub struct NoopTrayDriver(Unit)

///|
pub fn NoopTrayDriver::new() -> NoopTrayDriver {
  NoopTrayDriver(())
}

///|
pub impl TrayDriver for NoopTrayDriver with fn is_supported(_self) {
  false
}

///|
pub impl TrayDriver for NoopTrayDriver with fn create(
  _self,
  _id,
  _title,
  _tooltip,
  _icon_name,
  _on_event,
) {
  Err("system tray unsupported on this platform")
}

///|
pub impl TrayDriver for NoopTrayDriver with fn set_title(_self, _id, _title) {
  Err("system tray unsupported on this platform")
}

///|
pub impl TrayDriver for NoopTrayDriver with fn set_tooltip(_self, _id, _tooltip) {
  Err("system tray unsupported on this platform")
}

///|
pub impl TrayDriver for NoopTrayDriver with fn set_icon_name(
  _self,
  _id,
  _icon_name,
) {
  Err("system tray unsupported on this platform")
}

///|
pub impl TrayDriver for NoopTrayDriver with fn set_icon_rgba8(
  _self,
  _id,
  _w,
  _h,
  _rgba,
) {
  Err("system tray unsupported on this platform")
}

///|
pub impl TrayDriver for NoopTrayDriver with fn set_status(_self, _id, _status) {
  Err("system tray unsupported on this platform")
}

///|
pub impl TrayDriver for NoopTrayDriver with fn set_menu(
  _self,
  _id,
  _items,
  _on_click,
) {
  Err("system tray unsupported on this platform")
}

///|
pub impl TrayDriver for NoopTrayDriver with fn set_visible(_self, _id, _visible) {
  Err("system tray unsupported on this platform")
}

///|
pub impl TrayDriver for NoopTrayDriver with fn destroy(_self, _id) {
  ()
}

///|
pub impl TrayDriver for NoopTrayDriver with fn destroy_all(_self) {
  ()
}

///|
priv struct MemTrayEntry {
  mut spec : TraySpec
  on_tray_event : (TrayEvent) -> Unit
  mut on_item_click : ((String) -> Unit)?
}

///|
/// Deterministic in-memory tray driver for unit tests & session verification.
pub struct MemoryTrayDriver {
  priv entries : Map[String, MemTrayEntry]
  priv supported : Bool
}

///|
pub fn MemoryTrayDriver::new(supported~ : Bool = true) -> MemoryTrayDriver {
  { entries: Map([]), supported, }
}

///|
pub fn MemoryTrayDriver::active_count(self : MemoryTrayDriver) -> Int32 {
  self.entries.length()
}

///|
/// Ids of the trays the driver currently shows.
pub fn MemoryTrayDriver::tray_ids(self : MemoryTrayDriver) -> Array[String] {
  self.entries.keys().collect()
}

///|
pub fn MemoryTrayDriver::simulate_item_click(
  self : MemoryTrayDriver,
  tray_id : String,
  item_id : String,
) -> Bool {
  match self.entries.get(tray_id) {
    Some(entry) =>
      match entry.on_item_click {
        Some(cb) => {
          cb(item_id)
          true
        }
        None => false
      }
    None => false
  }
}

///|
pub fn MemoryTrayDriver::simulate_activate(
  self : MemoryTrayDriver,
  tray_id : String,
  x : Double,
  y : Double,
) -> Bool {
  match self.entries.get(tray_id) {
    Some(entry) => {
      (entry.on_tray_event)(TrayEvent::TrayActivate(x~, y~))
      true
    }
    None => false
  }
}

///|
pub impl TrayDriver for MemoryTrayDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl TrayDriver for MemoryTrayDriver with fn create(
  self,
  id,
  title,
  tooltip,
  icon_name,
  on_tray_event,
) {
  if !self.supported {
    return Err("system tray unsupported on this platform")
  }
  self.entries.set(id, {
    spec: {
      id,
      title,
      tooltip,
      icon_name,
      status: TrayStatus::Active,
      menu: [],
    },
    on_tray_event,
    on_item_click: None,
  })
  Ok(())
}

///|
pub impl TrayDriver for MemoryTrayDriver with fn set_title(self, id, title) {
  match self.entries.get(id) {
    Some(e) => {
      e.spec = { ..e.spec, title, }
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl TrayDriver for MemoryTrayDriver with fn set_tooltip(self, id, tooltip) {
  match self.entries.get(id) {
    Some(e) => {
      e.spec = { ..e.spec, tooltip, }
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl TrayDriver for MemoryTrayDriver with fn set_icon_name(
  self,
  id,
  icon_name,
) {
  match self.entries.get(id) {
    Some(e) => {
      e.spec = { ..e.spec, icon_name, }
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl TrayDriver for MemoryTrayDriver with fn set_icon_rgba8(
  self,
  id,
  w,
  h,
  rgba,
) {
  if w <= 0 || h <= 0 || rgba.length() < w * h * 4 {
    return Err("invalid RGBA8 tray icon dimensions")
  }
  match self.entries.get(id) {
    Some(_) => Ok(())
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl TrayDriver for MemoryTrayDriver with fn set_status(self, id, status) {
  match self.entries.get(id) {
    Some(e) => {
      e.spec = { ..e.spec, status, }
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl TrayDriver for MemoryTrayDriver with fn set_menu(
  self,
  id,
  items,
  on_item_click,
) {
  match self.entries.get(id) {
    Some(e) => {
      e.spec = { ..e.spec, menu: items.copy(), }
      e.on_item_click = Some(on_item_click)
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl TrayDriver for MemoryTrayDriver with fn set_visible(self, id, _visible) {
  match self.entries.get(id) {
    Some(_) => Ok(())
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl TrayDriver for MemoryTrayDriver with fn destroy(self, id) {
  ignore(self.entries.remove(id))
}

///|
pub impl TrayDriver for MemoryTrayDriver with fn destroy_all(self) {
  self.entries.clear()
}

///|
/// Session-scoped tray coordinator used by `HermesSession`.
pub struct TrayHost {
  priv driver : &TrayDriver
  priv trays : Map[String, TraySpec]
  priv pending_events : Array[(String, TrayEvent)]
}

///|
pub fn TrayHost::new(driver : &TrayDriver) -> TrayHost {
  { driver, trays: Map([]), pending_events: [], }
}

///|
pub fn TrayHost::is_supported(self : TrayHost) -> Bool {
  self.driver.is_supported()
}

///|
pub fn TrayHost::create(
  self : TrayHost,
  id : String,
  title~ : String = "",
  tooltip~ : String = "",
  icon_name~ : String? = None,
) -> Result[Unit, String] {
  let clean_id = trim_ascii(id)
  if clean_id == "" {
    return Err("tray id must be non-empty")
  }
  if self.trays.contains(clean_id) {
    self.driver.destroy(clean_id)
    ignore(self.trays.remove(clean_id))
  }
  let events = self.pending_events
  match
    self.driver.create(clean_id, title, tooltip, icon_name, fn(ev) {
      events.push((clean_id, ev))
    }) {
    Ok(_) => {
      self.trays.set(clean_id, {
        id: clean_id,
        title,
        tooltip,
        icon_name,
        status: TrayStatus::Active,
        menu: [],
      })
      Ok(())
    }
    Err(e) => Err(e)
  }
}

///|
pub fn TrayHost::set_title(
  self : TrayHost,
  id : String,
  title : String,
) -> Result[Unit, String] {
  match self.trays.get(id) {
    Some(spec) =>
      match self.driver.set_title(id, title) {
        Ok(_) => {
          self.trays.set(id, { ..spec, title, })
          Ok(())
        }
        Err(e) => Err(e)
      }
    None => Err("tray not found: \{id}")
  }
}

///|
pub fn TrayHost::set_tooltip(
  self : TrayHost,
  id : String,
  tooltip : String,
) -> Result[Unit, String] {
  match self.trays.get(id) {
    Some(spec) =>
      match self.driver.set_tooltip(id, tooltip) {
        Ok(_) => {
          self.trays.set(id, { ..spec, tooltip, })
          Ok(())
        }
        Err(e) => Err(e)
      }
    None => Err("tray not found: \{id}")
  }
}

///|
pub fn TrayHost::set_icon_name(
  self : TrayHost,
  id : String,
  icon_name : String?,
) -> Result[Unit, String] {
  match self.trays.get(id) {
    Some(spec) =>
      match self.driver.set_icon_name(id, icon_name) {
        Ok(_) => {
          self.trays.set(id, { ..spec, icon_name, })
          Ok(())
        }
        Err(e) => Err(e)
      }
    None => Err("tray not found: \{id}")
  }
}

///|
pub fn TrayHost::set_icon_rgba8(
  self : TrayHost,
  id : String,
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> Result[Unit, String] {
  if !self.trays.contains(id) {
    return Err("tray not found: \{id}")
  }
  self.driver.set_icon_rgba8(id, width, height, rgba)
}

///|
pub fn TrayHost::set_status(
  self : TrayHost,
  id : String,
  status : TrayStatus,
) -> Result[Unit, String] {
  match self.trays.get(id) {
    Some(spec) =>
      match self.driver.set_status(id, status) {
        Ok(_) => {
          self.trays.set(id, { ..spec, status, })
          Ok(())
        }
        Err(e) => Err(e)
      }
    None => Err("tray not found: \{id}")
  }
}

///|
fn TrayHost::apply_menu_internal(
  self : TrayHost,
  id : String,
  items : Array[TrayMenuItem],
) -> Result[Unit, String] {
  let host = self
  self.driver.set_menu(id, items, fn(clicked_id) {
    match host.trays.get(id) {
      Some(cur_spec) => {
        let checked_state = try {
          let (next_menu, next_checked) = toggle_tray_item(
            cur_spec.menu,
            clicked_id,
          )
          if !(next_checked is None) {
            host.trays.set(id, { ..cur_spec, menu: next_menu, })
            ignore(host.apply_menu_internal(id, next_menu))
          }
          next_checked
        } catch {
          _ => None
        }
        host.pending_events.push(
          (id, TrayEvent::Click(item_id=clicked_id, checked=checked_state)),
        )
      }
      None => ()
    }
  })
}

///|
pub fn TrayHost::set_menu(
  self : TrayHost,
  id : String,
  items : Array[TrayMenuItem],
) -> Result[Unit, String] {
  let spec = match self.trays.get(id) {
    Some(s) => s
    None => return Err("tray not found: \{id}")
  }
  validate_tray_menu(items) catch {
    err => return Err("invalid tray menu: \{err}")
  }
  match self.apply_menu_internal(id, items) {
    Ok(_) => {
      self.trays.set(id, { ..spec, menu: items.copy(), })
      Ok(())
    }
    Err(e) => Err(e)
  }
}

///|
pub fn TrayHost::set_menu_json(
  self : TrayHost,
  id : String,
  json_str : String,
) -> Result[Unit, String] {
  let items = parse_tray_menu_json(json_str) catch {
    err => return Err("invalid tray menu json: \{err}")
  }
  self.set_menu(id, items)
}

///|
pub fn TrayHost::set_visible(
  self : TrayHost,
  id : String,
  visible : Bool,
) -> Result[Unit, String] {
  if !self.trays.contains(id) {
    return Err("tray not found: \{id}")
  }
  self.driver.set_visible(id, visible)
}

///|
pub fn TrayHost::destroy(self : TrayHost, id : String) -> Bool {
  let had = self.trays.contains(id)
  self.driver.destroy(id)
  ignore(self.trays.remove(id))
  had
}

///|
pub fn TrayHost::destroy_all(self : TrayHost) -> Unit {
  self.driver.destroy_all()
  self.trays.clear()
  self.pending_events.clear()
}

///|
pub fn TrayHost::list_ids(self : TrayHost) -> Array[String] {
  let out : Array[String] = []
  self.trays.each(fn(k, _v) { out.push(k) })
  out
}

///|
pub fn TrayHost::get_spec(self : TrayHost, id : String) -> TraySpec? {
  self.trays.get(id)
}

///|
pub fn TrayHost::has_pending_events(self : TrayHost) -> Bool {
  self.pending_events.length() > 0
}

///|
/// Remove and return the pending events with the tray id each came from.
pub fn TrayHost::take_events(self : TrayHost) -> Array[(String, TrayEvent)] {
  let out = self.pending_events.copy()
  self.pending_events.clear()
  out
}

///|
pub fn TrayHost::poll_events_json(self : TrayHost) -> String {
  if self.pending_events.length() == 0 {
    return "[]"
  }
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < self.pending_events.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let (tray_id, ev) = self.pending_events[i]
    let inner = serialize_tray_event_json(ev)
    let id_json = Json::string(tray_id).stringify()
    sb.write_string("{\"trayId\":")
    sb.write_string(id_json)
    if inner.length() > 1 {
      sb.write_char(',')
      sb.write_string(inner.unsafe_substring(start=1, end=inner.length()))
    } else {
      sb.write_char('}')
    }
  }
  sb.write_char(']')
  self.pending_events.clear()
  sb.to_string()
}
