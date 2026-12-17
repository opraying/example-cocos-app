///|
/// Portable Splash Screen hold/hide, System Bars styling, User Screenshot
/// Detection, and Foldable Posture / Hinge Geometry capabilities for
/// `caps/device` (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Foreground icon/content contrast style for OS system bars (status bar and
/// navigation bar).
#derive(Eq, Debug)
pub(all) enum SystemBarStyle {
  Auto
  LightContent
  DarkContent
}

///|
/// Returns the stable wire string name for a `SystemBarStyle`.
pub fn SystemBarStyle::wire_name(self : SystemBarStyle) -> String {
  match self {
    Auto => "auto"
    LightContent => "light_content"
    DarkContent => "dark_content"
  }
}

///|
/// Parses a wire string name into a `SystemBarStyle`.
pub fn SystemBarStyle::from_wire_name(name : String) -> SystemBarStyle? {
  match name {
    "auto" => Some(Auto)
    "light_content" | "lightContent" => Some(LightContent)
    "dark_content" | "darkContent" => Some(DarkContent)
    _ => None
  }
}

///|
/// Configuration for status bar and navigation bar visibility, style, and tint.
#derive(Eq, Debug)
pub(all) struct SystemBarsSpec {
  style : SystemBarStyle
  hide_status_bar : Bool
  hide_navigation_bar : Bool
  status_bar_color_hex : String?
  nav_bar_color_hex : String?
}

///|
/// Creates a `SystemBarsSpec` with optional defaults (`Auto`, both bars visible).
pub fn SystemBarsSpec::new(
  style~ : SystemBarStyle = Auto,
  hide_status_bar~ : Bool = false,
  hide_navigation_bar~ : Bool = false,
  status_bar_color_hex~ : String? = None,
  nav_bar_color_hex~ : String? = None,
) -> SystemBarsSpec {
  {
    style,
    hide_status_bar,
    hide_navigation_bar,
    status_bar_color_hex,
    nav_bar_color_hex,
  }
}

///|
/// Returns the default `SystemBarsSpec` (`Auto`, both bars visible, no custom colors).
pub fn SystemBarsSpec::default() -> SystemBarsSpec {
  SystemBarsSpec::new()
}

///|
/// Event emitted when the user captures a system screenshot.
#derive(Eq, Debug)
pub(all) struct ScreenshotEvent {
  timestamp_ms : Int64
  display_id : Int32
}

///|
/// Creates a `ScreenshotEvent`.
pub fn ScreenshotEvent::new(
  timestamp_ms~ : Int64 = 0L,
  display_id~ : Int32 = 0,
) -> ScreenshotEvent {
  { timestamp_ms, display_id, }
}

///|
/// Physical hinge posture of a foldable or dual-screen device.
#derive(Eq, Debug)
pub(all) enum DevicePosture {
  Flat
  Tabletop
  Book
  HalfOpened
}

///|
/// Returns the stable wire string name for a `DevicePosture`.
pub fn DevicePosture::wire_name(self : DevicePosture) -> String {
  match self {
    Flat => "flat"
    Tabletop => "tabletop"
    Book => "book"
    HalfOpened => "half_opened"
  }
}

///|
/// Parses a wire string name into a `DevicePosture`.
pub fn DevicePosture::from_wire_name(name : String) -> DevicePosture? {
  match name {
    "flat" => Some(Flat)
    "tabletop" => Some(Tabletop)
    "book" => Some(Book)
    "half_opened" | "halfOpened" => Some(HalfOpened)
    _ => None
  }
}

///|
/// Snapshot of foldable device posture and hinge geometry.
#derive(Eq, Debug)
pub(all) struct FoldFeatureInfo {
  posture : DevicePosture
  hinge_rect : ExclusionRect?
  is_separating : Bool
  occlusion_type : String
}

