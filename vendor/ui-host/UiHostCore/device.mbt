/// - **Overlay**: raii-async — Reactive native `HostDeviceHub` services (`Appearance`, `Dimensions`, `AppState`, `Linking`, `Keyboard`, `AccessibilityInfo`, `I18nManager` `LayoutDirection`, `StatusBarStyle`, `PlatformColor`, `HapticStyle`, and `BackHandler`).

///|
/// OS color scheme (`@effect/ui-native/kit/Appearance`).
#derive(Eq, Debug)
pub(all) enum ColorScheme {
  Light
  Dark
}

///|
pub impl Show for ColorScheme with fn output(self, logger) {
  logger.write_string(
    match self {
      Light => "Light"
      Dark => "Dark"
    },
  )
}

///|
/// Application foreground/background lifecycle state (`@effect/ui-native/kit/AppState`).
#derive(Eq, Debug)
pub(all) enum AppLifecycleState {
  Active
  Inactive
  Background
}

///|
pub impl Show for AppLifecycleState with fn output(self, logger) {
  logger.write_string(
    match self {
      Active => "Active"
      Inactive => "Inactive"
      Background => "Background"
    },
  )
}

///|
/// Logical window dimensions and display scale (`@effect/ui-native/kit/Dimensions`).
#derive(Eq, Debug)
pub(all) struct WindowDimensions {
  width : Double
  height : Double
  scale : Double
}

///|
/// On-screen keyboard visibility and frame height metrics (`@effect/ui-native/kit/Keyboard`).
#derive(Eq, Debug)
pub(all) struct KeyboardState {
  visible : Bool
  height : Double
  animation_duration_ms : Double
}

///|
/// Default hidden `KeyboardState`.
pub fn KeyboardState::default() -> KeyboardState {
  { visible: false, height: 0.0, animation_duration_ms: 250.0, }
}

///|
/// OS accessibility preferences (`@effect/ui-native/kit/AccessibilityInfo`).
#derive(Eq, Debug)
pub(all) struct AccessibilityState {
  reduce_motion : Bool
  screen_reader : Bool
  bold_text : Bool
  high_contrast : Bool
}

///|
/// Default `AccessibilityState` (all accessibility flags disabled).
pub fn AccessibilityState::default() -> AccessibilityState {
  {
    reduce_motion: false,
    screen_reader: false,
    bold_text: false,
    high_contrast: false,
  }
}

///|
/// Text and layout reading direction (`@effect/ui-native/kit/I18nManager`).
#derive(Eq, Debug)
pub(all) enum LayoutDirection {
  Ltr
  Rtl
}

///|
pub impl Show for LayoutDirection with fn output(self, logger) {
  logger.write_string(
    match self {
      Ltr => "Ltr"
      Rtl => "Rtl"
    },
  )
}

///|
/// Platform status bar / chrome foreground style (`@effect/ui-native/kit/StatusBar`).
#derive(Eq, Debug)
pub(all) enum StatusBarStyle {
  Default
  LightContent
  DarkContent
  Hidden
}

///|
pub impl Show for StatusBarStyle with fn output(self, logger) {
  logger.write_string(
    match self {
      Default => "Default"
      LightContent => "LightContent"
      DarkContent => "DarkContent"
      Hidden => "Hidden"
    },
  )
}

///|
/// Encode `StatusBarStyle` into a canonical token string.
pub fn StatusBarStyle::to_token(self : StatusBarStyle) -> String {
  match self {
    Default => "default"
    LightContent => "light_content"
    DarkContent => "dark_content"
    Hidden => "hidden"
  }
}

///|
/// Parse a canonical `StatusBarStyle` token string.
pub fn StatusBarStyle::from_token(raw : String) -> StatusBarStyle? {
  match raw {
    "default" => Some(Default)
    "light_content" => Some(LightContent)
    "dark_content" => Some(DarkContent)
    "hidden" => Some(Hidden)
    _ => Option::None
  }
}

///|
/// Native haptic feedback style (`NSHapticFeedbackPattern` / vibration presets).
#derive(Eq, Debug)
pub(all) enum HapticStyle {
  Generic
  Alignment
  LevelChange
  Selection
  Impact
}

