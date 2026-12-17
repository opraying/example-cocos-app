///|
/// Window Model v2 specifications.

///|
#derive(Eq, Debug)
pub(all) enum WindowKind {
  Normal
  Dialog
  Panel
  Popup
  Overlay
}

///|
pub fn WindowKind::to_wire_string(self : WindowKind) -> String {
  match self {
    Normal => "normal"
    Dialog => "dialog"
    Panel => "panel"
    Popup => "popup"
    Overlay => "overlay"
  }
}

///|
pub fn WindowKind::from_wire_string(raw : String) -> WindowKind {
  match raw.trim().to_owned().to_lower() {
    "dialog" => Dialog
    "panel" => Panel
    "popup" => Popup
    "overlay" => Overlay
    _ => Normal
  }
}

///|
pub impl Show for WindowKind with fn output(self, logger) {
  logger.write_string(self.to_wire_string())
}

///|
#derive(Eq, Debug)
pub(all) enum WindowPointerEvents {
  Auto
  None
  Painted
}

///|
pub fn WindowPointerEvents::to_wire_string(
  self : WindowPointerEvents,
) -> String {
  match self {
    Auto => "auto"
    None => "none"
    Painted => "painted"
  }
}

///|
pub fn WindowPointerEvents::from_wire_string(
  raw : String,
) -> WindowPointerEvents {
  match raw.trim().to_owned().to_lower() {
    "none" => None
    "painted" => Painted
    _ => Auto
  }
}

///|
pub impl Show for WindowPointerEvents with fn output(self, logger) {
  logger.write_string(self.to_wire_string())
}

///|
#derive(Eq, Debug)
pub(all) enum TitleBarStyle {
  Default
  Hidden
  Frameless
}

///|
pub fn TitleBarStyle::to_wire_string(self : TitleBarStyle) -> String {
  match self {
    Default => "default"
    Hidden => "hidden"
    Frameless => "frameless"
  }
}

///|
pub fn TitleBarStyle::from_wire_string(raw : String) -> TitleBarStyle {
  match raw.trim().to_owned().to_lower() {
    "hidden" => Hidden
    "frameless" | "transparent" => Frameless
    _ => Default
  }
}

///|
pub impl Show for TitleBarStyle with fn output(self, logger) {
  logger.write_string(self.to_wire_string())
}

///|
#derive(Eq, Debug)
pub(all) struct WindowSpecV2 {
  id : String
  kind : WindowKind
  parent_id : String?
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
  titlebar_style : TitleBarStyle
  window_material : String?
  transparent : Bool
  pointer_events : WindowPointerEvents
  non_activating : Bool
  hide_on_blur : Bool
  all_workspaces : Bool
  skip_taskbar : Bool
  state_key : String?
  traffic_lights_offset : (Double, Double)?
  fit_content : Bool
  flyout : FlyoutSpec?
}

///|
pub fn WindowSpecV2::new(
  id : String,
  kind~ : WindowKind = Normal,
  parent_id~ : String? = None,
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
  titlebar_style~ : TitleBarStyle = Default,
  window_material~ : String? = None,
  transparent~ : Bool = false,
  pointer_events~ : WindowPointerEvents = Auto,
  non_activating~ : Bool = false,
  hide_on_blur~ : Bool = false,
  all_workspaces~ : Bool = false,
  skip_taskbar~ : Bool = false,
  state_key~ : String? = None,
  traffic_lights_offset~ : (Double, Double)? = None,
  fit_content~ : Bool = false,
  flyout~ : FlyoutSpec? = None,
) -> WindowSpecV2 {
  let eff_non_activating = non_activating || kind == Panel || kind == Overlay
  let eff_floating = floating ||
    kind == Panel ||
    kind == Popup ||
    kind == Overlay
  let eff_skip_taskbar = skip_taskbar ||
    kind == Panel ||
    kind == Popup ||
    kind == Overlay
  {
    id,
    kind,
    parent_id,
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
    floating: eff_floating,
    visible,
    window_chrome,
    titlebar_style,
    window_material,
    transparent,
    pointer_events,
    non_activating: eff_non_activating,
    hide_on_blur,
    all_workspaces,
    skip_taskbar: eff_skip_taskbar,
    state_key,
    traffic_lights_offset,
    fit_content,
    flyout,
  }
}

///|
pub fn WindowSpecV2::to_secondary_spec(
  self : WindowSpecV2,
) -> SecondaryWindowSpec {
  let tb_str = match self.titlebar_style {
    Default => ""
    Hidden => "hidden"
    Frameless => "transparent"
  }
  SecondaryWindowSpec::new(
    self.id,
    title=self.title,
    x=self.x,
    y=self.y,
    width=self.width,
    height=self.height,
    screen_id=self.screen_id,
    resizable=self.resizable,
    closable=self.closable,
    floating=self.floating,
    visible=self.visible,
    window_chrome=self.window_chrome,
    titlebar_style=tb_str,
    window_material=self.window_material,
    transparent=self.transparent || self.pointer_events == Painted,
  )
}

