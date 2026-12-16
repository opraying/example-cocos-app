///|
test "app_lifecycle_state_for maps NSApplication hidden/active onto AppLifecycleState" {
  assert_eq(app_lifecycle_state_for(hidden=false, active=true), Active)
  assert_eq(app_lifecycle_state_for(hidden=false, active=false), Inactive)
  assert_eq(app_lifecycle_state_for(hidden=true, active=false), Background)
  assert_eq(app_lifecycle_state_for(hidden=true, active=true), Background)
}

///|
test "attach_device_hub syncs layout direction; headless surfaces leave app_state alone" {
  let surface = AppKitSurface::new_headless(width=200.0, height=100.0)
  let hub = @UiHostCore.HostDeviceHub::new()
  hub.set_layout_direction(Rtl)
  hub.set_app_state(Background)
  surface.root_view.set_user_interface_layout_direction(
    @AppKit.NSUserInterfaceLayoutDirection::left_to_right(),
  )
  let dirs : Array[@UiHostCore.LayoutDirection] = []
  let unsub = hub.on_direction(fn(d) { dirs.push(d) })
  surface.attach_device_hub(hub)
  assert_eq(hub.state().direction, Ltr)
  assert_eq(hub.state().app_state, Background)
  surface.root_view.set_user_interface_layout_direction(
    @AppKit.NSUserInterfaceLayoutDirection::right_to_left(),
  )
  surface.sync_device_hub()
  assert_eq(hub.state().direction, Rtl)
  assert_eq(dirs, [Ltr, Rtl])
  unsub()
  surface.close()
}