///|
pub impl Show for HapticStyle with fn output(self, logger) {
  logger.write_string(
    match self {
      Generic => "Generic"
      Alignment => "Alignment"
      LevelChange => "LevelChange"
      Selection => "Selection"
      Impact => "Impact"
    },
  )
}

///|
/// Encode `HapticStyle` into a canonical wire token.
pub fn HapticStyle::to_token(self : HapticStyle) -> String {
  match self {
    Generic => "generic"
    Alignment => "alignment"
    LevelChange => "level"
    Selection => "selection"
    Impact => "impact"
  }
}

///|
/// Adaptive or system-named platform color (`@effect/ui-native/kit/PlatformColor`).
#derive(Eq, Debug)
pub(all) enum PlatformColor {
  Semantic(String)
  Adaptive(light~ : ColorToken, dark~ : ColorToken)
  Token(ColorToken)
}

///|
pub impl Show for PlatformColor with fn output(self, logger) {
  match self {
    Semantic(name) => logger.write_string("Semantic(\{name})")
    Adaptive(light~, dark~) =>
      logger.write_string("Adaptive(light=\{light}, dark=\{dark})")
    Token(tok) => logger.write_string("Token(\{tok})")
  }
}

///|
/// Resolve a `PlatformColor` to a portable `ColorToken` for the given `ColorScheme`.
pub fn resolve_platform_color(
  color : PlatformColor,
  scheme : ColorScheme,
) -> ColorToken {
  match color {
    Token(tok) => tok
    Adaptive(light~, dark~) =>
      match scheme {
        Light => light
        Dark => dark
      }
    Semantic(name) =>
      match name {
        "labelColor" | "label" | "primary" => Primary
        "secondaryLabelColor" | "secondaryLabel" | "secondary" => Secondary
        "tertiaryLabelColor" | "tertiaryLabel" | "tertiary" => Tertiary
        "controlAccentColor" | "tintColor" | "accent" => Accent
        "systemBlue" | "blue" => Blue
        "systemGreen" | "green" => Green
        "systemOrange" | "orange" => Orange
        "systemTeal" | "teal" => Teal
        "systemPurple" | "purple" => Purple
        "systemPink" | "pink" => Pink
        "systemRed" | "destructive" | "danger" => Danger
        _ => Primary
      }
  }
}

///|
/// Snapshot of device environment properties (`@effect/ui-native/Native.Device`).
#derive(Eq, Debug)
pub(all) struct DeviceState {
  color_scheme : ColorScheme
  dimensions : WindowDimensions
  app_state : AppLifecycleState
  safe_area : Insets
  keyboard : KeyboardState
  accessibility : AccessibilityState
  direction : LayoutDirection
  status_bar : StatusBarStyle
}

///|
/// Default `DeviceState` (light mode, 0x0 @ 1x scale, Active, zero safe-area, hidden keyboard, LTR).
pub fn DeviceState::default() -> DeviceState {
  {
    color_scheme: Light,
    dimensions: { width: 0.0, height: 0.0, scale: 1.0, },
    app_state: Active,
    safe_area: Insets::zero(),
    keyboard: KeyboardState::default(),
    accessibility: AccessibilityState::default(),
    direction: Ltr,
    status_bar: Default,
  }
}