///|
pub fn WindowSpecV2::from_secondary_spec(
  spec : SecondaryWindowSpec,
  kind~ : WindowKind = Normal,
  pointer_events~ : WindowPointerEvents = Auto,
  state_key~ : String? = None,
) -> WindowSpecV2 {
  WindowSpecV2::new(
    spec.id,
    kind~,
    title=spec.title,
    x=spec.x,
    y=spec.y,
    width=spec.width,
    height=spec.height,
    screen_id=spec.screen_id,
    resizable=spec.resizable,
    closable=spec.closable,
    floating=spec.floating,
    visible=spec.visible,
    window_chrome=spec.window_chrome,
    titlebar_style=TitleBarStyle::from_wire_string(spec.titlebar_style),
    window_material=spec.window_material,
    transparent=spec.transparent,
    pointer_events~,
    state_key~,
  )
}

///|
pub fn parse_window_spec_v2_json(
  json_str : String,
) -> Result[WindowSpecV2, String] {
  let base = match parse_secondary_window_spec_json(json_str) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let parsed : Result[Json, _] = Ok(@json.parse(json_str)) catch { e => Err(e) }
  let obj = match parsed {
    Ok(Object(m)) => m
    _ => return Err("window spec v2 must be a JSON object")
  }
  let kind = match obj.get("kind") {
    Some(String(s)) => WindowKind::from_wire_string(s)
    _ => WindowKind::Normal
  }
  let parent_id = match obj.get("parentId") {
    Some(String(s)) if s != "" => Some(s)
    _ => None
  }
  let pointer_events = match obj.get("pointerEvents") {
    Some(String(s)) => WindowPointerEvents::from_wire_string(s)
    _ => WindowPointerEvents::Auto
  }
  let non_activating = match obj.get("nonActivating") {
    Some(True) => true
    _ => false
  }
  let hide_on_blur = match obj.get("hideOnBlur") {
    Some(True) => true
    _ => false
  }
  let all_workspaces = match obj.get("allWorkspaces") {
    Some(True) => true
    _ => false
  }
  let skip_taskbar = match obj.get("skipTaskbar") {
    Some(True) => true
    _ => false
  }
  let state_key = match obj.get("stateKey") {
    Some(String(s)) if s != "" => Some(s)
    _ => None
  }
  let fit_content = match obj.get("fitContent") {
    Some(True) => true
    _ => false
  }
  Ok(
    WindowSpecV2::new(
      base.id,
      kind~,
      parent_id~,
      title=base.title,
      x=base.x,
      y=base.y,
      width=base.width,
      height=base.height,
      screen_id=base.screen_id,
      resizable=base.resizable,
      closable=base.closable,
      floating=base.floating,
      visible=base.visible,
      window_chrome=base.window_chrome,
      titlebar_style=TitleBarStyle::from_wire_string(base.titlebar_style),
      window_material=base.window_material,
      transparent=base.transparent,
      pointer_events~,
      non_activating~,
      hide_on_blur~,
      all_workspaces~,
      skip_taskbar~,
      state_key~,
      fit_content~,
    ),
  )
}

///|
/// Inclusive hit-test over painted surface rects used by `WindowPointerEvents::Painted`.
pub fn rects_contain_point(
  rects : Array[DisplayRect],
  x : Double,
  y : Double,
) -> Bool {
  for r in rects {
    if r.width > 0.0 &&
      r.height > 0.0 &&
      x >= r.x &&
      x < r.x + r.width &&
      y >= r.y &&
      y < r.y + r.height {
      return true
    }
  }
  false
}

///|
/// Resolve initial screen bounds for `WindowSpecV2`, preferring `FlyoutSpec`
/// placement when present, otherwise saved `state_key` fitted to `displays`,
/// otherwise explicit `(x, y, width, height)` centered in primary work area.
pub fn WindowSpecV2::resolve_bounds(
  self : WindowSpecV2,
  displays : Array[DisplayInfo],
  state_store~ : WindowStateStore? = None,
) -> DisplayRect {
  match self.flyout {
    Some(fly) => {
      let wa = work_area_for_anchor(fly.anchor, displays)
      return fly.place(wa).bounds
    }
    None => ()
  }
  match (self.state_key, state_store) {
    (Some(key), Some(store)) =>
      match store.load_fitted(key, displays) {
        Some(placed) => return placed.bounds
        None => ()
      }
    _ => ()
  }
  let wa = primary_work_area(displays)
  match (self.x, self.y) {
    (Some(x), Some(y)) => { x, y, width: self.width, height: self.height, }
    _ => centered_in_work_area(self.width, self.height, wa)
  }
}

///|
/// Extended Window Model v2 host trait supporting `Panel`/flyout/pointer-events/fitContent.
pub(open) trait WindowV2Driver {
  fn open_window_v2(Self, WindowSpecV2) -> Result[String, String]
  fn set_window_pointer_events(Self, String, WindowPointerEvents) -> Bool
  fn update_painted_rects(Self, String, Array[DisplayRect]) -> Bool
  fn fit_window_content(Self, String, Double, Double) -> Bool
}
