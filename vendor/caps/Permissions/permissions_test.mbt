///|
test "PermissionFlow grants or opens settings + guide panel when denied" {
  let drv = @permissions.MemoryPermissionDriver::new()
  let flow = @permissions.PermissionFlow::new("CapsStudio", drv)

  // NotDetermined -> requests and grants
  assert_eq(
    flow.ensure_or_guide(@permissions.PermissionKind::Camera),
    @permissions.PermissionStatus::Granted,
  )
  assert_eq(drv.is_guide_visible(), false)

  // Denied -> opens settings + shows guide panel
  drv.set_status(
    @permissions.PermissionKind::ScreenRecording,
    @permissions.PermissionStatus::Denied,
  )
  assert_eq(
    flow.ensure_or_guide(
      @permissions.PermissionKind::ScreenRecording,
      settings_pane_rect=Some((120.0, 80.0, 680.0, 520.0)),
    ),
    @permissions.PermissionStatus::Denied,
  )
  assert_eq(drv.settings_open_count(), 1)
  assert_eq(drv.is_guide_visible(), true)
  flow.dismiss_guide()
  assert_eq(drv.is_guide_visible(), false)

  // Async callback flow: NotDetermined -> Granted
  let mut async_status = @permissions.PermissionStatus::Denied
  flow.request_async(@permissions.PermissionKind::Microphone, fn(st) {
    async_status = st
  })
  assert_eq(async_status, @permissions.PermissionStatus::Granted)
  assert_eq(drv.is_guide_visible(), false)
}
