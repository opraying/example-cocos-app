///|
test "macos_tcc_settings_url, display titles, and drag-guide matrix cover all 14 kinds" {
  let all_kinds : Array[@permissions.DesktopTccKind] = [
    Accessibility,
    ScreenRecording,
    InputMonitoring,
    FullDiskAccess,
    AppManagement,
    DeveloperTools,
    Microphone,
    Camera,
    Calendars,
    Reminders,
    Contacts,
    Bluetooth,
    MediaAppleMusic,
    Health,
  ]
  for kind in all_kinds {
    let url = @permissions.macos_tcc_settings_url(kind)
    assert_true(
      url.has_prefix(
        "x-apple.systempreferences:com.apple.preference.security?Privacy_",
      ),
    )
    let title = @permissions.macos_tcc_display_title(kind)
    assert_true(title != "")
  }

  assert_eq(
    @permissions.macos_tcc_settings_url(
      @permissions.DesktopTccKind::Accessibility,
    ),
    "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
  )
  assert_eq(
    @permissions.macos_tcc_settings_url(
      @permissions.DesktopTccKind::ScreenRecording,
    ),
    "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture",
  )
  assert_eq(
    @permissions.macos_tcc_settings_url(
      @permissions.DesktopTccKind::InputMonitoring,
    ),
    "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent",
  )
  assert_eq(
    @permissions.macos_tcc_settings_url(
      @permissions.DesktopTccKind::FullDiskAccess,
    ),
    "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles",
  )
  assert_eq(
    @permissions.macos_tcc_settings_url(
      @permissions.DesktopTccKind::AppManagement,
    ),
    "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles",
  )
  assert_eq(
    @permissions.macos_tcc_settings_url(
      @permissions.DesktopTccKind::DeveloperTools,
    ),
    "x-apple.systempreferences:com.apple.preference.security?Privacy_DevTools",
  )
  assert_eq(
    @permissions.macos_tcc_settings_url(
      @permissions.DesktopTccKind::MediaAppleMusic,
    ),
    "x-apple.systempreferences:com.apple.preference.security?Privacy_Media",
  )

  // macOS 26+ title update for ScreenRecording
  assert_eq(
    @permissions.macos_tcc_display_title(
      @permissions.DesktopTccKind::ScreenRecording,
    ),
    "Screen Recording",
  )
  assert_eq(
    @permissions.macos_tcc_display_title(
      @permissions.DesktopTccKind::ScreenRecording,
      macos_26_or_later=true,
    ),
    "Screen & System Audio Recording",
  )

  // Drag-guide support matrix
  assert_eq(
    @permissions.macos_tcc_supports_drag_guide(
      @permissions.DesktopTccKind::Accessibility,
    ),
    true,
  )
  assert_eq(
    @permissions.macos_tcc_supports_drag_guide(
      @permissions.DesktopTccKind::FullDiskAccess,
    ),
    true,
  )
  assert_eq(
    @permissions.macos_tcc_supports_drag_guide(
      @permissions.DesktopTccKind::InputMonitoring,
    ),
    true,
  )
  assert_eq(
    @permissions.macos_tcc_supports_drag_guide(
      @permissions.DesktopTccKind::Camera,
    ),
    false,
  )
  assert_eq(
    @permissions.macos_tcc_supports_drag_guide(
      @permissions.DesktopTccKind::Health,
    ),
    false,
  )
}

