///|
fn make_disp(
  id : String,
  bx : Double,
  by : Double,
  bw : Double,
  bh : Double,
  wx : Double,
  wy : Double,
  ww : Double,
  wh : Double,
  primary : Bool,
) -> @window.DisplayInfo {
  {
    id,
    name: id,
    bounds: { x: bx, y: by, width: bw, height: bh, },
    work_area: { x: wx, y: wy, width: ww, height: wh, },
    scale_factor: 1.0,
    primary,
    rotation_deg: 0,
  }
}

///|
test "WindowSpecV2 JSON parse and SecondaryWindowSpec bridge" {
  let spec = match
    @window.parse_window_spec_v2_json(
      "{\"id\":\"spotlight\",\"kind\":\"panel\",\"parentId\":\"main\",\"pointerEvents\":\"painted\",\"nonActivating\":true,\"hideOnBlur\":true,\"stateKey\":\"palette\",\"width\":520,\"height\":360}",
    ) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_eq(spec.kind, @window.WindowKind::Panel)
  assert_eq(spec.parent_id, Some("main"))
  assert_eq(spec.pointer_events, @window.WindowPointerEvents::Painted)
  assert_eq(spec.non_activating, true)
  assert_eq(spec.hide_on_blur, true)
  assert_eq(spec.floating, true)
  assert_eq(spec.skip_taskbar, true)
  assert_eq(spec.state_key, Some("palette"))
  let sec = spec.to_secondary_spec()
  assert_eq(sec.floating, true)
  assert_eq(sec.transparent, true)
}

///|
test "FlyoutSpec placement flip, slide, resize, and work area selection" {
  let work : @window.DisplayRect = {
    x: 0.0,
    y: 25.0,
    width: 1000.0,
    height: 700.0,
  }
  let button : @window.DisplayRect = {
    x: 100.0,
    y: 100.0,
    width: 80.0,
    height: 20.0,
  }

  // Below start with gap
  let f1 = @window.FlyoutSpec::new(
    anchor=button,
    gap=4.0,
    width=200.0,
    height=150.0,
  )
  let r1 = f1.place(work)
  assert_eq(r1.bounds, { x: 100.0, y: 124.0, width: 200.0, height: 150.0, })
  assert_eq(r1.flipped_x, false)
  assert_eq(r1.flipped_y, false)

  // Bottom flips up when near bottom edge
  let low_btn : @window.DisplayRect = {
    x: 100.0,
    y: 600.0,
    width: 80.0,
    height: 20.0,
  }
  let r2 = @window.FlyoutSpec::new(
    anchor=low_btn,
    gap=4.0,
    width=200.0,
    height=150.0,
  ).place(work)
  assert_eq(r2.bounds, { x: 100.0, y: 446.0, width: 200.0, height: 150.0, })
  assert_eq(r2.flipped_y, true)

  // Right edge flips to align end
  let right_btn : @window.DisplayRect = {
    x: 900.0,
    y: 100.0,
    width: 80.0,
    height: 20.0,
  }
  let r3 = @window.FlyoutSpec::new(anchor=right_btn, width=200.0, height=150.0).place(
    work,
  )
  assert_eq(r3.bounds, { x: 780.0, y: 120.0, width: 200.0, height: 150.0, })
  assert_eq(r3.flipped_x, true)

  // Shrinks when larger than work area
  let r4 = @window.FlyoutSpec::new(anchor=button, width=1200.0, height=900.0).place(
    work,
  )
  assert_eq(r4.bounds, { x: 0.0, y: 25.0, width: 1000.0, height: 700.0, })

  // WorkAreaFor selects display containing anchor
  let displays = [
    make_disp("d1", 0.0, 0.0, 1440.0, 900.0, 0.0, 25.0, 1440.0, 875.0, true),
    make_disp(
      "d2", 1440.0, 0.0, 1920.0, 1080.0, 1440.0, 0.0, 1920.0, 1080.0, false,
    ),
  ]
  assert_eq(
    @window.work_area_for_anchor(
      { x: 1500.0, y: 50.0, width: 40.0, height: 20.0, },
      displays,
    ),
    displays[1].work_area,
  )
}

