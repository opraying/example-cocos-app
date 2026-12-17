///|
/// Window bounds & mode persistence with multi-display `fit_on_displays` recovery.

///|
#derive(Eq, Debug)
pub(all) enum WindowMode {
  Normal
  Maximized
  FullScreen
}

///|
pub fn WindowMode::to_wire_string(self : WindowMode) -> String {
  match self {
    Normal => "normal"
    Maximized => "maximized"
    FullScreen => "fullScreen"
  }
}

///|
pub fn WindowMode::from_wire_string(raw : String) -> WindowMode {
  match raw.trim().to_owned() {
    "maximized" => Maximized
    "fullScreen" | "fullscreen" => FullScreen
    _ => Normal
  }
}

///|
pub impl Show for WindowMode with fn output(self, logger) {
  logger.write_string(self.to_wire_string())
}

///|
#derive(Eq, Debug)
pub(all) struct WindowPlacement {
  mode : WindowMode
  bounds : DisplayRect
}

///|
pub fn WindowPlacement::new(
  mode : WindowMode,
  bounds : DisplayRect,
) -> WindowPlacement {
  { mode, bounds, }
}

///|
pub fn WindowPlacement::with_bounds(
  self : WindowPlacement,
  bounds : DisplayRect,
) -> WindowPlacement {
  { ..self, bounds, }
}

///|
const GRAB_WIDTH : Double = 100.0

///|
const GRAB_HEIGHT : Double = 20.0

///|
const TITLE_STRIP_HEIGHT : Double = 40.0

///|
fn is_finite_positive(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && v > 0.0
}

///|
fn is_finite_num(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn rect_intersect(a : DisplayRect, b : DisplayRect) -> DisplayRect? {
  let left = if a.x > b.x { a.x } else { b.x }
  let top = if a.y > b.y { a.y } else { b.y }
  let right = if a.x + a.width < b.x + b.width {
    a.x + a.width
  } else {
    b.x + b.width
  }
  let bottom = if a.y + a.height < b.y + b.height {
    a.y + a.height
  } else {
    b.y + b.height
  }
  if right > left && bottom > top {
    Some({ x: left, y: top, width: right - left, height: bottom - top, })
  } else {
    None
  }
}

///|
fn is_grabbable(bounds : DisplayRect, area : DisplayRect) -> Bool {
  let strip_h = if bounds.height < TITLE_STRIP_HEIGHT {
    bounds.height
  } else {
    TITLE_STRIP_HEIGHT
  }
  let strip : DisplayRect = {
    x: bounds.x,
    y: bounds.y,
    width: bounds.width,
    height: strip_h,
  }
  match rect_intersect(strip, area) {
    None => false
    Some(on) => {
      let min_w = if GRAB_WIDTH < strip.width {
        GRAB_WIDTH
      } else {
        strip.width
      }
      let min_h = if GRAB_HEIGHT < strip.height {
        GRAB_HEIGHT
      } else {
        strip.height
      }
      on.width >= min_w && on.height >= min_h
    }
  }
}

///|
/// Ensure saved bounds remain grabbable (>= 100x20 pt of top 40pt title strip) on at least one
/// display's `work_area`. Otherwise center & clamp on the primary (or first) display's `work_area`.
pub fn WindowPlacement::fit_on_displays(
  self : WindowPlacement,
  displays : Array[DisplayInfo],
) -> WindowPlacement {
  let b = self.bounds
  let sized = is_finite_positive(b.width) &&
    is_finite_positive(b.height) &&
    is_finite_num(b.x) &&
    is_finite_num(b.y)
  if sized {
    for d in displays {
      if is_grabbable(b, d.work_area) {
        return self
      }
    }
  }
  let display = match find_primary_display(displays) {
    Some(d) => d
    None => return self
  }
  let area = display.work_area
  let w = if is_finite_positive(b.width) && b.width < area.width {
    b.width
  } else {
    area.width
  }
  let h = if is_finite_positive(b.height) && b.height < area.height {
    b.height
  } else {
    area.height
  }
  let x = area.x + (area.width - w) / 2.0
  let y = area.y + (area.height - h) / 2.0
  self.with_bounds({ x, y, width: w, height: h, })
}

///|
pub fn WindowPlacement::to_json_string(self : WindowPlacement) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("mode", Json::string(self.mode.to_wire_string()))
  obj.set("bounds", encode_rect_json(self.bounds))
  Json::object(obj).stringify()
}

///|
pub fn WindowPlacement::from_json_string(
  raw : String,
) -> WindowPlacement raise WindowDisplayError {
  let root = parse_json_root(raw)
  let obj = match root {
    Object(m) => m
    _ => raise InvalidJson("WindowPlacement must be a JSON object")
  }
  let mode = match obj.get("mode") {
    Some(String(s)) => WindowMode::from_wire_string(s)
    None | Some(Null) => WindowMode::Normal
    _ => raise InvalidJson("WindowPlacement.mode must be a string")
  }
  let bounds = decode_rect_json(obj.get("bounds"))
  { mode, bounds, }
}

///|
/// StateKey-based persistence store backed by host KV hooks.
pub struct WindowStateStore {
  priv kv_get : (String) -> String?
  priv kv_set : (String, String) -> Unit
  priv key_prefix : String
}

///|
pub fn WindowStateStore::new(
  kv_get : (String) -> String?,
  kv_set : (String, String) -> Unit,
  key_prefix~ : String = "app.window_state.",
) -> WindowStateStore {
  { kv_get, kv_set, key_prefix, }
}

///|
pub fn WindowStateStore::in_memory() -> WindowStateStore {
  let mem : Map[String, String] = Map([])
  WindowStateStore::new(fn(k) { mem.get(k) }, fn(k, v) { mem.set(k, v) })
}

///|
pub fn WindowStateStore::save(
  self : WindowStateStore,
  state_key : String,
  placement : WindowPlacement,
) -> Unit {
  if state_key == "" {
    return
  }
  (self.kv_set)(self.key_prefix + state_key, placement.to_json_string())
}

///|
pub fn WindowStateStore::load_fitted(
  self : WindowStateStore,
  state_key : String,
  displays : Array[DisplayInfo],
) -> WindowPlacement? {
  if state_key == "" {
    return None
  }
  match (self.kv_get)(self.key_prefix + state_key) {
    None | Some("") => None
    Some(raw) =>
      try {
        let p = WindowPlacement::from_json_string(raw)
        Some(p.fit_on_displays(displays))
      } catch {
        _ => None
      }
  }
}
