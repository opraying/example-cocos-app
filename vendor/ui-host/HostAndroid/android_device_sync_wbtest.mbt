///|
test "window_focus_device_change maps window focus onto WindowActive" {
  assert_true(window_focus_device_change(true) is WindowActive(true))
  assert_true(window_focus_device_change(false) is WindowActive(false))
  let hub = @UiHostCore.HostDeviceHub::new()
  hub.apply(window_focus_device_change(false))
  assert_false(hub.window_active())
  hub.apply(window_focus_device_change(true))
  assert_true(hub.window_active())
}
