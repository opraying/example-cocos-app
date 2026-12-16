///|
test "set_dark_theme keeps the apply_visuals background (winui3_node_fill)" {
  let bg = @TailwindTokens.RgbaColor::from_u32(0x3B82F6FFU)
  let styled = Some((bg.a(), bg.r(), bg.g(), bg.b()))
  // A styled container keeps its bg-* fill in both themes.
  assert_eq(winui3_node_fill(VStack, None, Some(bg), false), styled)
  assert_eq(winui3_node_fill(VStack, None, Some(bg), true), styled)
  assert_eq(winui3_node_fill(Label, None, Some(bg), true), styled)
  // ...even over a semantic surface token.
  assert_eq(winui3_node_fill(VStack, Some(Card), Some(bg), true), styled)
  // Without visuals: token colours per theme, transparent otherwise.
  assert_eq(
    winui3_node_fill(VStack, Some(Card), None, true),
    Some((255, 0x2B, 0x2B, 0x2B)),
  )
  assert_eq(
    winui3_node_fill(VStack, Some(Card), None, false),
    Some((255, 0xFF, 0xFF, 0xFF)),
  )
  assert_eq(winui3_node_fill(VStack, None, None, true), Some((0, 0, 0, 0)))
  assert_eq(winui3_node_fill(Divider, None, None, true), None)
  assert_eq(winui3_token_radius(Some(Card)), Some(8.0))
  assert_eq(winui3_token_radius(None), None)
}

///|
test "winui3_secure_prop reads __secure and the legacy secure key" {
  assert_eq(winui3_secure_prop("__secure", Bool(true)), Some(true))
  assert_eq(winui3_secure_prop("__secure", Bool(false)), Some(false))
  assert_eq(winui3_secure_prop("secure", Bool(true)), Some(true))
  assert_eq(winui3_secure_prop("secure", Str("true")), Some(true))
  assert_eq(winui3_secure_prop("secure", Num(0.0)), Some(false))
  assert_eq(winui3_secure_prop("aria-checked", Bool(true)), None)
}

///|
test "winui3_border_paint keeps per-side widths and the first painted colour" {
  assert_true(winui3_border_paint(None) is None)
  assert_true(
    winui3_border_paint(Some(@TailwindTokens.BorderSides::none())) is None,
  )
  let bottom_only = @TailwindTokens.BorderSides::none()
  bottom_only.bottom_width = 2.0
  bottom_only.bottom_color = 0xFF0000FFU
  match winui3_border_paint(Some(bottom_only)) {
    Some(bp) => {
      assert_eq((bp.left, bp.top, bp.right, bp.bottom), (0.0, 0.0, 0.0, 2.0))
      assert_eq(bp.color.r(), 255)
      assert_eq(bp.color.g(), 0)
    }
    None => fail("expected a border")
  }
}

///|
test "winui3 text / dpi / theme helpers" {
  assert_eq(winui3_css_font_weight(0, 400), 400)
  assert_eq(winui3_css_font_weight(650, 400), 650)
  assert_eq(winui3_css_font_weight(1200, 400), 900)
  assert_eq(winui3_scale_for_dpi(0U), 1.0)
  assert_eq(winui3_scale_for_dpi(96U), 1.0)
  assert_eq(winui3_scale_for_dpi(144U), 1.5)
  // OS light -> dark moves a light surface; unrelated broadcasts do not.
  assert_eq(winui3_follow_os_theme(false, true, false), Some(true))
  assert_eq(winui3_follow_os_theme(true, false, true), Some(false))
  assert_eq(winui3_follow_os_theme(false, false, true), None)
  assert_eq(winui3_follow_os_theme(false, true, true), None)
  let a = winui3_accessibility(
    @UiHostCore.AccessibilityState::default(),
    reduce_motion=true,
    high_contrast=true,
  )
  assert_true(a.reduce_motion)
  assert_true(a.high_contrast)
  assert_false(a.screen_reader)
}

///|
test "winui3 device hub follows reduce motion / high contrast / scale" {
  let hub = @UiHostCore.HostDeviceHub::new()
  hub.set_accessibility(
    winui3_accessibility(
      hub.state().accessibility,
      reduce_motion=true,
      high_contrast=false,
    ),
  )
  hub.set_dimensions({
    width: 800.0,
    height: 600.0,
    scale: winui3_scale_for_dpi(120U),
  })
  assert_true(hub.state().accessibility.reduce_motion)
  assert_eq(hub.state().dimensions.scale, 1.25)
}