///|
test "MemoryPermissionDriver and PermissionFlow desktop TCC check, request, and guide" {
  let drv = @permissions.MemoryPermissionDriver::new()
  let flow = @permissions.PermissionFlow::new("CapsDesktop", drv)

  // Desktop-only TCC kind starts NotDetermined -> request_tcc grants it
  assert_eq(
    flow.check_tcc(@permissions.DesktopTccKind::FullDiskAccess),
    @permissions.PermissionStatus::NotDetermined,
  )
  assert_eq(
    flow.request_tcc(@permissions.DesktopTccKind::FullDiskAccess),
    @permissions.PermissionStatus::Granted,
  )
  assert_eq(
    flow.check_tcc(@permissions.DesktopTccKind::FullDiskAccess),
    @permissions.PermissionStatus::Granted,
  )

  // Denied TCC kind shows guide panel with deep-link URL and app name
  drv.set_tcc_status(
    @permissions.DesktopTccKind::InputMonitoring,
    @permissions.PermissionStatus::Denied,
  )
  assert_eq(
    flow.ensure_tcc_or_guide(
      @permissions.DesktopTccKind::InputMonitoring,
      settings_pane_rect=Some((50.0, 60.0, 720.0, 540.0)),
    ),
    @permissions.PermissionStatus::Denied,
  )
  assert_eq(drv.tcc_guide_count(), 1)
  assert_eq(drv.is_guide_visible(), true)
  match drv.last_guide() {
    Some(spec) => {
      assert_eq(spec.app_name, "CapsDesktop")
      assert_true(spec.instructions.contains("Privacy_ListenEvent"))
      assert_true(spec.instructions.contains("CapsDesktop"))
    }
    None => fail("expected last_guide to be populated")
  }

  // Overlapping kind stays synced with legacy PermissionKind
  drv.set_tcc_status(
    @permissions.DesktopTccKind::Camera,
    @permissions.PermissionStatus::Restricted,
  )
  assert_eq(
    flow.status(@permissions.PermissionKind::Camera),
    @permissions.PermissionStatus::Restricted,
  )
}

///|
struct LegacyPermissionDriver {}

///|
impl @permissions.PermissionDriver for LegacyPermissionDriver with fn check_status(
  _self,
  kind,
) {
  // Exhaustive match over the original 8 PermissionKind variants proving 100% compatibility
  match kind {
    Camera => @permissions.PermissionStatus::Granted
    Microphone => @permissions.PermissionStatus::Granted
    ScreenRecording => @permissions.PermissionStatus::Denied
    Accessibility => @permissions.PermissionStatus::Denied
    Notifications => @permissions.PermissionStatus::NotDetermined
    Location => @permissions.PermissionStatus::NotDetermined
    Photos => @permissions.PermissionStatus::NotDetermined
    Contacts => @permissions.PermissionStatus::Granted
  }
}

///|
impl @permissions.PermissionDriver for LegacyPermissionDriver with fn request_permission(
  self,
  kind,
) {
  @permissions.PermissionDriver::check_status(self, kind)
}

///|
impl @permissions.PermissionDriver for LegacyPermissionDriver with fn open_system_settings(
  _self,
  _kind,
) {
  true
}

///|
impl @permissions.PermissionDriver for LegacyPermissionDriver with fn show_guide_panel(
  _self,
  _spec,
) {
  true
}

///|
impl @permissions.PermissionDriver for LegacyPermissionDriver with fn hide_guide_panel(
  _self,
) {
  ()
}

///|
test "Legacy PermissionDriver without TCC overrides still compiles and delegates cleanly" {
  let flow = @permissions.PermissionFlow::new("LegacyApp", LegacyPermissionDriver::{
  })
  // Overlapping kinds delegate to legacy check_status/request_permission
  assert_eq(
    flow.check_tcc(@permissions.DesktopTccKind::Camera),
    @permissions.PermissionStatus::Granted,
  )
  assert_eq(
    flow.check_tcc(@permissions.DesktopTccKind::Accessibility),
    @permissions.PermissionStatus::Denied,
  )
  // Desktop-only kinds default safely to NotDetermined
  assert_eq(
    flow.check_tcc(@permissions.DesktopTccKind::DeveloperTools),
    @permissions.PermissionStatus::NotDetermined,
  )
  let spec = flow.guide_tcc(@permissions.DesktopTccKind::DeveloperTools)
  assert_eq(spec.app_name, "LegacyApp")
  assert_true(spec.instructions.contains("Privacy_DevTools"))
}
