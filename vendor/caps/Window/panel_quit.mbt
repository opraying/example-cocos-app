///|
/// Spotlight-style panel configuration, `box-none` interactive-rect hit-testing,
/// and quit-inhibitor interception (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Window z-order layer for floating/Spotlight panels.
#derive(Eq, Debug)
pub(all) enum PanelLayer {
  Normal
  Floating
  StatusBar
  PopUpMenu
  ScreenSaver
}

///|
pub fn PanelLayer::to_wire_string(self : PanelLayer) -> String {
  match self {
    Normal => "normal"
    Floating => "floating"
    StatusBar => "statusBar"
    PopUpMenu => "popUpMenu"
    ScreenSaver => "screenSaver"
  }
}

///|
pub fn PanelLayer::from_wire_string(raw : String) -> PanelLayer {
  match raw.trim().to_owned().to_lower() {
    "floating" => Floating
    "statusbar" | "status_bar" | "status-bar" => StatusBar
    "popupmenu" | "popup_menu" | "pop_up_menu" | "popup-menu" => PopUpMenu
    "screensaver" | "screen_saver" | "screen-saver" => ScreenSaver
    _ => Normal
  }
}

///|
pub impl Show for PanelLayer with fn output(self, logger) {
  logger.write_string(self.to_wire_string())
}

///|
/// Declarative Spotlight / utility panel behavior specification.
#derive(Eq, Debug)
pub(all) struct PanelSpec {
  non_activating : Bool
  hide_on_blur : Bool
  fit_content : Bool
  all_workspaces : Bool
  layer : PanelLayer
}

///|
pub fn PanelSpec::new(
  non_activating~ : Bool = true,
  hide_on_blur~ : Bool = true,
  fit_content~ : Bool = false,
  all_workspaces~ : Bool = false,
  layer~ : PanelLayer = Floating,
) -> PanelSpec {
  { non_activating, hide_on_blur, fit_content, all_workspaces, layer, }
}

///|
/// Preset for a Spotlight-style launcher overlay: non-activating, hides on blur,
/// fits content, visible across all workspaces/Spaces, floating layer.
pub fn PanelSpec::spotlight() -> PanelSpec {
  {
    non_activating: true,
    hide_on_blur: true,
    fit_content: true,
    all_workspaces: true,
    layer: Floating,
  }
}

///|
/// Derive a `PanelSpec` from an existing `WindowSpecV2`.
pub fn PanelSpec::from_window_spec_v2(
  spec : WindowSpecV2,
  layer~ : PanelLayer = Floating,
) -> PanelSpec {
  let eff_layer = if spec.floating { layer } else { Normal }
  {
    non_activating: spec.non_activating,
    hide_on_blur: spec.hide_on_blur,
    fit_content: spec.fit_content,
    all_workspaces: spec.all_workspaces,
    layer: eff_layer,
  }
}

///|
/// Window pointer hit-test mode (`box-none` / click-through / interactive rects).
#derive(Eq, Debug)
pub(all) enum HitTestMode {
  All
  PassThrough
  InteractiveRects(Array[DisplayRect])
}

///|
/// Pure hit-test predicate: returns `true` when pointer `(x, y)` in window-local
/// DIP coordinates should be captured by the window rather than passed through.
pub fn hit_test_captures_point(
  mode : HitTestMode,
  x : Double,
  y : Double,
) -> Bool {
  if x.is_nan() || y.is_nan() {
    return false
  }
  match mode {
    All => true
    PassThrough => false
    InteractiveRects(rects) => rects_contain_point(rects, x, y)
  }
}

///|
/// Cause of an application termination / quit request.
#derive(Eq, Debug)
pub(all) enum QuitReason {
  UserCommand
  SystemLogout
  SystemShutdown
  LastWindowClosed
  Programmatic
}

