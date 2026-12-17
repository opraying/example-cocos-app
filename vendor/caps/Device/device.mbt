///|
/// Portable device capability covering Alternate App Icons, Screen Brightness &
/// Capture, Scoped Orientation Lock Stack, Deferred System Edge Gestures,
/// Pointer Lock, Disk Space, Install Provenance, Device Identity, and App Settings.
///
/// Pure MoonBit (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Target surface for a screen/window PNG capture request.
#derive(Eq, Debug)
pub(all) enum ScreenCaptureTarget {
  PrimaryDisplay
  Display(Int32)
  Window(Int32)
  AppView
}

///|
/// Desired screen orientation constraint for a scoped UI region.
#derive(Eq, Debug)
pub(all) enum OrientationLock {
  Unspecified
  Portrait
  PortraitUpsideDown
  Landscape
  LandscapeLeft
  LandscapeRight
  All
}

///|
/// Returns the stable wire string name for an `OrientationLock`.
pub fn OrientationLock::wire_name(self : OrientationLock) -> String {
  match self {
    Unspecified => "unspecified"
    Portrait => "portrait"
    PortraitUpsideDown => "portrait_upside_down"
    Landscape => "landscape"
    LandscapeLeft => "landscape_left"
    LandscapeRight => "landscape_right"
    All => "all"
  }
}

///|
/// Parses a wire string name into an `OrientationLock`.
pub fn OrientationLock::from_wire_name(name : String) -> OrientationLock? {
  match name {
    "unspecified" => Some(Unspecified)
    "portrait" => Some(Portrait)
    "portrait_upside_down" | "portraitUpsideDown" => Some(PortraitUpsideDown)
    "landscape" => Some(Landscape)
    "landscape_left" | "landscapeLeft" => Some(LandscapeLeft)
    "landscape_right" | "landscapeRight" => Some(LandscapeRight)
    "all" => Some(All)
    _ => None
  }
}

///|
/// Bitmask-like edge selector for deferring OS edge gestures (home indicator,
/// notification shade, back swipe).
#derive(Eq, Debug)
pub(all) struct ScreenEdgeMask {
  top : Bool
  bottom : Bool
  left : Bool
  right : Bool
}

///|
/// Creates a `ScreenEdgeMask` with optional per-edge flags (default all `false`).
pub fn ScreenEdgeMask::new(
  top~ : Bool = false,
  bottom~ : Bool = false,
  left~ : Bool = false,
  right~ : Bool = false,
) -> ScreenEdgeMask {
  { top, bottom, left, right, }
}

///|
/// Returns an empty `ScreenEdgeMask` (no edges deferred).
pub fn ScreenEdgeMask::none() -> ScreenEdgeMask {
  { top: false, bottom: false, left: false, right: false, }
}

///|
/// Returns a `ScreenEdgeMask` deferring all four screen edges.
pub fn ScreenEdgeMask::all() -> ScreenEdgeMask {
  { top: true, bottom: true, left: true, right: true, }
}

///|
/// Logical rectangle where OS edge gestures should be excluded (e.g. Android
/// `setSystemGestureExclusionRects`).
#derive(Eq, Debug)
pub(all) struct ExclusionRect {
  x : Double
  y : Double
  width : Double
  height : Double
}

///|
/// Creates an `ExclusionRect`.
pub fn ExclusionRect::new(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
) -> ExclusionRect {
  { x, y, width, height, }
}

///|
/// Distribution channel that installed the application.
#derive(Eq, Debug)
pub(all) enum InstallSourceKind {
  AppStore
  TestFlight
  PlayStore
  SideLoaded
  Development
  Enterprise
  Web
  Other(String)
}

///|
/// Returns the stable wire string name for an `InstallSourceKind`.
pub fn InstallSourceKind::wire_name(self : InstallSourceKind) -> String {
  match self {
    AppStore => "app_store"
    TestFlight => "test_flight"
    PlayStore => "play_store"
    SideLoaded => "side_loaded"
    Development => "development"
    Enterprise => "enterprise"
    Web => "web"
    Other(label) => label
  }
}

///|
/// Metadata describing how and when the application was installed or updated.
#derive(Eq, Debug)
pub(all) struct InstallProvenance {
  source : InstallSourceKind
  installer_package : String?
  installed_at_ms : Int64
  updated_at_ms : Int64
}

///|
/// Creates an `InstallProvenance` value.
pub fn InstallProvenance::new(
  source~ : InstallSourceKind = Development,
  installer_package~ : String? = None,
  installed_at_ms~ : Int64 = 0L,
  updated_at_ms~ : Int64 = 0L,
) -> InstallProvenance {
  { source, installer_package, installed_at_ms, updated_at_ms, }
}

