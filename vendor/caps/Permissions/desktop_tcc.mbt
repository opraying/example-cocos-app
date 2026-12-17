///|
/// macOS / Desktop TCC (Transparency, Consent, and Control) permission matrix,
/// System Settings deep links, drag-guide capability metadata, and
/// backward-compatible defaulted hooks on `PermissionDriver` & `PermissionFlow`.

///|
/// Desktop / macOS TCC privacy categories. Kept as a companion enum to
/// `PermissionKind` so existing exhaustive matches over `PermissionKind` remain
/// 100% source-compatible.
#derive(Eq, Debug)
pub(all) enum DesktopTccKind {
  Accessibility
  ScreenRecording
  InputMonitoring
  FullDiskAccess
  AppManagement
  DeveloperTools
  Microphone
  Camera
  Calendars
  Reminders
  Contacts
  Bluetooth
  MediaAppleMusic
  Health
}

///|
/// Maps overlapping `DesktopTccKind` values to their portable `PermissionKind`
/// counterpart when one exists.
pub fn DesktopTccKind::to_permission_kind(
  self : DesktopTccKind,
) -> PermissionKind? {
  match self {
    Accessibility => Some(PermissionKind::Accessibility)
    ScreenRecording => Some(PermissionKind::ScreenRecording)
    Microphone => Some(PermissionKind::Microphone)
    Camera => Some(PermissionKind::Camera)
    Contacts => Some(PermissionKind::Contacts)
    InputMonitoring
    | FullDiskAccess
    | AppManagement
    | DeveloperTools
    | Calendars
    | Reminders
    | Bluetooth
    | MediaAppleMusic
    | Health => None
  }
}

///|
fn tcc_key(kind : DesktopTccKind) -> String {
  match kind {
    Accessibility => "tcc_accessibility"
    ScreenRecording => "tcc_screen_recording"
    InputMonitoring => "tcc_input_monitoring"
    FullDiskAccess => "tcc_full_disk_access"
    AppManagement => "tcc_app_management"
    DeveloperTools => "tcc_developer_tools"
    Microphone => "tcc_microphone"
    Camera => "tcc_camera"
    Calendars => "tcc_calendars"
    Reminders => "tcc_reminders"
    Contacts => "tcc_contacts"
    Bluetooth => "tcc_bluetooth"
    MediaAppleMusic => "tcc_media_apple_music"
    Health => "tcc_health"
  }
}

///|
/// Returns the exact macOS System Settings Privacy & Security deep-link URL
/// (`x-apple.systempreferences:com.apple.preference.security?Privacy_*`) for `kind`.
pub fn macos_tcc_settings_url(kind : DesktopTccKind) -> String {
  let anchor = match kind {
    Accessibility => "Privacy_Accessibility"
    ScreenRecording => "Privacy_ScreenCapture"
    InputMonitoring => "Privacy_ListenEvent"
    FullDiskAccess => "Privacy_AllFiles"
    AppManagement => "Privacy_AppBundles"
    DeveloperTools => "Privacy_DevTools"
    Microphone => "Privacy_Microphone"
    Camera => "Privacy_Camera"
    Calendars => "Privacy_Calendars"
    Reminders => "Privacy_Reminders"
    Contacts => "Privacy_Contacts"
    Bluetooth => "Privacy_Bluetooth"
    MediaAppleMusic => "Privacy_Media"
    Health => "Privacy_Health"
  }
  "x-apple.systempreferences:com.apple.preference.security?\{anchor}"
}

///|
/// Returns the localized English macOS System Settings pane title for `kind`.
/// Pass `macos_26_or_later=true` to use updated macOS 26+ pane naming
/// (e.g., `"Screen & System Audio Recording"`).
pub fn macos_tcc_display_title(
  kind : DesktopTccKind,
  macos_26_or_later~ : Bool = false,
) -> String {
  match kind {
    Accessibility => "Accessibility"
    ScreenRecording =>
      if macos_26_or_later {
        "Screen & System Audio Recording"
      } else {
        "Screen Recording"
      }
    InputMonitoring => "Input Monitoring"
    FullDiskAccess => "Full Disk Access"
    AppManagement => "App Management"
    DeveloperTools => "Developer Tools"
    Microphone => "Microphone"
    Camera => "Camera"
    Calendars => "Calendars"
    Reminders => "Reminders"
    Contacts => "Contacts"
    Bluetooth => "Bluetooth"
    MediaAppleMusic => "Media & Apple Music"
    Health => "Health"
  }
}

///|
/// Returns `true` for macOS Privacy panes that accept dragging the `.app`
/// bundle into System Settings (admin-controlled desktop TCC panes).
pub fn macos_tcc_supports_drag_guide(kind : DesktopTccKind) -> Bool {
  match kind {
    Accessibility
    | ScreenRecording
    | InputMonitoring
    | FullDiskAccess
    | AppManagement
    | DeveloperTools => true
    Microphone
    | Camera
    | Calendars
    | Reminders
    | Contacts
    | Bluetooth
    | MediaAppleMusic
    | Health => false
  }
}

///|
fn build_tcc_guide_spec(
  app_name : String,
  kind : DesktopTccKind,
  settings_pane_rect : (Double, Double, Double, Double)?,
) -> PermissionGuideSpec {
  let title = macos_tcc_display_title(kind)
  let url = macos_tcc_settings_url(kind)
  let label = if app_name.trim().to_owned() == "" {
    "this app"
  } else {
    app_name
  }
  let instructions = if macos_tcc_supports_drag_guide(kind) {
    "Open System Settings > Privacy & Security > \{title} (\{url}) and drag or enable \{label}."
  } else {
    "Open System Settings > Privacy & Security > \{title} (\{url}) and enable access for \{label}."
  }
  {
    app_name,
    kind: kind.to_permission_kind().unwrap_or(PermissionKind::Accessibility),
    settings_pane_rect,
    instructions,
  }
}

