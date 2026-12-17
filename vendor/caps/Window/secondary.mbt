///|
/// Secondary OS window specs, traits, and in-memory driver for `Window` (`native+js`).

///|
#derive(Eq, Debug)
pub(all) struct SecondaryWindowSpec {
  id : String
  title : String
  x : Double?
  y : Double?
  width : Double
  height : Double
  screen_id : String?
  resizable : Bool
  closable : Bool
  floating : Bool
  visible : Bool
  window_chrome : String?
  titlebar_style : String
  window_material : String?
  transparent : Bool
  depth_pt : Double?
  spatial_role : String?
}

///|
pub extend SecondaryWindowSpec with Eq::{equal, not_equal}

///|
pub extend SecondaryWindowSpec with @debug.Debug::{to_repr}

///|
pub fn SecondaryWindowSpec::new(
  id : String,
  title~ : String = "",
  x~ : Double? = None,
  y~ : Double? = None,
  width~ : Double = 640.0,
  height~ : Double = 420.0,
  screen_id~ : String? = None,
  resizable~ : Bool = true,
  closable~ : Bool = true,
  floating~ : Bool = false,
  visible~ : Bool = true,
  window_chrome~ : String? = None,
  titlebar_style~ : String = "",
  window_material~ : String? = None,
  transparent~ : Bool = false,
  depth_pt~ : Double? = None,
  spatial_role~ : String? = None,
) -> SecondaryWindowSpec {
  let clean_depth = match depth_pt {
    Some(d) if d > 0.0 => Some(d)
    _ => None
  }
  {
    id,
    title,
    x,
    y,
    width: if width > 0.0 {
      width
    } else {
      640.0
    },
    height: if height > 0.0 {
      height
    } else {
      420.0
    },
    screen_id,
    resizable,
    closable,
    floating,
    visible,
    window_chrome,
    titlebar_style,
    window_material,
    transparent,
    depth_pt: clean_depth,
    spatial_role,
  }
}

///|
fn opt_num_or_none(obj : Map[String, Json], key : String) -> Double? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
/// Parse JSON options passed to `__host.window.openWindow(json)`.
pub fn parse_secondary_window_spec_json(
  json_str : String,
) -> Result[SecondaryWindowSpec, String] {
  let root = @json.parse(json_str) catch {
    err => return Err("invalid secondary window json: \{err}")
  }
  let obj = match root {
    Object(m) => m
    _ => return Err("secondary window spec must be a JSON object")
  }
  let id = match obj.get("id") {
    Some(String(s)) => trim_ascii(s)
    _ => ""
  }
  let title = match obj.get("title") {
    Some(String(s)) => s
    _ => ""
  }
  let x = opt_num_or_none(obj, "x")
  let y = opt_num_or_none(obj, "y")
  let width = match obj.get("width") {
    Some(Number(n, ..)) if n > 0.0 => n
    _ => 640.0
  }
  let height = match obj.get("height") {
    Some(Number(n, ..)) if n > 0.0 => n
    _ => 420.0
  }
  let screen_id = match obj.get("screenId") {
    Some(String(s)) if trim_ascii(s) != "" => Some(s)
    _ => None
  }
  let resizable = match obj.get("resizable") {
    Some(False) => false
    _ => true
  }
  let closable = match obj.get("closable") {
    Some(False) => false
    _ => true
  }
  let floating = match obj.get("floating") {
    Some(True) => true
    _ => false
  }
  let visible = match obj.get("visible") {
    Some(False) => false
    _ => true
  }
  let window_chrome = match obj.get("windowChrome") {
    Some(String(s)) if s != "" => Some(s)
    _ => None
  }
  let titlebar_style = match obj.get("titlebarStyle") {
    Some(String(s)) => s
    _ => ""
  }
  let window_material = match obj.get("windowMaterial") {
    Some(String(s)) if s != "" => Some(s)
    _ => None
  }
  let transparent = match obj.get("transparent") {
    Some(True) => true
    _ => false
  }
  let depth_pt = match opt_num_or_none(obj, "depthPt") {
    Some(d) if d > 0.0 => Some(d)
    _ =>
      match opt_num_or_none(obj, "depth_pt") {
        Some(d) if d > 0.0 => Some(d)
        _ => None
      }
  }
  let spatial_role = match obj.get("spatialRole") {
    Some(String(s)) if trim_ascii(s) != "" => Some(trim_ascii(s))
    _ =>
      match obj.get("spatial_role") {
        Some(String(s)) if trim_ascii(s) != "" => Some(trim_ascii(s))
        _ => None
      }
  }
  Ok({
    id,
    title,
    x,
    y,
    width,
    height,
    screen_id,
    resizable,
    closable,
    floating,
    visible,
    window_chrome,
    titlebar_style,
    window_material,
    transparent,
    depth_pt,
    spatial_role,
  })
}