///|
/// Local storage capacity snapshot in bytes.
#derive(Eq, Debug)
pub(all) struct DiskSpaceInfo {
  total_bytes : Int64
  available_bytes : Int64
  opportunistic_bytes : Int64
}

///|
/// Creates a `DiskSpaceInfo` snapshot.
pub fn DiskSpaceInfo::new(
  total_bytes~ : Int64 = 0L,
  available_bytes~ : Int64 = 0L,
  opportunistic_bytes~ : Int64 = 0L,
) -> DiskSpaceInfo {
  { total_bytes, available_bytes, opportunistic_bytes, }
}

///|
/// Non-tracking human-readable device identity attributes.
#derive(Eq, Debug)
pub(all) struct DeviceIdentity {
  device_name : String
  device_model : String
  os_version : String
}

///|
/// Creates a `DeviceIdentity` value.
pub fn DeviceIdentity::new(
  device_name~ : String = "Unknown Device",
  device_model~ : String = "Unknown",
  os_version~ : String = "0.0",
) -> DeviceIdentity {
  { device_name, device_model, os_version, }
}

///|
/// Clamps a screen brightness level to `[0.0, 1.0]`, treating `NaN` as `0.0`.
pub fn clamp_brightness(level : Double) -> Double {
  if level.is_nan() || level < 0.0 {
    0.0
  } else if level > 1.0 {
    1.0
  } else {
    level
  }
}

///|
/// Pure scoped orientation lock stack that handles out-of-order scope disposal
/// cleanly. Pushing an existing `scope_id` moves it to the top with the new
/// lock; popping removes only that scope while preserving all remaining scopes
/// in stack order.
pub struct OrientationLockStack {
  priv entries : Array[(String, OrientationLock)]
}

///|
/// Creates an empty `OrientationLockStack`.
pub fn OrientationLockStack::new() -> OrientationLockStack {
  { entries: [], }
}

///|
/// Pushes or updates `scope_id` onto the top of the stack and returns the new
/// effective `OrientationLock`.
pub fn OrientationLockStack::push(
  self : OrientationLockStack,
  scope_id : String,
  lock : OrientationLock,
) -> OrientationLock {
  let trimmed = scope_id.trim().to_owned()
  if trimmed == "" {
    return self.effective()
  }
  self.remove_scope(trimmed)
  self.entries.push((trimmed, lock))
  self.effective()
}

///|
/// Removes `scope_id` from any position in the stack (supporting out-of-order
/// scope disposal) and returns the resulting effective `OrientationLock`.
pub fn OrientationLockStack::pop(
  self : OrientationLockStack,
  scope_id : String,
) -> OrientationLock {
  let trimmed = scope_id.trim().to_owned()
  if trimmed != "" {
    self.remove_scope(trimmed)
  }
  self.effective()
}

///|
fn OrientationLockStack::remove_scope(
  self : OrientationLockStack,
  scope_id : String,
) -> Unit {
  let kept : Array[(String, OrientationLock)] = []
  for entry in self.entries {
    if entry.0 != scope_id {
      kept.push(entry)
    }
  }
  self.entries.clear()
  for entry in kept {
    self.entries.push(entry)
  }
}

///|
/// Returns the currently active `OrientationLock` (top of stack, or
/// `Unspecified` if the stack is empty).
pub fn OrientationLockStack::effective(
  self : OrientationLockStack,
) -> OrientationLock {
  let n = self.entries.length()
  if n == 0 {
    OrientationLock::Unspecified
  } else {
    self.entries[n - 1].1
  }
}

///|
/// Returns the number of active scopes on the stack.
pub fn OrientationLockStack::len(self : OrientationLockStack) -> Int32 {
  self.entries.length()
}

///|
/// Returns `true` when no orientation scopes are active.
pub fn OrientationLockStack::is_empty(self : OrientationLockStack) -> Bool {
  self.entries.is_empty()
}

///|
/// Clears all active orientation lock scopes.
pub fn OrientationLockStack::clear(self : OrientationLockStack) -> Unit {
  self.entries.clear()
}

///|
/// Returns a copy of active `(scope_id, lock)` pairs from bottom to top.
pub fn OrientationLockStack::entries(
  self : OrientationLockStack,
) -> Array[(String, OrientationLock)] {
  self.entries.copy()
}

