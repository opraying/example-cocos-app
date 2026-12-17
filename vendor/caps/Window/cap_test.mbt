///|
test "window_cap_mount serves primary hooks, fallback dimensions, and secondary windows with reload cleanup" {
  let wm = @window.MemoryWindowManager::single_display(1512.0, 982.0, 2.0)
  let titles : Array[String] = []
  let drags = Ref(0)
  let hooks : Ref[@window.WindowPrimaryHooks?] = {
    val: Some({
      title: "Initial",
      chrome: @window.WindowChromeState::default(
        titlebar_style="hidden",
        window_chrome=Some("macos"),
        transparent=true,
      ),
      set_title: fn(t) { titles.push(t) },
      resize: fn(_, _) { () },
      minimize: fn() { () },
      toggle_maximize: fn() { () },
      start_drag: fn() { drags.val += 1 },
      close: fn() { () },
      configure_chrome: fn(_) { () },
      dimensions: fn() { (0.0, 0.0, 0.0) },
    }),
  }
  let dims = Ref((320.0, 200.0, 1.0))
  let mount = @window.window_cap_mount(
    driver=Some(wm),
    get_hooks=fn() { hooks.val },
    fallback_dimensions=fn() { dims.val },
  )
  let inst = mount.instance()
  assert_eq(inst.dispatch("title", []), Ok(Str("Initial")))
  assert_eq(inst.dispatch("setTitle", [Str("Next")]), Ok(Int(0)))
  assert_eq(inst.dispatch("title", []), Ok(Str("Next")))
  assert_eq(titles, ["Next"])
  assert_eq(inst.dispatch("startDrag", []), Ok(Int(0)))
  assert_eq(drags.val, 1)
  match inst.dispatch("info", []) {
    Ok(Str(s)) =>
      assert_true(s.contains("\"width\":320") && s.contains("\"scale\":1"))
    _ => fail("expected info json")
  }
  dims.val = (800.0, 600.0, 2.0)
  match inst.dispatch("info", []) {
    Ok(Str(s)) =>
      assert_true(s.contains("\"width\":800") && s.contains("\"scale\":2"))
    _ => fail("expected updated info json")
  }
  match inst.dispatch("chromeState", []) {
    Ok(Str(s)) =>
      assert_true(
        s.contains("\"windowChrome\":\"macos\"") &&
        s.contains("\"transparent\":true"),
      )
    _ => fail("expected chromeState json")
  }
  assert_eq(
    inst.dispatch("openWindow", [
      Str(
        "{\"id\":\"sec1\",\"title\":\"Inspector\",\"width\":420,\"height\":320}",
      ),
    ]),
    Ok(Str("sec1")),
  )
  assert_eq(@window.WindowManagerDriver::list_windows(wm).length(), 1)
  inst.reload()
  assert_eq(@window.WindowManagerDriver::list_windows(wm).length(), 0)
  inst.close()
}