///|
/// Reactive device environment hub backing `appearance_sub`, `dimensions_sub`, `app_state_sub`,
/// `linking_sub`, `keyboard_sub`, `accessibility_sub`, `direction_sub`, and LIFO `back_handler_sub`
/// (driven by OS hosts in production or `TestDevice` in tests).
/// Framework-neutral reactive device environment hub.
pub struct HostDeviceHub {
  priv mut state : DeviceState
  priv mut window_active_flag : Bool
  priv mut active_design : @TailwindTokens.DesignSystemSpec
  priv appearance_subs : Map[Int32, (ColorScheme) -> Unit]
  priv dimensions_subs : Map[Int32, (WindowDimensions) -> Unit]
  priv app_state_subs : Map[Int32, (AppLifecycleState) -> Unit]
  priv linking_subs : Map[Int32, (String) -> Unit]
  priv keyboard_subs : Map[Int32, (KeyboardState) -> Unit]
  priv accessibility_subs : Map[Int32, (AccessibilityState) -> Unit]
  priv direction_subs : Map[Int32, (LayoutDirection) -> Unit]
  priv safe_area_subs : Map[Int32, (Insets) -> Unit]
  priv window_active_subs : Map[Int32, (Bool) -> Unit]
  priv design_system_subs : Map[
    Int32,
    (@TailwindTokens.DesignSystemSpec) -> Unit,
  ]
  priv scoped_designs : Map[String, (@TailwindTokens.DesignSystemSpec, Bool?)]
  priv scoped_design_subs : Map[
    Int32,
    (String, @TailwindTokens.DesignSystemSpec, Bool?) -> Unit,
  ]
  priv back_handlers : Array[(Int32, Bool, () -> Bool)]
}

///|
/// Create a `HostDeviceHub` initialized with `initial` (defaults to `DeviceState::default()`).
pub fn HostDeviceHub::new(
  initial~ : DeviceState = DeviceState::default(),
  design? : @TailwindTokens.DesignSystemSpec,
  window_active~ : Bool = true,
) -> HostDeviceHub {
  {
    state: initial,
    window_active_flag: window_active,
    active_design: design.unwrap_or(@TailwindTokens.default_design_system()),
    appearance_subs: Map([]),
    dimensions_subs: Map([]),
    app_state_subs: Map([]),
    linking_subs: Map([]),
    keyboard_subs: Map([]),
    accessibility_subs: Map([]),
    direction_subs: Map([]),
    safe_area_subs: Map([]),
    window_active_subs: Map([]),
    design_system_subs: Map([]),
    scoped_designs: Map([]),
    scoped_design_subs: Map([]),
    back_handlers: [],
  }
}

///|
/// Read the current `DeviceState` snapshot.
pub fn HostDeviceHub::state(self : HostDeviceHub) -> DeviceState {
  self.state
}

///|
/// Whether the current layout direction is right-to-left (`Rtl`).
pub fn HostDeviceHub::is_rtl(self : HostDeviceHub) -> Bool {
  self.state.direction == Rtl
}

///|
/// Resolve a `PlatformColor` against the hub's active `ColorScheme`.
pub fn HostDeviceHub::resolve_color(
  self : HostDeviceHub,
  color : PlatformColor,
) -> ColorToken {
  resolve_platform_color(color, self.state.color_scheme)
}

///|
/// Update the active `ColorScheme` and notify all `appearance_sub` listeners.
pub fn HostDeviceHub::set_color_scheme(
  self : HostDeviceHub,
  scheme : ColorScheme,
) -> Unit {
  if self.state.color_scheme == scheme {
    return
  }
  self.state = { ..self.state, color_scheme: scheme, }
  let snap : Array[(ColorScheme) -> Unit] = []
  for _, cb in self.appearance_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(scheme)
  }
}

///|
/// Update the active `WindowDimensions` and notify all `dimensions_sub` listeners.
pub fn HostDeviceHub::set_dimensions(
  self : HostDeviceHub,
  dims : WindowDimensions,
) -> Unit {
  if self.state.dimensions == dims {
    return
  }
  self.state = { ..self.state, dimensions: dims, }
  let snap : Array[(WindowDimensions) -> Unit] = []
  for _, cb in self.dimensions_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(dims)
  }
}

///|
/// Update the active `AppLifecycleState` and notify all `app_state_sub` listeners.
pub fn HostDeviceHub::set_app_state(
  self : HostDeviceHub,
  next : AppLifecycleState,
) -> Unit {
  if self.state.app_state == next {
    return
  }
  self.state = { ..self.state, app_state: next, }
  let snap : Array[(AppLifecycleState) -> Unit] = []
  for _, cb in self.app_state_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(next)
  }
}

///|
/// Update the active `KeyboardState` and notify all `keyboard_sub` listeners.
pub fn HostDeviceHub::set_keyboard(
  self : HostDeviceHub,
  kb : KeyboardState,
) -> Unit {
  if self.state.keyboard == kb {
    return
  }
  self.state = { ..self.state, keyboard: kb, }
  let snap : Array[(KeyboardState) -> Unit] = []
  for _, cb in self.keyboard_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(kb)
  }
}