///|
/// Default `PermissionDriver` fallback: delegates overlapping kinds to
/// `check_status` and returns `NotDetermined` for desktop-only TCC kinds.
impl PermissionDriver with fn check_tcc(self, kind) {
  match kind.to_permission_kind() {
    Some(pk) => self.check_status(pk)
    None => PermissionStatus::NotDetermined
  }
}

///|
/// Default `PermissionDriver` fallback: delegates overlapping kinds to
/// `request_permission` and falls back to `check_tcc` for desktop-only kinds.
impl PermissionDriver with fn request_tcc(self, kind) {
  match kind.to_permission_kind() {
    Some(pk) => self.request_permission(pk)
    None => self.check_tcc(kind)
  }
}

///|
/// Default `PermissionDriver` fallback: synthesizes a `PermissionGuideSpec`
/// populated with the macOS TCC title, drag-guide hint, and deep-link URL.
impl PermissionDriver with fn guide_tcc(_self, kind) {
  build_tcc_guide_spec("", kind, None)
}

///|
/// Configures the simulated TCC permission status for `kind` on `MemoryPermissionDriver`.
/// When `kind` overlaps with `PermissionKind`, both maps stay synchronized.
pub fn MemoryPermissionDriver::set_tcc_status(
  self : MemoryPermissionDriver,
  kind : DesktopTccKind,
  status : PermissionStatus,
) -> Unit {
  self.tcc_statuses.set(tcc_key(kind), status)
  match kind.to_permission_kind() {
    Some(pk) => self.statuses.set(perm_key(pk), status)
    None => ()
  }
}

///|
/// Returns how many times `guide_tcc` was invoked on `MemoryPermissionDriver`.
pub fn MemoryPermissionDriver::tcc_guide_count(
  self : MemoryPermissionDriver,
) -> Int32 {
  self.tcc_guides_requested.length()
}

///|
pub impl PermissionDriver for MemoryPermissionDriver with fn check_tcc(
  self,
  kind,
) {
  match self.tcc_statuses.get(tcc_key(kind)) {
    Some(st) => st
    None =>
      match kind.to_permission_kind() {
        Some(pk) => self.statuses.get(perm_key(pk)).unwrap_or(NotDetermined)
        None => NotDetermined
      }
  }
}

///|
pub impl PermissionDriver for MemoryPermissionDriver with fn request_tcc(
  self,
  kind,
) {
  match PermissionDriver::check_tcc(self, kind) {
    NotDetermined => {
      self.set_tcc_status(kind, Granted)
      Granted
    }
    other => other
  }
}

///|
pub impl PermissionDriver for MemoryPermissionDriver with fn guide_tcc(
  self,
  kind,
) {
  self.tcc_guides_requested.push(kind)
  build_tcc_guide_spec("", kind, None)
}

///|
/// Checks the current desktop TCC authorization status for `kind`.
pub fn PermissionFlow::check_tcc(
  self : PermissionFlow,
  kind : DesktopTccKind,
) -> PermissionStatus {
  self.driver.check_tcc(kind)
}

///|
/// Requests desktop TCC authorization for `kind`.
pub fn PermissionFlow::request_tcc(
  self : PermissionFlow,
  kind : DesktopTccKind,
) -> PermissionStatus {
  self.driver.request_tcc(kind)
}

///|
/// Produces a `PermissionGuideSpec` for `kind`, enriching `app_name` and
/// `settings_pane_rect` from this `PermissionFlow`.
pub fn PermissionFlow::guide_tcc(
  self : PermissionFlow,
  kind : DesktopTccKind,
  settings_pane_rect~ : (Double, Double, Double, Double)? = None,
) -> PermissionGuideSpec {
  let base = self.driver.guide_tcc(kind)
  let resolved_app = if base.app_name.trim().to_owned() == "" {
    self.app_name
  } else {
    base.app_name
  }
  let resolved_rect = match settings_pane_rect {
    Some(_) => settings_pane_rect
    None => base.settings_pane_rect
  }
  if base.app_name.trim().to_owned() == "" {
    build_tcc_guide_spec(resolved_app, kind, resolved_rect)
  } else {
    {
      app_name: resolved_app,
      kind: base.kind,
      settings_pane_rect: resolved_rect,
      instructions: base.instructions,
    }
  }
}

///|
/// Checks or requests a desktop TCC permission and automatically presents the
/// System Settings guide panel when not granted.
pub fn PermissionFlow::ensure_tcc_or_guide(
  self : PermissionFlow,
  kind : DesktopTccKind,
  settings_pane_rect~ : (Double, Double, Double, Double)? = None,
) -> PermissionStatus {
  let cur = self.driver.check_tcc(kind)
  if cur == Granted {
    self.driver.hide_guide_panel()
    return Granted
  }
  let next = if cur == NotDetermined {
    self.driver.request_tcc(kind)
  } else {
    cur
  }
  if next == Granted {
    self.driver.hide_guide_panel()
    return Granted
  }
  match kind.to_permission_kind() {
    Some(pk) => ignore(self.driver.open_system_settings(pk))
    None => ()
  }
  let spec = self.guide_tcc(kind, settings_pane_rect~)
  ignore(self.driver.show_guide_panel(spec))
  next
}