///|
/// Platform driver contract for device capabilities. Every method provides a
/// safe default so OS drivers can selectively override supported features.
pub(open) trait DeviceDriver {
  fn supports_alternate_icons(Self) -> Bool = _
  fn current_app_icon(Self) -> String? = _
  fn set_app_icon(Self, String?) -> Result[Unit, String] = _
  fn brightness(Self) -> Double = _
  fn set_brightness(Self, Double) -> Bool = _
  fn capture_screen_png(Self, ScreenCaptureTarget) -> Result[Bytes, String] = _
  fn push_orientation_lock(Self, String, OrientationLock) -> OrientationLock = _
  fn pop_orientation_lock(Self, String) -> OrientationLock = _
  fn effective_orientation_lock(Self) -> OrientationLock = _
  fn set_deferred_system_gestures(Self, ScreenEdgeMask, Array[ExclusionRect]) -> Bool = _
  fn set_pointer_lock(Self, Bool) -> Bool = _
  fn is_pointer_locked(Self) -> Bool = _
  fn install_provenance(Self) -> InstallProvenance = _
  fn disk_space(Self) -> DiskSpaceInfo = _
  fn device_identity(Self) -> DeviceIdentity = _
  fn open_app_settings(Self) -> Bool = _
  fn hold_splash_screen(Self) -> Bool = _
  fn hide_splash_screen(Self) -> Bool = _
  fn is_splash_held(Self) -> Bool = _
  fn set_system_bars(Self, SystemBarsSpec) -> Bool = _
  fn system_bars(Self) -> SystemBarsSpec = _
  fn on_user_screenshot(Self, (ScreenshotEvent) -> Unit) -> Int32 = _
  fn off_user_screenshot(Self, Int32) -> Bool = _
  fn fold_info(Self) -> FoldFeatureInfo = _
  fn on_fold_change(Self, (FoldFeatureInfo) -> Unit) -> Int32 = _
  fn off_fold_change(Self, Int32) -> Bool = _
  fn form_factor(Self) -> DeviceFormFactor = _
  fn safe_area_insets(Self) -> SafeAreaInsets = _
  fn ambient_state(Self) -> AmbientDisplayState = _
  fn on_rotary_crown(Self, (RotaryCrownEvent) -> Unit) -> Int32 = _
  fn off_rotary_crown(Self, Int32) -> Unit = _
  fn on_ambient_change(Self, (AmbientDisplayState) -> Unit) -> Int32 = _
  fn off_ambient_change(Self, Int32) -> Unit = _
}

///|
impl DeviceDriver with fn supports_alternate_icons(_self) {
  false
}

///|
impl DeviceDriver with fn current_app_icon(_self) {
  None
}

///|
impl DeviceDriver with fn set_app_icon(_self, _icon_name) {
  Err("alternate app icons unsupported")
}

///|
impl DeviceDriver with fn brightness(_self) {
  1.0
}

///|
impl DeviceDriver with fn set_brightness(_self, _level) {
  false
}

///|
impl DeviceDriver with fn capture_screen_png(_self, _target) {
  Err("screen capture unavailable")
}

///|
impl DeviceDriver with fn push_orientation_lock(_self, _scope_id, _lock) {
  OrientationLock::Unspecified
}

///|
impl DeviceDriver with fn pop_orientation_lock(_self, _scope_id) {
  OrientationLock::Unspecified
}

///|
impl DeviceDriver with fn effective_orientation_lock(_self) {
  OrientationLock::Unspecified
}

///|
impl DeviceDriver with fn set_deferred_system_gestures(
  _self,
  _edges,
  _exclusion_rects,
) {
  false
}

///|
impl DeviceDriver with fn set_pointer_lock(_self, _locked) {
  false
}

///|
impl DeviceDriver with fn is_pointer_locked(_self) {
  false
}

///|
impl DeviceDriver with fn install_provenance(_self) {
  InstallProvenance::new()
}

///|
impl DeviceDriver with fn disk_space(_self) {
  DiskSpaceInfo::new()
}

///|
impl DeviceDriver with fn device_identity(_self) {
  DeviceIdentity::new()
}

///|
impl DeviceDriver with fn open_app_settings(_self) {
  false
}

///|
fn default_memory_png_bytes() -> Bytes {
  // Minimal valid 8-byte PNG signature + empty IEND marker for deterministic tests.
  b"\x89PNG\r\n\x1a\n\x00\x00\x00\x00IEND\xaeB\x60\x82"
}

