///|
test "MenuHost sets app/dock/window/context menus and dispatches clicks" {
  let drv = @menu.MemoryMenuDriver::new()
  let host = @menu.MenuHost::new(drv)
  assert_eq(host.is_supported(), true)

  let spec = match
    @menu.parse_menu_spec_json(
      "{\"id\":\"main\",\"items\":[{\"id\":\"file\",\"label\":\"File\",\"kind\":\"submenu\",\"submenu\":[{\"id\":\"new\",\"label\":\"New\",\"accelerator\":\"Cmd+N\"},{\"id\":\"sep1\",\"kind\":\"separator\"}]}]}",
    ) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_eq(host.set_app_menu(spec), Ok(()))
  assert_eq(host.set_window_menu("main", spec), Ok(()))
  assert_eq(host.set_dock_menu(spec), Ok(()))
  assert_eq(host.popup_context_menu("main", 10.0, 20.0, spec), Ok(()))
  assert_eq(drv.context_popup_count(), 1)
  assert_eq(drv.simulate_click("new"), true)
  assert_eq(host.drain_clicks(), ["new"])
  assert_eq(host.drain_clicks(), [])
}