///|
/// Platform backend trait for multi-display enumeration & secondary OS windows.
pub(open) trait WindowManagerDriver {
  fn list_displays(Self) -> Array[DisplayInfo]
  fn open_window(Self, SecondaryWindowSpec) -> Result[String, String]
  fn close_window(Self, String) -> Bool
  fn set_window_bounds(Self, String, Double, Double, Double, Double) -> Bool
  fn set_window_title(Self, String, String) -> Bool
  fn show_window(Self, String) -> Bool
  fn hide_window(Self, String) -> Bool
  fn focus_window(Self, String) -> Bool
  fn list_windows(Self) -> Array[String]
  fn close_all_secondary(Self) -> Unit
  fn set_content_protection(Self, Int32, Bool) -> Bool = _
  fn set_click_through(Self, Int32, Bool) -> Bool = _
  fn set_app_badge(Self, String) -> Bool = _
  fn set_taskbar_progress(Self, Int32, Double?) -> Bool = _
  fn configure_panel(Self, String, PanelSpec) -> Bool = _
  fn set_hit_test_mode(Self, String, HitTestMode) -> Bool = _
  fn set_quit_interceptor(Self, ((QuitReason) -> QuitDecision)?) -> Bool = _
  fn request_quit(Self, QuitReason) -> QuitDecision = _
}

///|
impl WindowManagerDriver with fn set_content_protection(
  _self,
  _window_id,
  _enabled,
) {
  false
}

///|
impl WindowManagerDriver with fn set_click_through(_self, _window_id, _enabled) {
  false
}

///|
impl WindowManagerDriver with fn set_app_badge(_self, _label) {
  false
}

///|
impl WindowManagerDriver with fn set_taskbar_progress(
  _self,
  _window_id,
  _progress,
) {
  false
}

///|
/// Deterministic in-memory fallback / test `WindowManagerDriver`.
pub struct MemoryWindowManager {
  priv displays : Array[DisplayInfo]
  priv windows : Map[String, SecondaryWindowSpec]
  priv mut next_seq : Int32
  priv allow_secondary : Bool
  priv content_protected : Map[Int32, Bool]
  priv click_through : Map[Int32, Bool]
  priv mut app_badge : String
  priv taskbar_progress : Map[Int32, Double?]
  priv panel_specs : Map[String, PanelSpec]
  priv hit_test_modes : Map[String, HitTestMode]
  priv mut quit_interceptor : ((QuitReason) -> QuitDecision)?
}

///|
pub fn MemoryWindowManager::new(
  displays~ : Array[DisplayInfo] = [],
  allow_secondary~ : Bool = true,
) -> MemoryWindowManager {
  {
    displays: displays.copy(),
    windows: Map([]),
    next_seq: 1,
    allow_secondary,
    content_protected: Map([]),
    click_through: Map([]),
    app_badge: "",
    taskbar_progress: Map([]),
    panel_specs: Map([]),
    hit_test_modes: Map([]),
    quit_interceptor: None,
  }
}

///|
pub fn MemoryWindowManager::single_display(
  width : Double,
  height : Double,
  scale : Double,
  allow_secondary~ : Bool = true,
) -> MemoryWindowManager {
  let w = if width > 0.0 { width } else { 720.0 }
  let h = if height > 0.0 { height } else { 480.0 }
  let sc = if scale > 0.0 && !scale.is_nan() && !scale.is_inf() {
    scale
  } else {
    1.0
  }
  let d : DisplayInfo = {
    id: "primary",
    name: "Primary Display",
    bounds: { x: 0.0, y: 0.0, width: w, height: h, },
    work_area: { x: 0.0, y: 0.0, width: w, height: h, },
    scale_factor: sc,
    primary: true,
    rotation_deg: 0,
  }
  MemoryWindowManager::new(displays=[d], allow_secondary~)
}

