///|
/// Unified runtime OS permission flow & System Settings drag-guide panel spec.

///|
#derive(Eq, Debug)
pub(all) enum PermissionKind {
  Camera
  Microphone
  ScreenRecording
  Accessibility
  Notifications
  Location
  Photos
  Contacts
}

///|
#derive(Eq, Debug)
pub(all) enum PermissionStatus {
  Granted
  Denied
  NotDetermined
  Restricted
}

///|
#derive(Eq, Debug)
pub(all) struct PermissionGuideSpec {
  app_name : String
  kind : PermissionKind
  settings_pane_rect : (Double, Double, Double, Double)?
  instructions : String
}

///|
pub(open) trait PermissionDriver {
  fn check_status(Self, PermissionKind) -> PermissionStatus
  fn request_permission(Self, PermissionKind) -> PermissionStatus
  fn request_permission_async(Self, PermissionKind, (PermissionStatus) -> Unit) -> Unit = _
  fn open_system_settings(Self, PermissionKind) -> Bool
  fn show_guide_panel(Self, PermissionGuideSpec) -> Bool
  fn hide_guide_panel(Self) -> Unit
  fn check_tcc(Self, DesktopTccKind) -> PermissionStatus = _
  fn request_tcc(Self, DesktopTccKind) -> PermissionStatus = _
  fn guide_tcc(Self, DesktopTccKind) -> PermissionGuideSpec = _
}

///|
impl PermissionDriver with fn request_permission_async(self, kind, on_result) {
  on_result(self.request_permission(kind))
}

///|
pub struct MemoryPermissionDriver {
  priv statuses : Map[String, PermissionStatus]
  priv mut guide_visible : Bool
  priv mut last_guide : PermissionGuideSpec?
  priv settings_opened : Array[PermissionKind]
  priv tcc_statuses : Map[String, PermissionStatus]
  priv tcc_guides_requested : Array[DesktopTccKind]
}

///|
fn perm_key(k : PermissionKind) -> String {
  match k {
    Camera => "camera"
    Microphone => "microphone"
    ScreenRecording => "screen_recording"
    Accessibility => "accessibility"
    Notifications => "notifications"
    Location => "location"
    Photos => "photos"
    Contacts => "contacts"
  }
}

///|
pub fn MemoryPermissionDriver::new() -> MemoryPermissionDriver {
  {
    statuses: Map([]),
    guide_visible: false,
    last_guide: None,
    settings_opened: [],
    tcc_statuses: Map([]),
    tcc_guides_requested: [],
  }
}

///|
pub fn MemoryPermissionDriver::set_status(
  self : MemoryPermissionDriver,
  kind : PermissionKind,
  status : PermissionStatus,
) -> Unit {
  self.statuses.set(perm_key(kind), status)
}

///|
pub fn MemoryPermissionDriver::is_guide_visible(
  self : MemoryPermissionDriver,
) -> Bool {
  self.guide_visible
}

///|
pub fn MemoryPermissionDriver::last_guide(
  self : MemoryPermissionDriver,
) -> PermissionGuideSpec? {
  self.last_guide
}

///|
pub fn MemoryPermissionDriver::settings_open_count(
  self : MemoryPermissionDriver,
) -> Int32 {
  self.settings_opened.length()
}

///|
pub impl PermissionDriver for MemoryPermissionDriver with fn check_status(
  self,
  kind,
) {
  self.statuses.get(perm_key(kind)).unwrap_or(NotDetermined)
}

///|
pub impl PermissionDriver for MemoryPermissionDriver with fn request_permission(
  self,
  kind,
) {
  match PermissionDriver::check_status(self, kind) {
    NotDetermined => {
      self.statuses.set(perm_key(kind), Granted)
      Granted
    }
    other => other
  }
}

///|
pub impl PermissionDriver for MemoryPermissionDriver with fn open_system_settings(
  self,
  kind,
) {
  self.settings_opened.push(kind)
  true
}

///|
pub impl PermissionDriver for MemoryPermissionDriver with fn show_guide_panel(
  self,
  spec,
) {
  self.last_guide = Some(spec)
  self.guide_visible = true
  true
}

///|
pub impl PermissionDriver for MemoryPermissionDriver with fn hide_guide_panel(
  self,
) {
  self.guide_visible = false
}

///|
pub struct PermissionFlow {
  app_name : String
  priv driver : &PermissionDriver
}

///|
pub fn[D : PermissionDriver] PermissionFlow::new(
  app_name : String,
  driver : D,
) -> PermissionFlow {
  { app_name, driver, }
}

///|
pub fn PermissionFlow::new_dyn(
  app_name : String,
  driver : &PermissionDriver,
) -> PermissionFlow {
  { app_name, driver, }
}

///|
pub fn PermissionFlow::status(
  self : PermissionFlow,
  kind : PermissionKind,
) -> PermissionStatus {
  self.driver.check_status(kind)
}

///|
pub fn PermissionFlow::ensure_or_guide(
  self : PermissionFlow,
  kind : PermissionKind,
  settings_pane_rect~ : (Double, Double, Double, Double)? = None,
) -> PermissionStatus {
  let cur = self.driver.check_status(kind)
  if cur == Granted {
    self.driver.hide_guide_panel()
    return Granted
  }
  let next = if cur == NotDetermined {
    self.driver.request_permission(kind)
  } else {
    cur
  }
  if next == Granted {
    self.driver.hide_guide_panel()
    return Granted
  }
  ignore(self.driver.open_system_settings(kind))
  ignore(
    self.driver.show_guide_panel({
      app_name: self.app_name,
      kind,
      settings_pane_rect,
      instructions: "Enable access for \{self.app_name} in System Settings.",
    }),
  )
  next
}

///|
pub fn PermissionFlow::request_async(
  self : PermissionFlow,
  kind : PermissionKind,
  on_result : (PermissionStatus) -> Unit,
  settings_pane_rect~ : (Double, Double, Double, Double)? = None,
) -> Unit {
  let cur = self.driver.check_status(kind)
  if cur == Granted {
    self.driver.hide_guide_panel()
    on_result(Granted)
    return
  }
  let finish = fn(next : PermissionStatus) {
    if next == Granted {
      self.driver.hide_guide_panel()
    } else {
      ignore(self.driver.open_system_settings(kind))
      ignore(
        self.driver.show_guide_panel({
          app_name: self.app_name,
          kind,
          settings_pane_rect,
          instructions: "Enable access for \{self.app_name} in System Settings.",
        }),
      )
    }
    on_result(next)
  }
  if cur == NotDetermined {
    self.driver.request_permission_async(kind, finish)
  } else {
    finish(cur)
  }
}

///|
pub fn PermissionFlow::dismiss_guide(self : PermissionFlow) -> Unit {
  self.driver.hide_guide_panel()
}
