///|
test "UiHostCore parse_cursor_mode, ZoomGesture codec, and decode_host_prop" {
  assert_eq(
    @UiHostCore.parse_cursor_mode("colResize"),
    Some(@FabricStyle.CursorMode::ColResize),
  )
  assert_eq(
    @UiHostCore.parse_cursor_mode("col-resize"),
    Some(@FabricStyle.CursorMode::ColResize),
  )
  assert_eq(
    @UiHostCore.parse_cursor_mode("openHand"),
    Some(@FabricStyle.CursorMode::Grab),
  )
  assert_eq(
    @UiHostCore.parse_cursor_mode("closedHand"),
    Some(@FabricStyle.CursorMode::Grabbing),
  )
  assert_eq(
    @UiHostCore.parse_cursor_mode("grab"),
    Some(@FabricStyle.CursorMode::Grab),
  )
  assert_eq(
    @UiHostCore.parse_cursor_mode("grabbing"),
    Some(@FabricStyle.CursorMode::Grabbing),
  )
  assert_eq(
    @UiHostCore.parse_cursor_mode("pointer"),
    Some(@FabricStyle.CursorMode::Pointer),
  )
  assert_eq(@UiHostCore.parse_cursor_mode(""), None)

  let g = @UiHostCore.ZoomGesture::make(
    phase=Start,
    source=Pinch,
    delta=0.125,
    x=140.0,
    y=92.5,
  )
  assert_eq(g.scale, 1.125)
  assert_eq(@UiHostCore.ZoomGesture::decode(g.encode()), Some(g))
  let ev = @UiHostCore.HostEvent::zoom(g)
  assert_eq(ev.as_zoom(), Some(g))

  assert_eq(
    @UiHostCore.decode_host_prop("cursor", Str("colResize")),
    Some(CustomProp("cursor", Str("colResize"))),
  )
  assert_eq(
    @UiHostCore.decode_host_prop("drag_cursor", Str("closedHand")),
    Some(CustomProp("drag_cursor", Str("closedHand"))),
  )
  assert_eq(
    @UiHostCore.decode_host_prop("zoom_enabled", Bool(true)),
    Some(CustomProp("zoom_enabled", Bool(true))),
  )
  assert_eq(
    @UiHostCore.default_reset_prop("cursor"),
    Some(CustomProp("cursor", Str(""))),
  )
  assert_eq(
    @UiHostCore.default_reset_prop("drag_cursor"),
    Some(CustomProp("drag_cursor", Str(""))),
  )
  assert_eq(
    @UiHostCore.default_reset_prop("zoom_enabled"),
    Some(CustomProp("zoom_enabled", Bool(false))),
  )
}
