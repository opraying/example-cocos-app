///|
test "FabricStyle parse_cursor_mode, cursor_token_to_css, and chrome_mode codec" {
  assert_eq(
    @FabricStyle.parse_cursor_mode("colResize"),
    Some(@FabricStyle.CursorMode::ColResize),
  )
  assert_eq(
    @FabricStyle.parse_cursor_mode("col-resize"),
    Some(@FabricStyle.CursorMode::ColResize),
  )
  assert_eq(
    @FabricStyle.parse_cursor_mode("openHand"),
    Some(@FabricStyle.CursorMode::Grab),
  )
  assert_eq(
    @FabricStyle.parse_cursor_mode("closedHand"),
    Some(@FabricStyle.CursorMode::Grabbing),
  )
  assert_eq(
    @FabricStyle.parse_cursor_mode("grab"),
    Some(@FabricStyle.CursorMode::Grab),
  )
  assert_eq(
    @FabricStyle.parse_cursor_mode("grabbing"),
    Some(@FabricStyle.CursorMode::Grabbing),
  )
  assert_eq(
    @FabricStyle.parse_cursor_mode("pointer"),
    Some(@FabricStyle.CursorMode::Pointer),
  )
  assert_eq(@FabricStyle.parse_cursor_mode(""), None)
  assert_eq(@FabricStyle.cursor_token_to_css("pointer"), Some("pointer"))
  assert_eq(@FabricStyle.cursor_token_to_css("unknown"), None)

  assert_eq(@FabricStyle.encode_chrome_mode(Styled), "styled")
  assert_eq(@FabricStyle.decode_chrome_mode("styled"), Some(Styled))
  let sys_btn = @FabricStyle.ChromeMode::System(
    @FabricStyle.SystemChromeSpec::new(Button(AccentPush), control_size=Small),
  )
  let wire = @FabricStyle.encode_chrome_mode(sys_btn)
  assert_eq(wire, "system:button:accent@small")
  assert_eq(@FabricStyle.decode_chrome_mode(wire), Some(sys_btn))
  assert_eq(@FabricStyle.decode_chrome_mode("invalid"), None)
}
