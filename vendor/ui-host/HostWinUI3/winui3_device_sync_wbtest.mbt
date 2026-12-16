///|
test "winui3_window_active_for maps WindowActivationState" {
  assert_true(winui3_window_active_for(0)) // CodeActivated
  assert_false(winui3_window_active_for(1)) // Deactivated
  assert_true(winui3_window_active_for(2)) // PointerActivated
}

///|
test "winui3_lifecycle_device_changes maps visibility + activation onto the hub" {
  let hub = @UiHostCore.HostDeviceHub::new()
  hub.apply_all(winui3_lifecycle_device_changes(visible=true, active=false))
  assert_eq(hub.state().app_state, Inactive)
  assert_false(hub.window_active())
  hub.apply_all(winui3_lifecycle_device_changes(visible=false, active=false))
  assert_eq(hub.state().app_state, Background)
  hub.apply_all(winui3_lifecycle_device_changes(visible=true, active=true))
  assert_eq(hub.state().app_state, Active)
  assert_true(hub.window_active())
}

///|
test "winui3_layout_direction_for maps FlowDirection" {
  assert_eq(
    winui3_layout_direction_for(@Microsoft_UI_Xaml.FlowDirection::RightToLeft),
    Rtl,
  )
  assert_eq(
    winui3_layout_direction_for(@Microsoft_UI_Xaml.FlowDirection::LeftToRight),
    Ltr,
  )
}

///|
test "winui3 event-args stubs are host-safe" {
  let cb_id = register_event_cb(fn() {  })
  assert_eq(
    c_subscribe_event_args(
      0UL,
      WINUI3_IWINDOW_ADD_ACTIVATED,
      cb_id,
      WINUI3_ARG_I32,
      WINUI3_WINDOW_EVENT_ARGS_SLOT,
    ),
    0L,
  )
  assert_eq(c_last_event_i32(), 0)
  assert_eq(c_last_event_width(), 0.0)
  assert_eq(c_last_event_height(), 0.0)
  event_callbacks.remove(cb_id)
}
