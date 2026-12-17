///|
test "multi-display model JSON roundtrip and validation" {
  let displays : Array[@window.DisplayInfo] = [
    {
      id: "disp-1",
      name: "Built-in Retina",
      bounds: { x: 0.0, y: 0.0, width: 1512.0, height: 982.0, },
      work_area: { x: 0.0, y: 25.0, width: 1512.0, height: 957.0, },
      scale_factor: 2.0,
      primary: true,
      rotation_deg: 0,
    },
    {
      id: "disp-2",
      name: "External 4K",
      bounds: { x: 1512.0, y: 0.0, width: 2560.0, height: 1440.0, },
      work_area: { x: 1512.0, y: 25.0, width: 2560.0, height: 1415.0, },
      scale_factor: 1.5,
      primary: false,
      rotation_deg: 90,
    },
  ]
  for d in displays {
    @window.validate_display_info(d)
  }
  match @window.find_primary_display(displays) {
    Some(p) => assert_eq(p.id, "disp-1")
    None => fail("Expected primary display")
  }
  match @window.display_containing_point(displays, 1600.0, 300.0) {
    Some(d) => assert_eq(d.id, "disp-2")
    None => fail("Expected disp-2")
  }
  let displays_json = @window.serialize_displays_json(displays)
  let reparsed = @window.parse_displays_json(displays_json)
  assert_eq(reparsed, displays)
}

///|
test "SecondaryWindowSpec JSON parse and MemoryWindowManager lifecycle" {
  let spec = match
    @window.parse_secondary_window_spec_json(
      "{\"id\":\"inspector\",\"title\":\"Inspector\",\"width\":480,\"height\":360,\"windowChrome\":\"glass\",\"floating\":true}",
    ) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_eq(spec.id, "inspector")
  assert_eq(spec.title, "Inspector")
  assert_eq(spec.width, 480.0)
  assert_eq(spec.floating, true)
  assert_eq(spec.window_chrome, Some("glass"))

  let mgr = @window.MemoryWindowManager::single_display(1440.0, 900.0, 2.0)
  assert_eq(mgr.list_displays().length(), 1)
  assert_eq(mgr.open_window(spec), Ok("inspector"))
  assert_eq(mgr.list_windows(), ["inspector"])
  assert_eq(mgr.set_window_bounds("inspector", 100.0, 50.0, 520.0, 400.0), true)
  assert_eq(mgr.set_window_title("inspector", "Updated"), true)
  assert_eq(mgr.hide_window("inspector"), true)
  assert_eq(mgr.show_window("inspector"), true)
  assert_eq(mgr.focus_window("inspector"), true)
  match mgr.get_window_spec("inspector") {
    Some(s) => {
      assert_eq(s.title, "Updated")
      assert_eq(s.width, 520.0)
      assert_eq(s.visible, true)
    }
    None => fail("Expected inspector window")
  }
  assert_eq(mgr.close_window("inspector"), true)
  assert_eq(mgr.list_windows().length(), 0)
  ignore(mgr.open_window(@window.SecondaryWindowSpec::new("tmp")))
  mgr.close_all_secondary()
  assert_eq(mgr.list_windows().length(), 0)
}

///|
struct MinimalWindowManager {}

///|
impl @window.WindowManagerDriver for MinimalWindowManager with fn list_displays(
  _self,
) {
  []
}

///|
impl @window.WindowManagerDriver for MinimalWindowManager with fn open_window(
  _self,
  _spec,
) {
  Err("unsupported")
}

///|
impl @window.WindowManagerDriver for MinimalWindowManager with fn close_window(
  _self,
  _id,
) {
  false
}

///|
impl @window.WindowManagerDriver for MinimalWindowManager with fn set_window_bounds(
  _self,
  _id,
  _x,
  _y,
  _w,
  _h,
) {
  false
}

///|
impl @window.WindowManagerDriver for MinimalWindowManager with fn set_window_title(
  _self,
  _id,
  _title,
) {
  false
}