///|
pub fn MemoryWindowManager::get_window_spec(
  self : MemoryWindowManager,
  id : String,
) -> SecondaryWindowSpec? {
  self.windows.get(id)
}

///|
pub fn MemoryWindowManager::is_content_protected(
  self : MemoryWindowManager,
  window_id : Int32,
) -> Bool {
  self.content_protected.get(window_id).unwrap_or(false)
}

///|
pub fn MemoryWindowManager::is_click_through(
  self : MemoryWindowManager,
  window_id : Int32,
) -> Bool {
  self.click_through.get(window_id).unwrap_or(false)
}

///|
pub fn MemoryWindowManager::app_badge(self : MemoryWindowManager) -> String {
  self.app_badge
}

///|
pub fn MemoryWindowManager::taskbar_progress(
  self : MemoryWindowManager,
  window_id : Int32,
) -> Double? {
  self.taskbar_progress.get(window_id).unwrap_or(None)
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn list_displays(self) {
  self.displays.copy()
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn open_window(
  self,
  spec,
) {
  if !self.allow_secondary {
    return Err("secondary windows unsupported on this platform")
  }
  let eff_id = if trim_ascii(spec.id) == "" {
    let seq = self.next_seq
    self.next_seq += 1
    "win-\{seq}"
  } else {
    spec.id
  }
  if self.windows.contains(eff_id) {
    return Err("window already open: \{eff_id}")
  }
  self.windows.set(eff_id, { ..spec, id: eff_id, })
  Ok(eff_id)
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn close_window(
  self,
  id,
) {
  let had = self.windows.contains(id)
  ignore(self.windows.remove(id))
  had
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn set_window_bounds(
  self,
  id,
  x,
  y,
  w,
  h,
) {
  match self.windows.get(id) {
    Some(spec) => {
      let nw = if w > 0.0 { w } else { spec.width }
      let nh = if h > 0.0 { h } else { spec.height }
      self.windows.set(id, {
        ..spec,
        x: Some(x),
        y: Some(y),
        width: nw,
        height: nh,
      })
      true
    }
    None => false
  }
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn set_window_title(
  self,
  id,
  title,
) {
  match self.windows.get(id) {
    Some(spec) => {
      self.windows.set(id, { ..spec, title, })
      true
    }
    None => false
  }
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn show_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(spec) => {
      self.windows.set(id, { ..spec, visible: true, })
      true
    }
    None => false
  }
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn hide_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(spec) => {
      self.windows.set(id, { ..spec, visible: false, })
      true
    }
    None => false
  }
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn focus_window(
  self,
  id,
) {
  self.windows.contains(id)
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn list_windows(self) {
  let out : Array[String] = []
  self.windows.each(fn(k, _v) { out.push(k) })
  out
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn close_all_secondary(
  self,
) {
  self.windows.clear()
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn set_content_protection(
  self,
  window_id,
  enabled,
) {
  self.content_protected.set(window_id, enabled)
  true
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn set_click_through(
  self,
  window_id,
  enabled,
) {
  self.click_through.set(window_id, enabled)
  true
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn set_app_badge(
  self,
  label,
) {
  self.app_badge = label
  true
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn set_taskbar_progress(
  self,
  window_id,
  progress,
) {
  match progress {
    Some(v) => {
      if v.is_nan() || v.is_inf() {
        return false
      }
      let clamped = if v < 0.0 { 0.0 } else if v > 1.0 { 1.0 } else { v }
      self.taskbar_progress.set(window_id, Some(clamped))
      true
    }
    None => {
      ignore(self.taskbar_progress.remove(window_id))
      true
    }
  }
}

///|
pub extend MemoryWindowManager with WindowManagerDriver::{
  list_displays,
  open_window,
  close_window,
  set_window_bounds,
  set_window_title,
  show_window,
  hide_window,
  focus_window,
  list_windows,
  close_all_secondary,
  set_content_protection,
  set_click_through,
  set_app_badge,
  set_taskbar_progress,
  configure_panel,
  set_hit_test_mode,
  set_quit_interceptor,
  request_quit,
}