///|
/// Deterministic in-memory `DeviceDriver` for tests and headless environments.
pub struct MemoryDeviceDriver {
  priv mut alternate_icons_supported : Bool
  priv mut allowed_icons : Array[String]?
  priv mut current_icon : String?
  priv mut screen_brightness : Double
  priv mut capture_png : Result[Bytes, String]
  priv capture_targets : Array[ScreenCaptureTarget]
  priv orientation_stack : OrientationLockStack
  priv mut deferred_edges : ScreenEdgeMask
  priv mut exclusion_rects : Array[ExclusionRect]
  priv mut pointer_lock_supported : Bool
  priv mut pointer_locked : Bool
  priv mut provenance : InstallProvenance
  priv mut disk : DiskSpaceInfo
  priv mut identity : DeviceIdentity
  priv mut settings_open_calls : Int32
  priv bsf : MemoryBarsSplashFoldState
  priv ffct : MemoryFormFactorCrownTvState
}

///|
/// Creates a `MemoryDeviceDriver` with configurable defaults.
pub fn MemoryDeviceDriver::new(
  supports_alternate_icons~ : Bool = true,
  brightness~ : Double = 0.75,
  pointer_lock_supported~ : Bool = true,
  provenance~ : InstallProvenance = InstallProvenance::new(
    source=Development,
    installer_package=Some("dev.example.installer"),
    installed_at_ms=1700000000000L,
    updated_at_ms=1700000100000L,
  ),
  disk_space~ : DiskSpaceInfo = DiskSpaceInfo::new(
    total_bytes=256000000000L,
    available_bytes=128000000000L,
    opportunistic_bytes=16000000000L,
  ),
  identity~ : DeviceIdentity = DeviceIdentity::new(
    device_name="App Test Device",
    device_model="CapsSim1,1",
    os_version="1.0.0",
  ),
) -> MemoryDeviceDriver {
  {
    alternate_icons_supported: supports_alternate_icons,
    allowed_icons: None,
    current_icon: None,
    screen_brightness: clamp_brightness(brightness),
    capture_png: Ok(default_memory_png_bytes()),
    capture_targets: [],
    orientation_stack: OrientationLockStack::new(),
    deferred_edges: ScreenEdgeMask::none(),
    exclusion_rects: [],
    pointer_lock_supported,
    pointer_locked: false,
    provenance,
    disk: disk_space,
    identity,
    settings_open_calls: 0,
    bsf: MemoryBarsSplashFoldState::new(),
    ffct: MemoryFormFactorCrownTvState::new(),
  }
}

///|
/// Toggles whether alternate app icons are supported.
pub fn MemoryDeviceDriver::set_alternate_icons_supported(
  self : MemoryDeviceDriver,
  supported : Bool,
) -> Unit {
  self.alternate_icons_supported = supported
}

///|
/// Restricts accepted alternate icon names (pass `None` to allow any non-empty name).
pub fn MemoryDeviceDriver::set_allowed_icons(
  self : MemoryDeviceDriver,
  icons : Array[String]?,
) -> Unit {
  self.allowed_icons = match icons {
    Some(list) => Some(list.copy())
    None => None
  }
}

///|
/// Configures the result returned by `capture_screen_png`.
pub fn MemoryDeviceDriver::set_capture_result(
  self : MemoryDeviceDriver,
  result : Result[Bytes, String],
) -> Unit {
  self.capture_png = result
}

///|
/// Returns the recorded `ScreenCaptureTarget` requests.
pub fn MemoryDeviceDriver::captured_targets(
  self : MemoryDeviceDriver,
) -> Array[ScreenCaptureTarget] {
  self.capture_targets.copy()
}

///|
/// Returns the last configured deferred edge mask.
pub fn MemoryDeviceDriver::deferred_edges(
  self : MemoryDeviceDriver,
) -> ScreenEdgeMask {
  self.deferred_edges
}

///|
/// Returns a copy of the last configured gesture exclusion rectangles.
pub fn MemoryDeviceDriver::exclusion_rects(
  self : MemoryDeviceDriver,
) -> Array[ExclusionRect] {
  self.exclusion_rects.copy()
}

///|
/// Toggles whether pointer lock requests are supported.
pub fn MemoryDeviceDriver::set_pointer_lock_supported(
  self : MemoryDeviceDriver,
  supported : Bool,
) -> Unit {
  self.pointer_lock_supported = supported
  if !supported {
    self.pointer_locked = false
  }
}

///|
/// Updates the simulated install provenance.
pub fn MemoryDeviceDriver::set_install_provenance(
  self : MemoryDeviceDriver,
  provenance : InstallProvenance,
) -> Unit {
  self.provenance = provenance
}

