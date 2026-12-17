///|
test "PanelLayer wire round-trip and PanelSpec defaults/presets" {
  let layers : Array[@window.PanelLayer] = [
    Normal,
    Floating,
    StatusBar,
    PopUpMenu,
    ScreenSaver,
  ]
  for layer in layers {
    assert_eq(
      @window.PanelLayer::from_wire_string(layer.to_wire_string()),
      layer,
    )
  }
  let def = @window.PanelSpec::new()
  assert_eq(def.non_activating, true)
  assert_eq(def.hide_on_blur, true)
  assert_eq(def.fit_content, false)
  assert_eq(def.all_workspaces, false)
  assert_eq(def.layer, @window.PanelLayer::Floating)
  let spot = @window.PanelSpec::spotlight()
  assert_eq(spot.non_activating, true)
  assert_eq(spot.hide_on_blur, true)
  assert_eq(spot.fit_content, true)
  assert_eq(spot.all_workspaces, true)
  assert_eq(spot.layer, @window.PanelLayer::Floating)
  let v2 = @window.WindowSpecV2::new(
    "cmd-palette",
    kind=@window.WindowKind::Panel,
    hide_on_blur=true,
    all_workspaces=true,
    fit_content=true,
  )
  let derived = @window.PanelSpec::from_window_spec_v2(
    v2,
    layer=@window.PanelLayer::PopUpMenu,
  )
  assert_eq(derived.non_activating, true)
  assert_eq(derived.all_workspaces, true)
  assert_eq(derived.fit_content, true)
  assert_eq(derived.layer, @window.PanelLayer::PopUpMenu)
}

///|
test "hit_test_captures_point handles All, PassThrough, InteractiveRects, and edges" {
  assert_eq(
    @window.hit_test_captures_point(@window.HitTestMode::All, 0.0, 0.0),
    true,
  )
  assert_eq(
    @window.hit_test_captures_point(@window.HitTestMode::All, -50.0, 999.0),
    true,
  )
  assert_eq(
    @window.hit_test_captures_point(
      @window.HitTestMode::PassThrough,
      10.0,
      10.0,
    ),
    false,
  )
  let rects : Array[@window.DisplayRect] = [
    { x: 10.0, y: 20.0, width: 100.0, height: 40.0, },
    { x: 200.0, y: 20.0, width: 50.0, height: 50.0, },
    { x: 0.0, y: 0.0, width: 0.0, height: 10.0, },
  ]
  let mode = @window.HitTestMode::InteractiveRects(rects)
  // Top-left inclusive, bottom-right exclusive
  assert_eq(@window.hit_test_captures_point(mode, 10.0, 20.0), true)
  assert_eq(@window.hit_test_captures_point(mode, 109.9, 59.9), true)
  assert_eq(@window.hit_test_captures_point(mode, 110.0, 20.0), false)
  assert_eq(@window.hit_test_captures_point(mode, 10.0, 60.0), false)
  // Gap between interactive rects passes through
  assert_eq(@window.hit_test_captures_point(mode, 150.0, 30.0), false)
  // Second rect captures
  assert_eq(@window.hit_test_captures_point(mode, 225.0, 45.0), true)
  // Zero-width rect never captures
  assert_eq(@window.hit_test_captures_point(mode, 0.0, 5.0), false)
  // NaN never captures
  assert_eq(
    @window.hit_test_captures_point(@window.HitTestMode::All, 0.0 / 0.0, 5.0),
    false,
  )
}

///|
test "MemoryWindowManager configure_panel, set_hit_test_mode, and quit interceptor" {
  let wm = @window.MemoryWindowManager::single_display(1440.0, 900.0, 2.0)
  let drv : &@window.WindowManagerDriver = wm
  // Reject empty window ID
  assert_eq(drv.configure_panel("", @window.PanelSpec::spotlight()), false)
  assert_eq(
    drv.set_hit_test_mode("   ", @window.HitTestMode::PassThrough),
    false,
  )
  // Configure panel
  let panel = @window.PanelSpec::new(
    non_activating=true,
    hide_on_blur=true,
    fit_content=true,
    all_workspaces=true,
    layer=@window.PanelLayer::StatusBar,
  )
  assert_eq(drv.configure_panel("spotlight", panel), true)
  assert_eq(wm.panel_spec("spotlight"), Some(panel))
  // Configure interactive-rect hit-test mode (box-none)
  let box_rects : Array[@window.DisplayRect] = [
    { x: 40.0, y: 40.0, width: 320.0, height: 64.0, },
  ]
  assert_eq(
    drv.set_hit_test_mode(
      "spotlight",
      @window.HitTestMode::InteractiveRects(box_rects),
    ),
    true,
  )
  // Mutating caller array must not affect stored rects
  box_rects.clear()
  assert_eq(wm.hit_test_point("spotlight", 100.0, 60.0), true)
  assert_eq(wm.hit_test_point("spotlight", 10.0, 10.0), false)
  assert_eq(wm.hit_test_point("unknown-window", 10.0, 10.0), true)
  // Default quit behavior without interceptor is Allow
  assert_eq(wm.has_quit_interceptor(), false)
  assert_eq(
    drv.request_quit(@window.QuitReason::UserCommand),
    @window.QuitDecision::Allow,
  )
  // Install quit interceptor handling unsaved documents
  let reasons : Array[@window.QuitReason] = []
  assert_eq(
    drv.set_quit_interceptor(
      Some(fn(reason) {
        reasons.push(reason)
        match reason {
          @window.QuitReason::UserCommand =>
            @window.QuitDecision::Cancel("unsaved changes")
          @window.QuitReason::SystemShutdown =>
            @window.QuitDecision::Defer("flushing drafts")
          _ => @window.QuitDecision::Allow
        }
      }),
    ),
    true,
  )
  assert_eq(wm.has_quit_interceptor(), true)
  let d1 = drv.request_quit(@window.QuitReason::UserCommand)
  assert_eq(d1, @window.QuitDecision::Cancel("unsaved changes"))
  assert_eq(d1.allows_immediate_quit(), false)
  let d2 = drv.request_quit(@window.QuitReason::SystemShutdown)
  assert_eq(d2, @window.QuitDecision::Defer("flushing drafts"))
  assert_eq(d2.allows_immediate_quit(), false)
  let d3 = drv.request_quit(@window.QuitReason::Programmatic)
  assert_eq(d3, @window.QuitDecision::Allow)
  assert_eq(d3.allows_immediate_quit(), true)
  assert_eq(reasons.length(), 3)
  // Uninstall interceptor restores Allow
  assert_eq(drv.set_quit_interceptor(None), true)
  assert_eq(wm.has_quit_interceptor(), false)
  assert_eq(
    drv.request_quit(@window.QuitReason::UserCommand),
    @window.QuitDecision::Allow,
  )
}

///|
test "QuitReason wire strings and evaluate_quit_request helper" {
  let all : Array[@window.QuitReason] = [
    UserCommand,
    SystemLogout,
    SystemShutdown,
    LastWindowClosed,
    Programmatic,
  ]
  for r in all {
    assert_eq(@window.QuitReason::from_wire_string(r.to_wire_string()), r)
  }
  assert_eq(
    @window.evaluate_quit_request(None, @window.QuitReason::SystemLogout),
    @window.QuitDecision::Allow,
  )
  assert_eq(
    @window.evaluate_quit_request(
      Some(fn(_r) { @window.QuitDecision::Cancel("busy") }),
      @window.QuitReason::SystemLogout,
    ),
    @window.QuitDecision::Cancel("busy"),
  )
}