///|
test "WindowActiveTracker parent-flyout chain and panel rules" {
  let tr = @window.WindowActiveTracker::new()
  tr.register("main")
  tr.register("other")
  tr.register("menu", parent_id=Some("main"), is_flyout=true)
  tr.register("panel", is_panel=true)

  tr.set_focused(Some("main"))
  tr.set_focused(Some("menu"))
  ignore(tr.recompute())
  assert_eq(tr.is_drawn_active("main"), true)
  assert_eq(tr.is_drawn_active("menu"), true)
  // Unseen window without focus_known starts active until shown without focus
  assert_eq(tr.is_drawn_active("other"), true)
  tr.mark_shown_without_focus("other")
  ignore(tr.recompute())
  assert_eq(tr.is_drawn_active("other"), false)
  assert_eq(tr.is_drawn_active("panel"), true)

  // Focus moves to other -> main and its flyout become inactive
  tr.set_focused(Some("other"))
  let changes = tr.recompute()
  assert_true(changes.length() >= 2)
  assert_eq(tr.is_drawn_active("main"), false)
  assert_eq(tr.is_drawn_active("menu"), false)
  assert_eq(tr.is_drawn_active("other"), true)
}

///|
test "WindowPlacement fit_on_displays and StateKey store" {
  let displays = [
    make_disp("d1", 0.0, 0.0, 1440.0, 900.0, 0.0, 25.0, 1440.0, 875.0, true),
    make_disp(
      "d2", 1440.0, 0.0, 1920.0, 1080.0, 1440.0, 0.0, 1920.0, 1080.0, false,
    ),
  ]
  let on_second = @window.WindowPlacement::new(@window.WindowMode::Normal, {
    x: 2000.0,
    y: 100.0,
    width: 800.0,
    height: 600.0,
  })
  assert_eq(on_second.fit_on_displays(displays), on_second)

  // Unplugged left monitor -> centered on primary work area
  let gone = @window.WindowPlacement::new(@window.WindowMode::Normal, {
    x: -1500.0,
    y: 100.0,
    width: 800.0,
    height: 600.0,
  })
  assert_eq(
    gone.fit_on_displays(displays),
    @window.WindowPlacement::new(@window.WindowMode::Normal, {
      x: 320.0,
      y: 162.5,
      width: 800.0,
      height: 600.0,
    }),
  )

  // Oversized window clamps to primary work area
  let large = @window.WindowPlacement::new(@window.WindowMode::FullScreen, {
    x: 5000.0,
    y: 0.0,
    width: 2560.0,
    height: 1440.0,
  })
  assert_eq(
    large.fit_on_displays(displays),
    @window.WindowPlacement::new(@window.WindowMode::FullScreen, {
      x: 0.0,
      y: 25.0,
      width: 1440.0,
      height: 875.0,
    }),
  )

  let store = @window.WindowStateStore::in_memory()
  store.save("editor", gone)
  assert_eq(
    store.load_fitted("editor", displays),
    Some(
      @window.WindowPlacement::new(@window.WindowMode::Normal, {
        x: 320.0,
        y: 162.5,
        width: 800.0,
        height: 600.0,
      }),
    ),
  )

  let fly = @window.FlyoutSpec::new(
    anchor={ x: 1500.0, y: 60.0, width: 40.0, height: 24.0, },
    gap=6.0,
    width=220.0,
    height=140.0,
  )
  let fly_win = @window.WindowSpecV2::new(
    "pop",
    kind=@window.WindowKind::Popup,
    fit_content=true,
    flyout=Some(fly),
  )
  assert_eq(fly_win.resolve_bounds(displays), {
    x: 1500.0,
    y: 90.0,
    width: 220.0,
    height: 140.0,
  })
  assert_eq(
    @window.rects_contain_point(
      [{ x: 10.0, y: 20.0, width: 50.0, height: 30.0, }],
      25.0,
      35.0,
    ),
    true,
  )
  assert_eq(
    @window.rects_contain_point(
      [{ x: 10.0, y: 20.0, width: 50.0, height: 30.0, }],
      60.0,
      35.0,
    ),
    false,
  )
}