///|
/// Updates the simulated disk space snapshot.
pub fn MemoryDeviceDriver::set_disk_space(
  self : MemoryDeviceDriver,
  disk_space : DiskSpaceInfo,
) -> Unit {
  self.disk = disk_space
}

///|
/// Updates the simulated device identity.
pub fn MemoryDeviceDriver::set_device_identity(
  self : MemoryDeviceDriver,
  identity : DeviceIdentity,
) -> Unit {
  self.identity = identity
}

///|
/// Returns how many times `open_app_settings` was invoked.
pub fn MemoryDeviceDriver::settings_open_count(
  self : MemoryDeviceDriver,
) -> Int32 {
  self.settings_open_calls
}

///|
/// Returns the number of active scopes on the orientation lock stack.
pub fn MemoryDeviceDriver::orientation_scope_count(
  self : MemoryDeviceDriver,
) -> Int32 {
  self.orientation_stack.len()
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn supports_alternate_icons(
  self,
) {
  self.alternate_icons_supported
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn current_app_icon(self) {
  self.current_icon
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn set_app_icon(
  self,
  icon_name,
) {
  if !self.alternate_icons_supported {
    return Err("alternate app icons unsupported")
  }
  match icon_name {
    None => {
      self.current_icon = None
      Ok(())
    }
    Some(raw) => {
      let name = raw.trim().to_owned()
      if name == "" {
        return Err("app icon name must not be empty")
      }
      match self.allowed_icons {
        Some(allowed) => {
          let mut found = false
          for item in allowed {
            if item == name {
              found = true
              break
            }
          }
          if !found {
            return Err("unknown alternate app icon: \{name}")
          }
        }
        None => ()
      }
      self.current_icon = Some(name)
      Ok(())
    }
  }
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn brightness(self) {
  self.screen_brightness
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn set_brightness(self, level) {
  self.screen_brightness = clamp_brightness(level)
  true
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn capture_screen_png(
  self,
  target,
) {
  self.capture_targets.push(target)
  self.capture_png
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn push_orientation_lock(
  self,
  scope_id,
  lock,
) {
  self.orientation_stack.push(scope_id, lock)
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn pop_orientation_lock(
  self,
  scope_id,
) {
  self.orientation_stack.pop(scope_id)
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn effective_orientation_lock(
  self,
) {
  self.orientation_stack.effective()
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn set_deferred_system_gestures(
  self,
  edges,
  exclusion_rects,
) {
  self.deferred_edges = edges
  self.exclusion_rects = exclusion_rects.copy()
  true
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn set_pointer_lock(
  self,
  locked,
) {
  if !self.pointer_lock_supported {
    return false
  }
  self.pointer_locked = locked
  true
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn is_pointer_locked(self) {
  self.pointer_locked
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn install_provenance(self) {
  self.provenance
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn disk_space(self) {
  self.disk
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn device_identity(self) {
  self.identity
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn open_app_settings(self) {
  self.settings_open_calls += 1
  true
}

///|
/// High-level portable host facade and JSON op dispatcher over any `DeviceDriver`.
pub struct DeviceHost(&DeviceDriver)

///|
/// Wraps a concrete `DeviceDriver` implementation in a `DeviceHost`.
pub fn[D : DeviceDriver] DeviceHost::new(driver : D) -> DeviceHost {
  DeviceHost(driver)
}

///|
/// Wraps a trait object `&DeviceDriver` in a `DeviceHost`.
pub fn DeviceHost::new_dyn(driver : &DeviceDriver) -> DeviceHost {
  DeviceHost(driver)
}

///|
/// Returns whether the platform supports switching alternate app icons.
pub fn DeviceHost::supports_alternate_icons(self : DeviceHost) -> Bool {
  self.0.supports_alternate_icons()
}

///|
/// Returns the active alternate app icon name, or `None` for the primary icon.
pub fn DeviceHost::current_app_icon(self : DeviceHost) -> String? {
  self.0.current_app_icon()
}

///|
/// Sets the active alternate app icon (`None` restores the primary app icon).
pub fn DeviceHost::set_app_icon(
  self : DeviceHost,
  icon_name : String?,
) -> Result[Unit, String] {
  match icon_name {
    Some(s) =>
      if s.trim().to_owned() == "" {
        return Err("app icon name must not be empty")
      }
    None => ()
  }
  self.0.set_app_icon(icon_name)
}

///|
/// Returns the current screen brightness normalized to `[0.0, 1.0]`.
pub fn DeviceHost::brightness(self : DeviceHost) -> Double {
  clamp_brightness(self.0.brightness())
}

///|
/// Sets the screen brightness after clamping `level` to `[0.0, 1.0]`.
pub fn DeviceHost::set_brightness(self : DeviceHost, level : Double) -> Bool {
  self.0.set_brightness(clamp_brightness(level))
}

///|
/// Captures a PNG screenshot for `target`.
pub fn DeviceHost::capture_screen_png(
  self : DeviceHost,
  target : ScreenCaptureTarget,
) -> Result[Bytes, String] {
  self.0.capture_screen_png(target)
}

///|
/// Pushes a scoped orientation lock and returns the resulting effective lock.
pub fn DeviceHost::push_orientation_lock(
  self : DeviceHost,
  scope_id : String,
  lock : OrientationLock,
) -> OrientationLock {
  if scope_id.trim().to_owned() == "" {
    return self.0.effective_orientation_lock()
  }
  self.0.push_orientation_lock(scope_id, lock)
}

///|
/// Pops a scoped orientation lock (supporting out-of-order disposal) and
/// returns the resulting effective lock.
pub fn DeviceHost::pop_orientation_lock(
  self : DeviceHost,
  scope_id : String,
) -> OrientationLock {
  if scope_id.trim().to_owned() == "" {
    return self.0.effective_orientation_lock()
  }
  self.0.pop_orientation_lock(scope_id)
}

///|
/// Returns the current effective orientation lock across all active scopes.
pub fn DeviceHost::effective_orientation_lock(
  self : DeviceHost,
) -> OrientationLock {
  self.0.effective_orientation_lock()
}

///|
/// Configures deferred system edge gestures and gesture exclusion rectangles.
pub fn DeviceHost::set_deferred_system_gestures(
  self : DeviceHost,
  edges : ScreenEdgeMask,
  exclusion_rects : Array[ExclusionRect],
) -> Bool {
  self.0.set_deferred_system_gestures(edges, exclusion_rects)
}

///|
/// Requests enabling or releasing pointer lock.
pub fn DeviceHost::set_pointer_lock(self : DeviceHost, locked : Bool) -> Bool {
  self.0.set_pointer_lock(locked)
}

///|
/// Returns whether pointer lock is currently engaged.
pub fn DeviceHost::is_pointer_locked(self : DeviceHost) -> Bool {
  self.0.is_pointer_locked()
}

///|
/// Returns installation provenance metadata.
pub fn DeviceHost::install_provenance(self : DeviceHost) -> InstallProvenance {
  self.0.install_provenance()
}

///|
/// Returns local disk space statistics.
pub fn DeviceHost::disk_space(self : DeviceHost) -> DiskSpaceInfo {
  self.0.disk_space()
}

///|
/// Returns non-tracking device identity metadata.
pub fn DeviceHost::device_identity(self : DeviceHost) -> DeviceIdentity {
  self.0.device_identity()
}

///|
/// Opens the OS application settings screen for this app.
pub fn DeviceHost::open_app_settings(self : DeviceHost) -> Bool {
  self.0.open_app_settings()
}

///|
fn dev_ok_json(fields : Array[(String, Json)]) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(true))
  for pair in fields {
    obj.set(pair.0, pair.1)
  }
  Json::object(obj).stringify()
}

///|
fn dev_err_json(msg : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(false))
  obj.set("error", Json::string(msg))
  Json::object(obj).stringify()
}

///|
fn parse_payload_obj(
  payload_json : String,
) -> Result[Map[String, Json], String] {
  if payload_json.trim().to_owned() == "" {
    return Ok(Map([]))
  }
  let parsed = @json.parse(payload_json) catch {
    err => return Err("invalid json: \{err}")
  }
  match parsed {
    Object(m) => Ok(m)
    _ => Err("payload must be a JSON object")
  }
}

///|
fn json_bool_or(obj : Map[String, Json], key : String, default : Bool) -> Bool {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => default
  }
}

///|
fn json_double_or(
  obj : Map[String, Json],
  key : String,
  default : Double,
) -> Double {
  match obj.get(key) {
    Some(Number(n, ..)) => n
    _ => default
  }
}

///|
fn encode_base64(bytes : Bytes) -> String {
  let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  let buf = StringBuilder()
  let len = bytes.length()
  let mut i = 0
  while i < len {
    let b0 = bytes[i].to_int()
    let has1 = i + 1 < len
    let has2 = i + 2 < len
    let b1 = if has1 { bytes[i + 1].to_int() } else { 0 }
    let b2 = if has2 { bytes[i + 2].to_int() } else { 0 }
    let triple = (b0 << 16) | (b1 << 8) | b2
    buf.write_char(alphabet[(triple >> 18) & 0x3F].to_int().unsafe_to_char())
    buf.write_char(alphabet[(triple >> 12) & 0x3F].to_int().unsafe_to_char())
    if has1 {
      buf.write_char(alphabet[(triple >> 6) & 0x3F].to_int().unsafe_to_char())
    } else {
      buf.write_char('=')
    }
    if has2 {
      buf.write_char(alphabet[triple & 0x3F].to_int().unsafe_to_char())
    } else {
      buf.write_char('=')
    }
    i += 3
  }
  buf.to_string()
}

///|
fn parse_capture_target(
  obj : Map[String, Json],
) -> Result[ScreenCaptureTarget, String] {
  let kind = match obj.get("target") {
    None | Some(Null) => "primary_display"
    Some(String(s)) => s
    _ => return Err("field 'target' must be a string")
  }
  match kind {
    "primary_display" | "primaryDisplay" => Ok(PrimaryDisplay)
    "app_view" | "appView" => Ok(AppView)
    "display" =>
      match obj.get("id") {
        Some(Number(n, ..)) => Ok(Display(n.to_int()))
        _ => Err("target 'display' requires numeric field 'id'")
      }
    "window" =>
      match obj.get("id") {
        Some(Number(n, ..)) => Ok(Window(n.to_int()))
        _ => Err("target 'window' requires numeric field 'id'")
      }
    other => Err("unknown capture target: \{other}")
  }
}

///|
/// Dispatches a JSON device RPC operation `(op, payload_json)` and returns a
/// structured JSON response (`{"ok": true, ...}` or `{"ok": false, "error": ...}`).
pub fn DeviceHost::dispatch_op(
  self : DeviceHost,
  op : String,
  payload_json : String,
) -> String {
  let obj = match parse_payload_obj(payload_json) {
    Ok(m) => m
    Err(msg) => return dev_err_json(msg)
  }
  match op {
    "supports_alternate_icons" | "supportsAlternateIcons" =>
      dev_ok_json([
        ("supported", Json::boolean(self.supports_alternate_icons())),
      ])
    "current_app_icon" | "currentAppIcon" => {
      let icon_json = match self.current_app_icon() {
        Some(s) => Json::string(s)
        None => Json::null()
      }
      dev_ok_json([("icon_name", icon_json)])
    }
    "set_app_icon" | "setAppIcon" => {
      let icon_name : String? = match obj.get("icon_name") {
        None | Some(Null) => None
        Some(String(s)) => Some(s)
        _ => return dev_err_json("field 'icon_name' must be a string or null")
      }
      match self.set_app_icon(icon_name) {
        Ok(_) => dev_ok_json([])
        Err(msg) => dev_err_json(msg)
      }
    }
    "brightness" | "get_brightness" | "getBrightness" =>
      dev_ok_json([("brightness", Json::number(self.brightness()))])
    "set_brightness" | "setBrightness" => {
      let level = match obj.get("level") {
        Some(Number(n, ..)) => n
        _ => return dev_err_json("missing numeric field 'level'")
      }
      let applied = self.set_brightness(level)
      dev_ok_json([
        ("applied", Json::boolean(applied)),
        ("brightness", Json::number(self.brightness())),
      ])
    }
    "capture_screen_png" | "captureScreenPng" => {
      let target = match parse_capture_target(obj) {
        Ok(t) => t
        Err(msg) => return dev_err_json(msg)
      }
      match self.capture_screen_png(target) {
        Ok(bytes) =>
          dev_ok_json([
            ("byte_length", Json::number(bytes.length().to_double())),
            ("png_base64", Json::string(encode_base64(bytes))),
          ])
        Err(msg) => dev_err_json(msg)
      }
    }
    "push_orientation_lock" | "pushOrientationLock" => {
      let scope_id = match obj.get("scope_id") {
        Some(String(s)) => s
        _ => return dev_err_json("missing string field 'scope_id'")
      }
      let lock_str = match obj.get("lock") {
        Some(String(s)) => s
        _ => return dev_err_json("missing string field 'lock'")
      }
      let lock = match OrientationLock::from_wire_name(lock_str) {
        Some(l) => l
        None => return dev_err_json("unknown orientation lock: \{lock_str}")
      }
      let eff = self.push_orientation_lock(scope_id, lock)
      dev_ok_json([("effective", Json::string(eff.wire_name()))])
    }
    "pop_orientation_lock" | "popOrientationLock" => {
      let scope_id = match obj.get("scope_id") {
        Some(String(s)) => s
        _ => return dev_err_json("missing string field 'scope_id'")
      }
      let eff = self.pop_orientation_lock(scope_id)
      dev_ok_json([("effective", Json::string(eff.wire_name()))])
    }
    "effective_orientation_lock" | "effectiveOrientationLock" =>
      dev_ok_json([
        (
          "effective",
          Json::string(self.effective_orientation_lock().wire_name()),
        ),
      ])
    "set_deferred_system_gestures" | "setDeferredSystemGestures" => {
      let edges = match obj.get("edges") {
        Some(Object(em)) =>
          ScreenEdgeMask::new(
            top=json_bool_or(em, "top", false),
            bottom=json_bool_or(em, "bottom", false),
            left=json_bool_or(em, "left", false),
            right=json_bool_or(em, "right", false),
          )
        None | Some(Null) => ScreenEdgeMask::none()
        _ => return dev_err_json("field 'edges' must be a JSON object")
      }
      let rects : Array[ExclusionRect] = []
      match obj.get("exclusion_rects") {
        None | Some(Null) => ()
        Some(Array(items)) =>
          for item in items {
            match item {
              Object(rm) =>
                rects.push({
                  x: json_double_or(rm, "x", 0.0),
                  y: json_double_or(rm, "y", 0.0),
                  width: json_double_or(rm, "width", 0.0),
                  height: json_double_or(rm, "height", 0.0),
                })
              _ =>
                return dev_err_json(
                  "each entry in 'exclusion_rects' must be a JSON object",
                )
            }
          }
        _ => return dev_err_json("field 'exclusion_rects' must be an array")
      }
      let applied = self.set_deferred_system_gestures(edges, rects)
      dev_ok_json([("applied", Json::boolean(applied))])
    }
    "set_pointer_lock" | "setPointerLock" => {
      let locked = match obj.get("locked") {
        Some(True) => true
        Some(False) => false
        _ => return dev_err_json("missing boolean field 'locked'")
      }
      let applied = self.set_pointer_lock(locked)
      dev_ok_json([
        ("applied", Json::boolean(applied)),
        ("locked", Json::boolean(self.is_pointer_locked())),
      ])
    }
    "is_pointer_locked" | "isPointerLocked" =>
      dev_ok_json([("locked", Json::boolean(self.is_pointer_locked()))])
    "install_provenance" | "installProvenance" => {
      let p = self.install_provenance()
      let pm : Map[String, Json] = Map([])
      pm.set("source", Json::string(p.source.wire_name()))
      pm.set(
        "installer_package",
        match p.installer_package {
          Some(pkg) => Json::string(pkg)
          None => Json::null()
        },
      )
      pm.set("installed_at_ms", Json::number(p.installed_at_ms.to_double()))
      pm.set("updated_at_ms", Json::number(p.updated_at_ms.to_double()))
      dev_ok_json([("provenance", Json::object(pm))])
    }
    "disk_space" | "diskSpace" => {
      let d = self.disk_space()
      let dm : Map[String, Json] = Map([])
      dm.set("total_bytes", Json::number(d.total_bytes.to_double()))
      dm.set("available_bytes", Json::number(d.available_bytes.to_double()))
      dm.set(
        "opportunistic_bytes",
        Json::number(d.opportunistic_bytes.to_double()),
      )
      dev_ok_json([("disk_space", Json::object(dm))])
    }
    "device_identity" | "deviceIdentity" => {
      let id = self.device_identity()
      let im : Map[String, Json] = Map([])
      im.set("device_name", Json::string(id.device_name))
      im.set("device_model", Json::string(id.device_model))
      im.set("os_version", Json::string(id.os_version))
      dev_ok_json([("identity", Json::object(im))])
    }
    "open_app_settings" | "openAppSettings" =>
      dev_ok_json([("opened", Json::boolean(self.open_app_settings()))])
    "hold_splash"
    | "holdSplash"
    | "hide_splash"
    | "hideSplash"
    | "is_splash_held"
    | "isSplashHeld"
    | "set_system_bars"
    | "setSystemBars"
    | "system_bars"
    | "systemBars"
    | "fold_info"
    | "foldInfo" => self.dispatch_bars_splash_fold_op(op, obj)
    "form_factor"
    | "formFactor"
    | "safe_area_insets"
    | "safeAreaInsets"
    | "ambient_state"
    | "ambientState" => self.dispatch_form_factor_crown_tv_op(op, obj)
    other => dev_err_json("unknown device op: \{other}")
  }
}