///|
/// Creates a `FoldFeatureInfo` value.
pub fn FoldFeatureInfo::new(
  posture~ : DevicePosture = Flat,
  hinge_rect~ : ExclusionRect? = None,
  is_separating~ : Bool = false,
  occlusion_type~ : String = "none",
) -> FoldFeatureInfo {
  { posture, hinge_rect, is_separating, occlusion_type, }
}

///|
/// Returns the default flat, non-foldable `FoldFeatureInfo`.
pub fn FoldFeatureInfo::flat() -> FoldFeatureInfo {
  FoldFeatureInfo::new()
}

// ============================================================================
// Defaulted DeviceDriver implementations (honest no-op / Flat / false)
// ============================================================================

///|
impl DeviceDriver with fn hold_splash_screen(_self) {
  false
}

///|
impl DeviceDriver with fn hide_splash_screen(_self) {
  false
}

///|
impl DeviceDriver with fn is_splash_held(_self) {
  false
}

///|
impl DeviceDriver with fn set_system_bars(_self, _spec) {
  false
}

///|
impl DeviceDriver with fn system_bars(_self) {
  SystemBarsSpec::default()
}

///|
impl DeviceDriver with fn on_user_screenshot(_self, _cb) {
  -1
}

///|
impl DeviceDriver with fn off_user_screenshot(_self, _id) {
  false
}

///|
impl DeviceDriver with fn fold_info(_self) {
  FoldFeatureInfo::flat()
}

///|
impl DeviceDriver with fn on_fold_change(_self, _cb) {
  -1
}

///|
impl DeviceDriver with fn off_fold_change(_self, _id) {
  false
}

// ============================================================================
// MemoryDeviceDriver state & implementation
// ============================================================================

///|
priv struct MemoryBarsSplashFoldState {
  mut splash_held : Bool
  mut bars_spec : SystemBarsSpec
  mut next_screenshot_id : Int32
  screenshot_listeners : Array[(Int32, (ScreenshotEvent) -> Unit)]
  mut fold : FoldFeatureInfo
  mut next_fold_id : Int32
  fold_listeners : Array[(Int32, (FoldFeatureInfo) -> Unit)]
}

///|
fn MemoryBarsSplashFoldState::new() -> MemoryBarsSplashFoldState {
  {
    splash_held: false,
    bars_spec: SystemBarsSpec::default(),
    next_screenshot_id: 1,
    screenshot_listeners: [],
    fold: FoldFeatureInfo::flat(),
    next_fold_id: 1,
    fold_listeners: [],
  }
}

///|
/// Simulates a user screenshot event on `MemoryDeviceDriver`, notifying all
/// registered `on_user_screenshot` callbacks.
pub fn MemoryDeviceDriver::simulate_screenshot(
  self : MemoryDeviceDriver,
  event : ScreenshotEvent,
) -> Unit {
  let snapshot = self.bsf.screenshot_listeners.copy()
  for entry in snapshot {
    (entry.1)(event)
  }
}

///|
/// Simulates a foldable posture / hinge change on `MemoryDeviceDriver`,
/// updating `fold_info()` and notifying all registered `on_fold_change`
/// callbacks.
pub fn MemoryDeviceDriver::simulate_fold_change(
  self : MemoryDeviceDriver,
  info : FoldFeatureInfo,
) -> Unit {
  self.bsf.fold = info
  let snapshot = self.bsf.fold_listeners.copy()
  for entry in snapshot {
    (entry.1)(info)
  }
}

///|
/// Returns the number of active user screenshot listeners.
pub fn MemoryDeviceDriver::screenshot_listener_count(
  self : MemoryDeviceDriver,
) -> Int32 {
  self.bsf.screenshot_listeners.length()
}