///|
/// Update the active `AccessibilityState` and notify all `accessibility_sub` listeners.
pub fn HostDeviceHub::set_accessibility(
  self : HostDeviceHub,
  acc : AccessibilityState,
) -> Unit {
  if self.state.accessibility == acc {
    return
  }
  self.state = { ..self.state, accessibility: acc, }
  let snap : Array[(AccessibilityState) -> Unit] = []
  for _, cb in self.accessibility_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(acc)
  }
}

///|
/// Update the active `LayoutDirection` (`Ltr`/`Rtl`) and notify all `direction_sub` listeners.
pub fn HostDeviceHub::set_layout_direction(
  self : HostDeviceHub,
  dir : LayoutDirection,
) -> Unit {
  if self.state.direction == dir {
    return
  }
  self.state = { ..self.state, direction: dir, }
  let snap : Array[(LayoutDirection) -> Unit] = []
  for _, cb in self.direction_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(dir)
  }
}

///|
/// Update the recorded `StatusBarStyle` on `self`.
pub fn HostDeviceHub::set_status_bar_style(
  self : HostDeviceHub,
  style : StatusBarStyle,
) -> Unit {
  self.state = { ..self.state, status_bar: style, }
}

///|
/// Update the recorded safe-area `Insets` on `self` and notify all `safe_area_sub` listeners.
pub fn HostDeviceHub::set_safe_area(
  self : HostDeviceHub,
  insets : Insets,
) -> Unit {
  if self.state.safe_area == insets {
    return
  }
  self.state = { ..self.state, safe_area: insets, }
  let snap : Array[(Insets) -> Unit] = []
  for _, cb in self.safe_area_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(insets)
  }
}

///|
/// Deliver an incoming OS deep link URL to all `linking_sub` listeners.
pub fn HostDeviceHub::emit_deep_link(
  self : HostDeviceHub,
  url : String,
) -> Unit {
  let snap : Array[(String) -> Unit] = []
  for _, cb in self.linking_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(url)
  }
}

///|
/// Register a low-level back-press handler (`bottom=true` runs after normal screen handlers, e.g. for `NativeRouter`).
/// Returns an unsubscribe closure.
pub fn HostDeviceHub::register_back_handler(
  self : HostDeviceHub,
  handler : () -> Bool,
  bottom~ : Bool = false,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.back_handlers.push((id, bottom, handler))
  fn() {
    for i = 0; i < self.back_handlers.length(); i = i + 1 {
      if self.back_handlers[i].0 == id {
        ignore(self.back_handlers.remove(i))
        break
      }
    }
  }
}

///|
/// Trigger a platform Back press, running normal handlers in LIFO order first and then bottom handlers (such as `NativeRouter`).
/// Returns `true` if any handler consumed the press, or `false` if the app should exit.
pub fn HostDeviceHub::trigger_back(self : HostDeviceHub) -> Bool {
  let normal : Array[() -> Bool] = []
  let bottom_list : Array[() -> Bool] = []
  for entry in self.back_handlers {
    if entry.1 {
      bottom_list.push(entry.2)
    } else {
      normal.push(entry.2)
    }
  }
  let mut i = normal.length() - 1
  while i >= 0 {
    if normal[i]() {
      return true
    }
    i -= 1
  }
  let mut j = bottom_list.length() - 1
  while j >= 0 {
    if bottom_list[j]() {
      return true
    }
    j -= 1
  }
  false
}

///|
let next_device_hub_sub_id : Ref[Int32] = { val: 1, }

///|
fn alloc_device_hub_sub_id() -> Int32 {
  let id = next_device_hub_sub_id.val
  next_device_hub_sub_id.val = id + 1
  id
}

///|
/// Read whether the host window is currently active/key (`true` by default).
pub fn HostDeviceHub::window_active(self : HostDeviceHub) -> Bool {
  self.window_active_flag
}

