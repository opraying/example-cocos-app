///|
fn mount() -> (@HostTesting.MockNativeHost, @HostGuestUi.HostGuestUi[Int32]) {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=200.0,
  )
  let ui = @HostGuestUi.HostGuestUi::new(
    @UiHost.UiHostSession::new(mock.host_ops()),
  )
  (mock, ui)
}

///|
test "guest builds a native tree, receives events, issues commands" {
  let (mock, ui) = mount()
  let g : &@ui_core_guest.GuestUi = ui
  let col = g.create("ui:vstack").unwrap()
  let btn = g.create("ui:button").unwrap()
  g.set_prop(btn, "title", Str("OK")).unwrap()
  g.set_prop(btn, "testid", Str("ok-btn")).unwrap()
  g.set_prop(col, "class", Str("p-4 gap-2")).unwrap()
  g.insert_before(col, btn, None).unwrap()
  g.insert_before(g.root(), col, None).unwrap()
  g.listen(btn, true).unwrap()
  g.flush()
  let native_btn = mock.node_by_testid("ok-btn").unwrap()
  assert_true(mock.kind_of(native_btn) is Some(Button))
  mock.click(native_btn)
  let evs = g.drain_events()
  assert_true(evs.length() > 0)
  assert_true(evs.iter().any(fn(e) { e.node == btn && e.name == "press" }))
  assert_eq(g.drain_events().length(), 0)
  // Commands are the same host effects native apps issue.
  let _ = g.command("accessibility_announce", None, "saved").unwrap()
  assert_eq(mock.last_announcement(), "saved")
  // Teardown.
  g.listen(btn, false).unwrap()
  g.destroy(btn).unwrap()
  g.flush()
  assert_true(mock.node_by_testid("ok-btn") is None)
}

///|
test "guest errors are structured" {
  let (_, ui) = mount()
  let g : &@ui_core_guest.GuestUi = ui
  match g.create("ui:blink") {
    Err(e) => assert_eq(e.code, BadArgs)
    Ok(_) => fail("unknown kind must fail")
  }
  match g.set_prop(9999, "title", Str("x")) {
    Err(e) => assert_eq(e.code, NotFound)
    Ok(_) => fail("missing node must fail")
  }
  let b = g.create("ui:button").unwrap()
  match g.set_prop(b, "title", Null) {
    Err(e) => assert_eq(e.code, BadArgs)
    Ok(_) => fail("null prop must fail")
  }
  assert_true(@ui_core_guest.parse_kind("ui:custom:map") is Some(Custom("map")))
  assert_true(@ui_core_guest.parse_kind("ui:custom:") is None)
}
