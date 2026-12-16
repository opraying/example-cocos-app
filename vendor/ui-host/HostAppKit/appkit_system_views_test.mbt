///|
/// Regression tests for the macOS system extended views (`text_area`, `radio`,
/// `stepper`, `date_picker`, `color_well`, `glass_view`) registered by every
/// `AppKitSurface` constructor, driven through a bare `UiHostSession` the way
/// engine guests (Hermes) use `HostAppKit`.

///|
test "HostAppKit registers all 6 system extended views on every surface with real AppKit views and non-zero intrinsic measure" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=500.0,
    height=520.0,
  )
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  for
    name in [
      "text_area", "radio", "stepper", "date_picker", "color_well", "glass_view",
    ] {
    assert_true(session.has_view(name))
  }
  let diags : Array[String] = []
  session.set_diagnostic_handler(Some(fn(msg) { diags.push(msg) }))

  let events : Array[String] = []
  session.begin_batch()
  let col = session.create_node(VStack)
  session.set_class(col, "flex flex-col items-start gap-1.5")
  let ta = session.create_node(Custom("text_area"))
  session.set_prop(ta, Value("Hello AppKit"))
  session.set_prop(ta, Placeholder("Notes"))
  session.set_prop(ta, TestId("ext-text_area"))
  let radio = session.create_node(Custom("radio"))
  session.set_prop(radio, Title("Option A"))
  session.set_prop(radio, Checked(true))
  session.set_prop(radio, TestId("ext-radio"))
  session.set_event_listener(
    radio,
    has_events=true,
    Some(fn(ev) { events.push("radio:\{ev}") }),
  )
  // `num_value` before `min`/`max`: 150 must survive NSStepper's default
  // [0, 100] clamp once the declared range arrives.
  let stepper = session.create_node(Custom("stepper"))
  session.set_prop(stepper, NumValue(150.0))
  session.set_prop(stepper, Min(100.0))
  session.set_prop(stepper, Max(200.0))
  session.set_prop(stepper, Step(5.0))
  session.set_prop(stepper, TestId("ext-stepper"))
  let dp = session.create_node(Custom("date_picker"))
  session.set_prop(dp, NumValue(1700000000000.0))
  session.set_prop(dp, CustomProp("dateMode", Str("datetime")))
  session.set_prop(dp, TestId("ext-date_picker"))
  let cw = session.create_node(Custom("color_well"))
  session.set_prop(cw, Value("#ff0000"))
  session.set_prop(cw, TestId("ext-color_well"))
  let glass_empty = session.create_node(Custom("glass_view"))
  session.set_prop(glass_empty, TestId("ext-glass_empty"))
  let glass = session.create_node(Custom("glass_view"))
  session.set_prop(glass, CustomProp("material", Str("sidebar")))
  session.set_prop(glass, CornerRadius(12.0))
  session.set_prop(glass, TestId("ext-glass_with_child"))
  let lbl = session.create_node(Label)
  session.set_prop(lbl, Text("Inside Glass"))
  session.set_prop(lbl, TestId("ext-glass-lbl"))
  session.insert_before(session.root_node().id, col)
  for child in [ta, radio, stepper, dp, cw, glass_empty, glass] {
    session.insert_before(col, child)
  }
  session.insert_before(glass, lbl)
  session.end_batch()
  session.relayout()
  assert_eq(diags, [])

  // 1. Every control (including the empty glass_view) measures non-zero.
  for
    tid in [
      "ext-text_area", "ext-radio", "ext-stepper", "ext-date_picker", "ext-color_well",
      "ext-glass_empty", "ext-glass_with_child",
    ] {
    let frame = surface.frame_by_testid(tid).unwrap()
    assert_true(frame.w > 0.0 && frame.h > 0.0)
  }

  // 2. text_area: real NSScrollView + NSTextView with IME has_marked_text safety.
  let ta_sv = @AppKit.NSScrollView::from_object(
    surface
    .view_of(surface.node_by_testid("ext-text_area").unwrap())
    .unwrap()
    .as_object(),
  )
  let tv = @AppKit.NSTextView::from_object(
    ta_sv.document_view().unwrap().as_object(),
  )
  assert_false(tv.has_marked_text())
  assert_eq(tv.as_nstext().string(), "Hello AppKit")

  // 3. radio: real NSButton(radio); a click routes Press through the session.
  let radio_btn = @AppKit.NSButton::from_object(
    surface
    .view_of(surface.node_by_testid("ext-radio").unwrap())
    .unwrap()
    .as_object(),
  )
  assert_eq(radio_btn.title(), "Option A")
  assert_eq(radio_btn.state(), 1L)
  radio_btn.as_nscontrol().perform_click()
  assert_eq(events, ["radio:Press"])

  // 4. stepper: real NSStepper keeps the out-of-default-range value.
  let ns_stepper = @AppKit.NSStepper::from_object(
    surface
    .view_of(surface.node_by_testid("ext-stepper").unwrap())
    .unwrap()
    .as_object(),
  )
  assert_eq(ns_stepper.min_value(), 100.0)
  assert_eq(ns_stepper.max_value(), 200.0)
  assert_eq(ns_stepper.increment(), 5.0)
  assert_eq(ns_stepper.as_nscontrol().double_value(), 150.0)

  // 5. date_picker: real NSDatePicker synced to epoch_ms.
  let ns_dp = @AppKit.NSDatePicker::from_object(
    surface
    .view_of(surface.node_by_testid("ext-date_picker").unwrap())
    .unwrap()
    .as_object(),
  )
  assert_true(
    (ns_dp.date_value().time_interval_since1970() * 1000.0 - 1700000000000.0).abs() <
    1.0,
  )

  // 6. color_well: real NSColorWell synced to #ff0000.
  let ns_cw = @AppKit.NSColorWell::from_object(
    surface
    .view_of(surface.node_by_testid("ext-color_well").unwrap())
    .unwrap()
    .as_object(),
  )
  let srgb = ns_cw
    .color()
    .color_using_color_space(@AppKit.NSColorSpace::s_rgb_color_space())
    .unwrap()
  assert_true(srgb.red_component() > 0.99)
  assert_true(srgb.green_component() < 0.01)
  assert_true(srgb.blue_component() < 0.01)

  // 7. glass_view: hosts a backdrop subview and lays out children.
  let gl_view = surface
    .view_of(surface.node_by_testid("ext-glass_with_child").unwrap())
    .unwrap()
  assert_true(gl_view.subviews().count() >= 2UL)
  let lbl_frame = surface.frame_by_testid("ext-glass-lbl").unwrap()
  assert_true(lbl_frame.w > 0.0 && lbl_frame.h > 0.0)

  // 8. Re-registering (system views + default plugins) never clobbers live
  //    view state maps.
  @HostAppKit.register_system_views(surface)
  @HostAppKit.register_default_plugins(surface, session)
  session.set_prop(ta, Value("After Re-Register"))
  session.set_prop(stepper, NumValue(175.0))
  session.flush()
  assert_eq(tv.as_nstext().string(), "After Re-Register")
  assert_eq(ns_stepper.as_nscontrol().double_value(), 175.0)

  session.dispose()
  surface.close()
}

///|
test "HostAppKit system views stay overridable via define_view" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=200.0,
    height=200.0,
  )
  let created = Ref(0)
  surface.define_view(
    "date_picker",
    @UiHostCore.HostCustomViewSpec::make(create=fn() {
      created.val += 1
      surface.create_custom_view(name="date_picker").0
    }),
  )
  // A later `register_system_views` keeps the host override.
  @HostAppKit.register_system_views(surface)
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  let dp = session.create_node(Custom("date_picker"))
  session.set_prop(dp, TestId("override-dp"))
  session.insert_before(session.root_node().id, dp)
  session.flush()
  assert_eq(created.val, 1)
  let view = surface
    .view_of(surface.node_by_testid("override-dp").unwrap())
    .unwrap()
  assert_false(
    view.as_nsobject().is_kind_of_class(@AppKit.NSDatePicker::class()),
  )
  session.dispose()
  surface.close()
}