///|
/// Update whether the host window is currently active/key and notify all listeners.
pub fn HostDeviceHub::set_window_active(
  self : HostDeviceHub,
  active : Bool,
) -> Unit {
  if self.window_active_flag == active {
    return
  }
  self.window_active_flag = active
  let snap : Array[(Bool) -> Unit] = []
  for _, cb in self.window_active_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(active)
  }
}

///|
/// Read the active `@TailwindTokens.DesignSystemSpec` (e.g. `default`, `shadcn`, `8bit`).
pub fn HostDeviceHub::design_system(
  self : HostDeviceHub,
) -> @TailwindTokens.DesignSystemSpec {
  self.active_design
}

///|
/// Switch the active `@TailwindTokens.DesignSystemSpec` and notify all listeners.
pub fn HostDeviceHub::set_design_system(
  self : HostDeviceHub,
  design : @TailwindTokens.DesignSystemSpec,
) -> Unit {
  self.active_design = design
  let snap : Array[(@TailwindTokens.DesignSystemSpec) -> Unit] = []
  for _, cb in self.design_system_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(design)
  }
}

///|
/// Read a named subtree theme override (`@TailwindTokens.DesignSystemSpec` and optional forced dark mode).
pub fn HostDeviceHub::scoped_design(
  self : HostDeviceHub,
  scope : String,
) -> (@TailwindTokens.DesignSystemSpec, Bool?)? {
  self.scoped_designs.get(scope)
}

///|
/// Snapshot all registered subtree theme overrides as `(scope, design, dark_opt)`.
pub fn HostDeviceHub::scoped_designs_snapshot(
  self : HostDeviceHub,
) -> Array[(String, @TailwindTokens.DesignSystemSpec, Bool?)] {
  let out : Array[(String, @TailwindTokens.DesignSystemSpec, Bool?)] = []
  self.scoped_designs.each(fn(scope, entry) {
    out.push((scope, entry.0, entry.1))
  })
  out
}

///|
/// Register or update a named subtree `@TailwindTokens.DesignSystemSpec` override and notify listeners.
pub fn HostDeviceHub::set_scoped_design(
  self : HostDeviceHub,
  scope : String,
  design : @TailwindTokens.DesignSystemSpec,
  dark? : Bool,
) -> Unit {
  self.scoped_designs[scope] = (design, dark)
  let snap : Array[(String, @TailwindTokens.DesignSystemSpec, Bool?) -> Unit] = []
  for _, cb in self.scoped_design_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(scope, design, dark)
  }
}

///|
/// Subscribe to named subtree `@TailwindTokens.DesignSystemSpec` changes on `hub`.
pub fn HostDeviceHub::on_scoped_design(
  self : HostDeviceHub,
  cb : (String, @TailwindTokens.DesignSystemSpec, Bool?) -> Unit,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.scoped_design_subs[id] = cb
  () => self.scoped_design_subs.remove(id)
}

///|
/// Register a low-level listener for `ColorScheme` changes. Returns an unsubscribe closure.
pub fn HostDeviceHub::on_color_scheme(
  self : HostDeviceHub,
  cb : (ColorScheme) -> Unit,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.appearance_subs[id] = cb
  () => self.appearance_subs.remove(id)
}

///|
/// Register a low-level listener for window active/key changes. Returns an unsubscribe closure.
pub fn HostDeviceHub::on_window_active(
  self : HostDeviceHub,
  cb : (Bool) -> Unit,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.window_active_subs[id] = cb
  () => self.window_active_subs.remove(id)
}

///|
/// Register a low-level listener for `@TailwindTokens.DesignSystemSpec` changes. Returns an unsubscribe closure.
pub fn HostDeviceHub::on_design_system(
  self : HostDeviceHub,
  cb : (@TailwindTokens.DesignSystemSpec) -> Unit,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.design_system_subs[id] = cb
  () => self.design_system_subs.remove(id)
}

///|
/// Register a low-level listener for `AccessibilityState` changes. Returns an unsubscribe closure.
pub fn HostDeviceHub::on_accessibility(
  self : HostDeviceHub,
  cb : (AccessibilityState) -> Unit,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.accessibility_subs[id] = cb
  () => self.accessibility_subs.remove(id)
}