///|
pub fn QuitReason::to_wire_string(self : QuitReason) -> String {
  match self {
    UserCommand => "userCommand"
    SystemLogout => "systemLogout"
    SystemShutdown => "systemShutdown"
    LastWindowClosed => "lastWindowClosed"
    Programmatic => "programmatic"
  }
}

///|
pub fn QuitReason::from_wire_string(raw : String) -> QuitReason {
  match raw.trim().to_owned().to_lower() {
    "systemlogout" | "system_logout" | "logout" => SystemLogout
    "systemshutdown" | "system_shutdown" | "shutdown" => SystemShutdown
    "lastwindowclosed" | "last_window_closed" => LastWindowClosed
    "programmatic" => Programmatic
    _ => UserCommand
  }
}

///|
pub impl Show for QuitReason with fn output(self, logger) {
  logger.write_string(self.to_wire_string())
}

///|
/// Outcome returned by a quit interceptor (`Allow`, `Cancel(reason)`, `Defer(reason)`).
#derive(Eq, Debug)
pub(all) enum QuitDecision {
  Allow
  Cancel(String)
  Defer(String)
}

///|
pub fn QuitDecision::allows_immediate_quit(self : QuitDecision) -> Bool {
  match self {
    Allow => true
    Cancel(_) | Defer(_) => false
  }
}

///|
/// Pure helper to evaluate a quit request against an optional interceptor.
/// Defaults to `QuitDecision::Allow` when no interceptor is installed.
pub fn evaluate_quit_request(
  interceptor : ((QuitReason) -> QuitDecision)?,
  reason : QuitReason,
) -> QuitDecision {
  match interceptor {
    Some(f) => f(reason)
    None => Allow
  }
}

// ============================================================================
// Defaulted `WindowManagerDriver` implementations (backward-compatible)
// ============================================================================

///|
impl WindowManagerDriver with fn configure_panel(_self, _window_id, _spec) {
  false
}

///|
impl WindowManagerDriver with fn set_hit_test_mode(_self, _window_id, _mode) {
  false
}

///|
impl WindowManagerDriver with fn set_quit_interceptor(_self, _handler) {
  false
}

///|
impl WindowManagerDriver with fn request_quit(_self, _reason) {
  QuitDecision::Allow
}

// ============================================================================
// `MemoryWindowManager` panel, hit-test, and quit-interceptor support
// ============================================================================

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn configure_panel(
  self,
  window_id,
  spec,
) {
  if trim_ascii(window_id) == "" {
    return false
  }
  self.panel_specs.set(window_id, spec)
  true
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn set_hit_test_mode(
  self,
  window_id,
  mode,
) {
  if trim_ascii(window_id) == "" {
    return false
  }
  let stored = match mode {
    InteractiveRects(rects) => HitTestMode::InteractiveRects(rects.copy())
    _ => mode
  }
  self.hit_test_modes.set(window_id, stored)
  true
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn set_quit_interceptor(
  self,
  handler,
) {
  self.quit_interceptor = handler
  true
}

///|
pub impl WindowManagerDriver for MemoryWindowManager with fn request_quit(
  self,
  reason,
) {
  evaluate_quit_request(self.quit_interceptor, reason)
}

///|
pub fn MemoryWindowManager::panel_spec(
  self : MemoryWindowManager,
  window_id : String,
) -> PanelSpec? {
  self.panel_specs.get(window_id)
}

///|
pub fn MemoryWindowManager::hit_test_mode(
  self : MemoryWindowManager,
  window_id : String,
) -> HitTestMode {
  self.hit_test_modes.get(window_id).unwrap_or(HitTestMode::All)
}

///|
pub fn MemoryWindowManager::hit_test_point(
  self : MemoryWindowManager,
  window_id : String,
  x : Double,
  y : Double,
) -> Bool {
  hit_test_captures_point(self.hit_test_mode(window_id), x, y)
}

///|
pub fn MemoryWindowManager::has_quit_interceptor(
  self : MemoryWindowManager,
) -> Bool {
  !(self.quit_interceptor is None)
}