///|
test "native_alert argument splits into title and body" {
  assert_eq(
    winui3_alert_parts("Saved\nAll notes synced"),
    ("Saved", "All notes synced"),
  )
  assert_eq(winui3_alert_parts("Just a title"), ("Just a title", ""))
}

///|
test "color_well Windows.UI.Color packing round-trips" {
  let c = winui3_color_u32(255, 0x3B, 0x82, 0xF6)
  assert_eq(c & 0xFFU, 0xFFU)
  assert_eq(winui3_hex_from_color_u32(c), "#3b82f6")
  assert_eq(
    winui3_hex_from_color_u32(winui3_color_u32(255, 0, 0, 0)),
    "#000000",
  )
}

///|
test "date_picker date / time-of-day splicing keeps the other half" {
  // 2026-12-11T03:00Z
  let ms = @UiHostCore.date_from_wire_fields(2026, 12, 11, 3, 0).unwrap()
  assert_eq(winui3_time_of_day_ticks(ms), 3L * 3600L * 10000000L)
  // TimePicker 14:30 keeps the date.
  let t = (14L * 60L + 30L) * 60L * 10000000L
  assert_eq(
    winui3_with_time_of_day(ms, t).map(fn(v) {
      @UiHostCore.format_date_wire(v, "datetime")
    }),
    Some("2026-12-11T14:30"),
  )
  // CalendarDatePicker 2027-01-02 keeps 03:00.
  assert_eq(
    winui3_with_date(ms, 20270102).map(fn(v) {
      @UiHostCore.format_date_wire(v, "datetime")
    }),
    Some("2027-01-02T03:00"),
  )
  assert_eq(winui3_with_date(ms, 0), None)
  assert_eq(winui3_with_date(ms, 20260230), None)
}

///|
test "stepper snapping and date_picker sizes" {
  assert_eq(winui3_stepper_snap(5.4, 0.0, 10.0, 1.0), 5.0)
  assert_eq(winui3_stepper_snap(42.0, 0.0, 10.0, 1.0), 10.0)
  assert_eq(winui3_stepper_snap(0.26, 0.0, 1.0, 0.25), 0.25)
  assert_eq(winui3_date_picker_size("date"), (150.0, 32.0))
  assert_eq(winui3_date_picker_size("time"), (242.0, 32.0))
  assert_eq(winui3_date_picker_size("datetime"), (398.0, 32.0))
}

///|
test "IReference<DateTime> IID matches the WinRT pinterface signature" {
  assert_eq(
    iid_ireference_datetime.to_string(),
    "5541d8a7-497c-5aa4-86fc-7713adbf2a2c",
  )
  assert_eq(
    iid_window_closed_handler.to_string(),
    "2a954d28-7f8b-5479-8ce9-900424a0409f",
  )
  assert_eq(
    iid_password_box.to_string(),
    "6d3ccff7-aaee-5adc-8298-33300fa119da",
  )
}

///|
test "frame clock / window hook / dpi stubs are host-safe" {
  assert_eq(c_frame_clock_kind(), 0)
  c_frame_clock_attach(0UL)
  assert_eq(c_frame_clock_kind(), 0)
  assert_eq(c_hook_window(0UL, 1), 0)
  assert_eq(
    c_subscribe_event_iid(0UL, 20, 1, iid_window_closed_handler.to_bytes()),
    0L,
  )
  c_unhook_window(0UL)
  assert_eq(c_window_dpi(0UL), 0U)
  assert_eq(c_high_contrast(), 0)
  assert_eq(c_ticks_local_ymd(0L), 0)
  let mut fired = 0
  schedule_winui3_frame(fn(_now) { fired += 1 })
  dispatch_winui3_frame(1.0)
  assert_eq(fired, 1)
}

///|
test "styled control backgrounds get a contrasting text colour" {
  let white = @TailwindTokens.RgbaColor::from_u32(0xFFFFFFFFU)
  let dark = @TailwindTokens.RgbaColor::from_u32(0x1F2937FFU)
  let clear = @TailwindTokens.RgbaColor::from_u32(0xFFFFFF00U)
  assert_eq(winui3_contrast_fg(white).map(fn(c) { c.r() }), Some(0x1A))
  assert_eq(winui3_contrast_fg(dark).map(fn(c) { c.r() }), Some(0xFF))
  assert_true(winui3_contrast_fg(clear) is None)
}