///|
/// Returns the number of active fold posture change listeners.
pub fn MemoryDeviceDriver::fold_listener_count(
  self : MemoryDeviceDriver,
) -> Int32 {
  self.bsf.fold_listeners.length()
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn hold_splash_screen(self) {
  self.bsf.splash_held = true
  true
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn hide_splash_screen(self) {
  self.bsf.splash_held = false
  true
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn is_splash_held(self) {
  self.bsf.splash_held
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn set_system_bars(self, spec) {
  self.bsf.bars_spec = spec
  true
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn system_bars(self) {
  self.bsf.bars_spec
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn on_user_screenshot(
  self,
  cb,
) {
  let id = self.bsf.next_screenshot_id
  self.bsf.next_screenshot_id += 1
  self.bsf.screenshot_listeners.push((id, cb))
  id
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn off_user_screenshot(
  self,
  id,
) {
  let mut removed = false
  let kept : Array[(Int32, (ScreenshotEvent) -> Unit)] = []
  for entry in self.bsf.screenshot_listeners {
    if entry.0 == id {
      removed = true
    } else {
      kept.push(entry)
    }
  }
  if removed {
    self.bsf.screenshot_listeners.clear()
    for entry in kept {
      self.bsf.screenshot_listeners.push(entry)
    }
  }
  removed
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn fold_info(self) {
  self.bsf.fold
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn on_fold_change(self, cb) {
  let id = self.bsf.next_fold_id
  self.bsf.next_fold_id += 1
  self.bsf.fold_listeners.push((id, cb))
  id
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn off_fold_change(self, id) {
  let mut removed = false
  let kept : Array[(Int32, (FoldFeatureInfo) -> Unit)] = []
  for entry in self.bsf.fold_listeners {
    if entry.0 == id {
      removed = true
    } else {
      kept.push(entry)
    }
  }
  if removed {
    self.bsf.fold_listeners.clear()
    for entry in kept {
      self.bsf.fold_listeners.push(entry)
    }
  }
  removed
}

// ============================================================================
// DeviceHost facade methods & JSON dispatch
// ============================================================================

///|
/// Requests keeping the native launch splash screen visible until hidden.
pub fn DeviceHost::hold_splash_screen(self : DeviceHost) -> Bool {
  self.0.hold_splash_screen()
}

///|
/// Dismisses the native launch splash screen.
pub fn DeviceHost::hide_splash_screen(self : DeviceHost) -> Bool {
  self.0.hide_splash_screen()
}

///|
/// Returns whether the native launch splash screen is currently held.
pub fn DeviceHost::is_splash_held(self : DeviceHost) -> Bool {
  self.0.is_splash_held()
}

///|
/// Applies OS status/navigation bar appearance and visibility settings.
pub fn DeviceHost::set_system_bars(
  self : DeviceHost,
  spec : SystemBarsSpec,
) -> Bool {
  self.0.set_system_bars(spec)
}

///|
/// Returns the currently active `SystemBarsSpec`.
pub fn DeviceHost::system_bars(self : DeviceHost) -> SystemBarsSpec {
  self.0.system_bars()
}

///|
/// Registers a callback invoked when the user takes a system screenshot.
/// Returns a positive listener ID, or `-1` if unsupported.
pub fn DeviceHost::on_user_screenshot(
  self : DeviceHost,
  cb : (ScreenshotEvent) -> Unit,
) -> Int32 {
  self.0.on_user_screenshot(cb)
}

///|
/// Unregisters a previously registered user screenshot callback.
pub fn DeviceHost::off_user_screenshot(self : DeviceHost, id : Int32) -> Bool {
  if id <= 0 {
    return false
  }
  self.0.off_user_screenshot(id)
}

///|
/// Returns the current foldable device posture and hinge geometry.
pub fn DeviceHost::fold_info(self : DeviceHost) -> FoldFeatureInfo {
  self.0.fold_info()
}

///|
/// Registers a callback invoked when foldable device posture/hinge changes.
/// Returns a positive listener ID, or `-1` if unsupported.
pub fn DeviceHost::on_fold_change(
  self : DeviceHost,
  cb : (FoldFeatureInfo) -> Unit,
) -> Int32 {
  self.0.on_fold_change(cb)
}

///|
/// Unregisters a previously registered fold posture change callback.
pub fn DeviceHost::off_fold_change(self : DeviceHost, id : Int32) -> Bool {
  if id <= 0 {
    return false
  }
  self.0.off_fold_change(id)
}

///|
fn system_bars_to_json(spec : SystemBarsSpec) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("style", Json::string(spec.style.wire_name()))
  obj.set("hide_status_bar", Json::boolean(spec.hide_status_bar))
  obj.set("hide_navigation_bar", Json::boolean(spec.hide_navigation_bar))
  obj.set(
    "status_bar_color_hex",
    match spec.status_bar_color_hex {
      Some(c) => Json::string(c)
      None => Json::null()
    },
  )
  obj.set(
    "nav_bar_color_hex",
    match spec.nav_bar_color_hex {
      Some(c) => Json::string(c)
      None => Json::null()
    },
  )
  Json::object(obj)
}

///|
fn fold_info_to_json(info : FoldFeatureInfo) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("posture", Json::string(info.posture.wire_name()))
  obj.set(
    "hinge_rect",
    match info.hinge_rect {
      Some(r) => {
        let rm : Map[String, Json] = Map([])
        rm.set("x", Json::number(r.x))
        rm.set("y", Json::number(r.y))
        rm.set("width", Json::number(r.width))
        rm.set("height", Json::number(r.height))
        Json::object(rm)
      }
      None => Json::null()
    },
  )
  obj.set("is_separating", Json::boolean(info.is_separating))
  obj.set("occlusion_type", Json::string(info.occlusion_type))
  Json::object(obj)
}

///|
fn parse_opt_string_field(
  obj : Map[String, Json],
  key : String,
) -> Result[String?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(String(s)) => Ok(Some(s))
    _ => Err("field '\{key}' must be a string or null")
  }
}

///|
fn DeviceHost::dispatch_bars_splash_fold_op(
  self : DeviceHost,
  op : String,
  obj : Map[String, Json],
) -> String {
  match op {
    "hold_splash" | "holdSplash" => {
      let applied = self.hold_splash_screen()
      dev_ok_json([
        ("applied", Json::boolean(applied)),
        ("held", Json::boolean(self.is_splash_held())),
      ])
    }
    "hide_splash" | "hideSplash" => {
      let applied = self.hide_splash_screen()
      dev_ok_json([
        ("applied", Json::boolean(applied)),
        ("held", Json::boolean(self.is_splash_held())),
      ])
    }
    "is_splash_held" | "isSplashHeld" =>
      dev_ok_json([("held", Json::boolean(self.is_splash_held()))])
    "set_system_bars" | "setSystemBars" => {
      let style = match obj.get("style") {
        None | Some(Null) => SystemBarStyle::Auto
        Some(String(s)) =>
          match SystemBarStyle::from_wire_name(s) {
            Some(st) => st
            None => return dev_err_json("unknown system bar style: \{s}")
          }
        _ => return dev_err_json("field 'style' must be a string")
      }
      let status_bar_color_hex = match
        parse_opt_string_field(obj, "status_bar_color_hex") {
        Ok(v) => v
        Err(msg) => return dev_err_json(msg)
      }
      let nav_bar_color_hex = match
        parse_opt_string_field(obj, "nav_bar_color_hex") {
        Ok(v) => v
        Err(msg) => return dev_err_json(msg)
      }
      let spec = SystemBarsSpec::new(
        style~,
        hide_status_bar=json_bool_or(obj, "hide_status_bar", false),
        hide_navigation_bar=json_bool_or(obj, "hide_navigation_bar", false),
        status_bar_color_hex~,
        nav_bar_color_hex~,
      )
      let applied = self.set_system_bars(spec)
      dev_ok_json([
        ("applied", Json::boolean(applied)),
        ("system_bars", system_bars_to_json(self.system_bars())),
      ])
    }
    "system_bars" | "systemBars" =>
      dev_ok_json([("system_bars", system_bars_to_json(self.system_bars()))])
    "fold_info" | "foldInfo" =>
      dev_ok_json([("fold_info", fold_info_to_json(self.fold_info()))])
    other => dev_err_json("unknown device op: \{other}")
  }
}