///|
impl @window.WindowManagerDriver for MinimalWindowManager with fn show_window(
  _self,
  _id,
) {
  false
}

///|
impl @window.WindowManagerDriver for MinimalWindowManager with fn hide_window(
  _self,
  _id,
) {
  false
}

///|
impl @window.WindowManagerDriver for MinimalWindowManager with fn focus_window(
  _self,
  _id,
) {
  false
}

///|
impl @window.WindowManagerDriver for MinimalWindowManager with fn list_windows(
  _self,
) {
  []
}

///|
impl @window.WindowManagerDriver for MinimalWindowManager with fn close_all_secondary(
  _self,
) {
  ()
}

///|
test "WindowManagerDriver desktop polish methods and defaults" {
  let mgr = @window.MemoryWindowManager::single_display(1440.0, 900.0, 2.0)
  assert_eq(mgr.is_content_protected(1), false)
  assert_eq(mgr.is_click_through(1), false)
  assert_eq(mgr.app_badge(), "")
  assert_eq(mgr.taskbar_progress(1), None)

  assert_eq(mgr.set_content_protection(1, true), true)
  assert_eq(mgr.is_content_protected(1), true)
  assert_eq(mgr.set_content_protection(1, false), true)
  assert_eq(mgr.is_content_protected(1), false)

  assert_eq(mgr.set_click_through(2, true), true)
  assert_eq(mgr.is_click_through(2), true)

  assert_eq(mgr.set_app_badge("9+"), true)
  assert_eq(mgr.app_badge(), "9+")
  assert_eq(mgr.set_app_badge(""), true)
  assert_eq(mgr.app_badge(), "")

  assert_eq(mgr.set_taskbar_progress(1, Some(0.65)), true)
  assert_eq(mgr.taskbar_progress(1), Some(0.65))
  assert_eq(mgr.set_taskbar_progress(1, Some(1.8)), true)
  assert_eq(mgr.taskbar_progress(1), Some(1.0))
  assert_eq(mgr.set_taskbar_progress(1, Some(-0.2)), true)
  assert_eq(mgr.taskbar_progress(1), Some(0.0))
  assert_eq(mgr.set_taskbar_progress(1, Some(0.0 / 0.0)), false)
  assert_eq(mgr.set_taskbar_progress(1, None), true)
  assert_eq(mgr.taskbar_progress(1), None)

  // Default trait implementations return false so existing drivers stay intact
  let minimal : &@window.WindowManagerDriver = MinimalWindowManager::{ }
  assert_eq(minimal.set_content_protection(1, true), false)
  assert_eq(minimal.set_click_through(1, true), false)
  assert_eq(minimal.set_app_badge("3"), false)
  assert_eq(minimal.set_taskbar_progress(1, Some(0.5)), false)
}

///|
test "WindowSession isolates secondary windows and close_all_secondary per session" {
  let mgr = @window.MemoryWindowManager::single_display(1440.0, 900.0, 2.0)
  let s1 = @window.WindowSession::new(mgr)
  let s2 = @window.WindowSession::new(mgr)
  let w1 = s1.open_window(@window.SecondaryWindowSpec::new("s1-win")).unwrap()
  let w2 = s2.open_window(@window.SecondaryWindowSpec::new("s2-win")).unwrap()
  assert_eq(s1.list_windows(), [w1])
  assert_eq(s2.list_windows(), [w2])
  // Cross-session mutation and close must fail safely.
  assert_false(s1.set_window_title(w2, "Hijacked"))
  assert_false(s1.close_window(w2))
  assert_eq(s2.list_windows(), [w2])
  // Closing all on s1 must not touch s2's window.
  s1.close_all_secondary()
  assert_eq(s1.list_windows(), [])
  assert_eq(s2.list_windows(), [w2])
  // Passing WindowSession as &WindowManagerDriver works uniformly.
  let drv : &@window.WindowManagerDriver = s2
  drv.close_all_secondary()
  assert_eq(mgr.list_windows(), [])
}