///|
/// Register a low-level listener for `LayoutDirection` changes. Returns an unsubscribe closure.
pub fn HostDeviceHub::on_direction(
  self : HostDeviceHub,
  cb : (LayoutDirection) -> Unit,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.direction_subs[id] = cb
  () => self.direction_subs.remove(id)
}

///|
/// Register a low-level listener for safe-area `Insets` changes. Returns an unsubscribe closure.
pub fn HostDeviceHub::on_safe_area(
  self : HostDeviceHub,
  cb : (Insets) -> Unit,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.safe_area_subs[id] = cb
  () => self.safe_area_subs.remove(id)
}

///|
/// Register a low-level listener for `WindowDimensions` changes. Returns an unsubscribe closure.
pub fn HostDeviceHub::on_dimensions(
  self : HostDeviceHub,
  cb : (WindowDimensions) -> Unit,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.dimensions_subs[id] = cb
  () => self.dimensions_subs.remove(id)
}

///|
/// Register a low-level listener for `AppLifecycleState` changes. Returns an unsubscribe closure.
pub fn HostDeviceHub::on_app_state(
  self : HostDeviceHub,
  cb : (AppLifecycleState) -> Unit,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.app_state_subs[id] = cb
  () => self.app_state_subs.remove(id)
}

///|
/// Register a low-level listener for incoming deep link URLs. Returns an unsubscribe closure.
pub fn HostDeviceHub::on_deep_link(
  self : HostDeviceHub,
  cb : (String) -> Unit,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.linking_subs[id] = cb
  () => self.linking_subs.remove(id)
}

///|
/// Register a low-level listener for `KeyboardState` changes. Returns an unsubscribe closure.
pub fn HostDeviceHub::on_keyboard(
  self : HostDeviceHub,
  cb : (KeyboardState) -> Unit,
) -> () -> Unit {
  let id = alloc_device_hub_sub_id()
  self.keyboard_subs[id] = cb
  () => self.keyboard_subs.remove(id)
}

///|
/// One environment change for `HostDeviceHub`. There is one variant per
/// `HostDeviceHub::set_*` setter, so every engine (native shells, JS engines,
/// test drivers) can send OS events through `HostDeviceHub::apply` alone.
pub(all) enum DeviceChange {
  Dimensions(WindowDimensions)
  SafeArea(Insets)
  ColorScheme(ColorScheme)
  Accessibility(AccessibilityState)
  Keyboard(KeyboardState)
  LayoutDirection(LayoutDirection)
  AppState(AppLifecycleState)
  WindowActive(Bool)
  StatusBarStyle(StatusBarStyle)
  DesignSystem(@TailwindTokens.DesignSystemSpec)
  ScopedDesign(
    scope~ : String,
    design~ : @TailwindTokens.DesignSystemSpec,
    dark~ : Bool?,
  )
}

///|
/// Apply one `DeviceChange` by dispatching to the matching setter. Listener
/// notification and the unchanged-value short-circuit stay in the setters.
pub fn HostDeviceHub::apply(
  self : HostDeviceHub,
  change : DeviceChange,
) -> Unit {
  match change {
    Dimensions(dims) => self.set_dimensions(dims)
    SafeArea(insets) => self.set_safe_area(insets)
    ColorScheme(scheme) => self.set_color_scheme(scheme)
    Accessibility(acc) => self.set_accessibility(acc)
    Keyboard(kb) => self.set_keyboard(kb)
    LayoutDirection(dir) => self.set_layout_direction(dir)
    AppState(next) => self.set_app_state(next)
    WindowActive(active) => self.set_window_active(active)
    StatusBarStyle(style) => self.set_status_bar_style(style)
    DesignSystem(design) => self.set_design_system(design)
    ScopedDesign(scope~, design~, dark~) =>
      self.set_scoped_design(scope, design, dark?)
  }
}

///|
/// Apply `changes` in order (e.g. one OS notification batch).
pub fn HostDeviceHub::apply_all(
  self : HostDeviceHub,
  changes : Array[DeviceChange],
) -> Unit {
  for change in changes {
    self.apply(change)
  }
}
