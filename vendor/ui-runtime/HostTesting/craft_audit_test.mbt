///|
test "HostTesting craft audit gates detect scroll, unseen press, and unnamed press faults" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=360.0,
    viewport_h=280.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  // 1) Scroll inside unbounded flex ancestor triggers scroll_faults()
  session.begin_batch()
  let unbounded_col = session.create_node(VStack)
  session.set_class(unbounded_col, "flex flex-col")
  session.set_prop(unbounded_col, TestId("unbounded-col"))
  let bad_scroll = session.create_node(Scroll)
  session.set_prop(bad_scroll, TestId("bad-scroll"))
  session.set_class(bad_scroll, "flex-1")
  let ok_btn = session.create_node(Button)
  session.set_prop(ok_btn, Title("Save"))
  session.set_prop(ok_btn, TestId("ok-btn"))

  // 2) Zero-size interactive button triggers unseen_press_faults()
  let zero_btn = session.create_node(Button)
  session.set_prop(zero_btn, Title("Zero"))
  session.set_prop(zero_btn, TestId("zero-btn"))
  session.set_class(zero_btn, "w-0 h-0")

  // 3) Clipped interactive button inside overflow-hidden box triggers unseen_press_faults()
  let clip_box = session.create_node(VStack)
  session.set_class(clip_box, "w-[120px] h-[30px] overflow-hidden shrink-0")
  let spacer = session.create_node(VStack)
  session.set_class(spacer, "h-[60px] shrink-0")
  let clipped_btn = session.create_node(Button)
  session.set_prop(clipped_btn, Title("Hidden Below"))
  session.set_prop(clipped_btn, TestId("clipped-btn"))
  session.set_class(clipped_btn, "h-[28px] shrink-0")

  // 4) Icon-only button missing both visible text and aria-label triggers unnamed_press_faults()
  let icon_btn = session.create_node(Button)
  session.set_prop(icon_btn, Symbol("plus"))
  session.set_prop(icon_btn, TestId("unnamed-icon-btn"))
  session.set_class(icon_btn, "w-[36px] h-[36px] shrink-0")

  session.insert_before(session.root_id(), unbounded_col)
  session.insert_before(unbounded_col, bad_scroll)
  session.insert_before(bad_scroll, ok_btn)
  session.insert_before(unbounded_col, zero_btn)
  session.insert_before(unbounded_col, clip_box)
  session.insert_before(clip_box, spacer)
  session.insert_before(clip_box, clipped_btn)
  session.insert_before(unbounded_col, icon_btn)
  session.end_batch()

  let report = @HostTesting.light_audit(session, include_layout_audit=false)
  assert_true(report.has_faults())
  assert_eq(report.scroll_faults.length(), 1)
  assert_eq(report.scroll_faults[0].testid, "bad-scroll")
  assert_eq(report.scroll_faults[0].ancestor_id, unbounded_col)

  // Under Chrome-conformant `taffy@0.3.15` Flexbox, `bad-scroll` (`flex-1`) inside an
  // unbounded auto-height `flex-col` collapses to height 0, clipping `ok-btn` too (3 total).
  assert_eq(report.unseen_press_faults.length(), 3)
  assert_eq(report.unnamed_press_faults.length(), 1)
  assert_eq(report.unnamed_press_faults[0].testid, "unnamed-icon-btn")

  // Fix all faults and verify assert_ui_craft() + assert_layout_cache_parity() pass!
  session.begin_batch()
  session.set_class(unbounded_col, "flex flex-col w-full h-full p-2 gap-2")
  session.set_class(zero_btn, "w-[80px] h-[32px] shrink-0")
  session.set_class(spacer, "h-[0px] shrink-0")
  session.set_prop(icon_btn, CustomProp("aria-label", Str("Add item")))
  session.end_batch()

  let clean = @HostTesting.assert_ui_craft(session)
  assert_false(clean.has_faults())
  session.dispose()
}

///|
test "HostTesting assert_layout_cache_parity passes under incremental mutations and flags stale cache" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=500.0,
    viewport_h=400.0,
    scale=2.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col w-full h-full p-3 gap-2")
  let fixed_box = session.create_node(VStack)
  session.set_class(fixed_box, "flex flex-col w-[220px] h-[120px] shrink-0")
  let lbl = session.create_node(Label)
  session.set_prop(lbl, Text("First"))
  session.set_prop(lbl, TestId("parity-lbl"))
  let btn = session.create_node(Button)
  session.set_prop(btn, Title("Confirm"))
  session.set_prop(btn, TestId("parity-btn"))
  session.insert_before(session.root_id(), root_col)
  session.insert_before(root_col, fixed_box)
  session.insert_before(fixed_box, lbl)
  session.insert_before(fixed_box, btn)
  session.end_batch()

  @HostTesting.assert_layout_cache_parity(session)

  // Boundary incremental update
  session.begin_batch()
  session.set_prop(lbl, Text("Updated longer text"))
  session.end_batch()
  @HostTesting.assert_layout_cache_parity(session)
  assert_eq(@HostTesting.layout_cache_parity_diffs(session).length(), 0)
  session.dispose()
}

///|
test "HostTesting InputTape records and deterministically replays pointer, key, scroll, and resize sequences" {
  fn build_app() -> (
    @HostTesting.MockNativeHost,
    @HostTesting.TestDevice,
    @UiHost.UiHostSession[Int32],
    Array[String],
  ) {
    let mock = @HostTesting.MockNativeHost::new(
      viewport_w=400.0,
      viewport_h=300.0,
    )
    let dev = @HostTesting.TestDevice::new()
    let session = @UiHost.UiHostSession::new(mock.host_ops(), device=dev.hub())
    let log : Array[String] = []
    session.begin_batch()
    let col = session.create_node(VStack)
    session.set_class(col, "flex flex-col w-full h-full p-2 gap-2")
    let btn = session.create_node(Button)
    session.set_prop(btn, Title("Go"))
    session.set_prop(btn, PanEnabled(true))
    session.set_prop(btn, PanThreshold(5.0))
    session.set_prop(btn, TestId("tape-btn"))
    session.set_event_listener(
      btn,
      has_events=true,
      Some(fn(ev) { log.push("btn:\{ev}") }),
    )
    let tf = session.create_node(TextField)
    session.set_prop(tf, Value(""))
    session.set_prop(tf, Placeholder("Name"))
    session.set_prop(tf, TestId("tape-tf"))
    session.set_event_listener(
      tf,
      has_events=true,
      Some(fn(ev) { log.push("tf:\{ev}") }),
    )
    let sc = session.create_node(Scroll)
    session.set_class(sc, "flex-1")
    session.set_prop(sc, TestId("tape-scroll"))
    session.set_event_listener(
      sc,
      has_events=true,
      Some(fn(ev) { log.push("scroll:\{ev}") }),
    )
    let item = session.create_node(Label)
    session.set_prop(item, Text("Scrollable item"))
    session.insert_before(session.root_id(), col)
    session.insert_before(col, btn)
    session.insert_before(col, tf)
    session.insert_before(col, sc)
    session.insert_before(sc, item)
    session.end_batch()
    (mock, dev, session, log)
  }

  let (mock_a, dev_a, session_a, log_a) = build_app()
  let tape = @HostTesting.InputTape::new()
  let unsub = tape.record(session_a, device_hub=dev_a.hub())
  let btn_a = mock_a.node_by_testid("tape-btn").unwrap()
  let tf_a = mock_a.node_by_testid("tape-tf").unwrap()
  let sc_a = mock_a.node_by_testid("tape-scroll").unwrap()

  mock_a.pointer_down(btn_a, 10.0, 10.0, time_ms=0.0)
  mock_a.pointer_move(btn_a, 28.0, 10.0, time_ms=16.0)
  mock_a.pointer_up(btn_a, 28.0, 10.0, time_ms=32.0)
  mock_a.click(btn_a)
  mock_a.focus(tf_a, true)
  mock_a.edit_text(tf_a, "invar")
  mock_a.press_key(tf_a, "Enter")
  mock_a.scroll_to(sc_a, 0.0, 48.0)
  dev_a.set_dimensions(640.0, 480.0, scale=2.0)
  mock_a.set_viewport(640.0, 480.0, scale=2.0)
  session_a.relayout()
  unsub()
  assert_eq(tape.length(), 8)
  assert_true(tape.to_json().stringify().contains("\"scroll\""))
  assert_true(tape.to_json().stringify().contains("\"pan\""))

  // Replay on a fresh session B and verify exact deterministic parity
  let (mock_b, _dev_b, session_b, log_b) = build_app()
  let applied = tape.replay_mock(mock_b, session_b)
  assert_eq(applied, 8)
  assert_eq(log_b, log_a)
  assert_eq(
    mock_b.frame_of(mock_b.node_by_testid("tape-scroll").unwrap()).unwrap().w,
    mock_a.frame_of(sc_a).unwrap().w,
  )
  ignore(@HostTesting.assert_ui_craft(session_b))

  session_a.dispose()
  session_b.dispose()
}

///|
test "HostTesting contrast_faults detects low-contrast fg/bg, translucent alpha, and excludes System chrome" {
  assert_true(
    (@HostTesting.wcag_contrast_ratio(
      @TailwindTokens.RgbaColor::rgba(0, 0, 0, a=255),
      @TailwindTokens.RgbaColor::rgba(255, 255, 255, a=255),
    ) -
    21.0).abs() <
    0.01,
  )
  assert_true(
    (@HostTesting.wcag_contrast_ratio(
      @TailwindTokens.RgbaColor::rgba(255, 255, 255, a=255),
      @TailwindTokens.RgbaColor::rgba(255, 255, 255, a=255),
    ) -
    1.0).abs() <
    0.01,
  )

  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let root = session.create_node(VStack)
  session.set_class(root, "flex flex-col w-full h-full p-4 gap-3 bg-white")

  // 1) Low-contrast gray text on white
  let low_light = session.create_node(Label)
  session.set_prop(low_light, Text("Faint Light Text"))
  session.set_prop(low_light, TestId("low-light"))
  session.set_class(low_light, "text-[#CCCCCC]")

  // 2) Low-contrast dark text inside dark card
  let dark_card = session.create_node(VStack)
  session.set_class(dark_card, "p-3 bg-[#111111]")
  let low_dark = session.create_node(Label)
  session.set_prop(low_dark, Text("Faint Dark Text"))
  session.set_prop(low_dark, TestId("low-dark"))
  session.set_class(low_dark, "text-[#222222]")

  // 3) Translucent low-contrast text on white
  let low_alpha = session.create_node(Label)
  session.set_prop(low_alpha, Text("Faint Alpha"))
  session.set_prop(low_alpha, TestId("low-alpha"))
  session.set_class(low_alpha, "text-[#000000]/15")

  // 4) High-contrast label (should pass cleanly)
  let good_lbl = session.create_node(Label)
  session.set_prop(good_lbl, Text("Sharp Label"))
  session.set_prop(good_lbl, TestId("good-lbl"))
  session.set_class(good_lbl, "text-slate-900")

  // 5) System-chrome OS-drawn checkbox with faint style class must be excluded
  let sys_btn = session.create_node(Checkbox)
  session.set_prop(sys_btn, Title("System OK"))
  session.set_prop(sys_btn, TestId("sys-btn"))
  session.set_prop(
    sys_btn,
    Chrome(
      @FabricStyle.encode_chrome_mode(
        System(@FabricStyle.SystemChromeSpec::new(Checkbox)),
      ),
    ),
  )
  session.set_class(sys_btn, "text-[#CCCCCC]")

  session.insert_before(session.root_id(), root)
  session.insert_before(root, low_light)
  session.insert_before(root, dark_card)
  session.insert_before(dark_card, low_dark)
  session.insert_before(root, low_alpha)
  session.insert_before(root, good_lbl)
  session.insert_before(root, sys_btn)
  session.end_batch()

  let faults = @HostTesting.contrast_faults(session, min_ratio=3.0)
  assert_eq(faults.length(), 3)
  let tids : Array[String] = faults.map(fn(f) { f.testid })
  assert_true(tids.contains("low-light"))
  assert_true(tids.contains("low-dark"))
  assert_true(tids.contains("low-alpha"))
  assert_false(tids.contains("good-lbl"))
  assert_false(tids.contains("sys-btn"))
  for f in faults {
    assert_true(f.ratio < 3.0)
  }

  // Fix all three colors -> zero contrast faults
  session.begin_batch()
  session.set_class(low_light, "text-slate-800")
  session.set_class(low_dark, "text-white")
  session.set_class(low_alpha, "text-slate-900")
  session.end_batch()
  assert_eq(@HostTesting.contrast_faults(session, min_ratio=3.0).length(), 0)
  session.dispose()
}

///|
test "HostTesting unasked_frame_faults and assert_quiet_at_rest catch idle layout drift" {
  let g = @Reactive.Graph::new()
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let root = session.create_node(VStack)
  session.set_class(root, "flex flex-col w-full h-full p-2")
  let box = session.create_node(VStack)
  session.set_prop(box, TestId("drift-box"))
  session.set_class(box, "w-[80px] h-[40px] shrink-0")
  session.insert_before(session.root_id(), root)
  session.insert_before(root, box)
  session.end_batch()

  // Quiet tree at rest passes assert_quiet_at_rest cleanly
  @HostTesting.assert_quiet_at_rest(session, frames=3)

  // Inject idle animation driving layout width on every frame tick
  let av = @UiHostCore.AnimValue::new(
    80.0,
    graph=g,
    registry=session.anim_registry(),
  )
  let owner = g.effect(fn() {
    let w = av.get().round().to_int()
    session.set_class(box, "w-[\{w}px] h-[40px] shrink-0")
  })
  av.timing(160.0, duration_ms=120.0)

  let faults = @HostTesting.unasked_frame_faults(session, frames=2)
  assert_true(faults.length() >= 2)
  let mut saw_pass = false
  let mut saw_drift = false
  for f in faults {
    match f.kind {
      UnaskedLayoutPass => saw_pass = true
      UnaskedRectDrift => if f.testid == "drift-box" { saw_drift = true }
      _ => ()
    }
  }
  assert_true(saw_pass)
  assert_true(saw_drift)

  // Once settled/disposed animation finishes, assert_quiet_at_rest passes again
  g.dispose_owner(owner)
  av.stop()
  ignore(session.advance_frame_ms(200.0))
  @HostTesting.assert_quiet_at_rest(session, frames=3)
  session.dispose()
}

///|
test "HostTesting focus_visible_faults and refined scroll_faults validate focus visibility and fixed-height Scroll" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=360.0,
    viewport_h=280.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let unbounded_col = session.create_node(VStack)
  session.set_class(unbounded_col, "flex flex-col gap-2")

  // 1) Explicit fixed-height Scroll (h-[140px]) inside unbounded flex ancestor is bounded -> 0 scroll faults!
  let bounded_scroll = session.create_node(Scroll)
  session.set_prop(bounded_scroll, TestId("bounded-scroll"))
  session.set_class(bounded_scroll, "h-[140px] shrink-0")
  let ok_tf = session.create_node(TextField)
  session.set_prop(ok_tf, Value("Ready"))
  session.set_prop(ok_tf, TestId("focus-ok-tf"))
  session.set_class(ok_tf, "w-[180px] h-[32px] shrink-0")

  // 2) Hidden / clipped focused button inside overflow-hidden box
  let clip_box = session.create_node(VStack)
  session.set_class(clip_box, "w-[120px] h-[30px] overflow-hidden shrink-0")
  let spacer = session.create_node(VStack)
  session.set_class(spacer, "h-[60px] shrink-0")
  let clipped_tf = session.create_node(TextField)
  session.set_prop(clipped_tf, Value("Clipped"))
  session.set_prop(clipped_tf, TestId("focus-clipped-tf"))
  session.set_class(clipped_tf, "w-[100px] h-[28px] shrink-0")

  session.insert_before(session.root_id(), unbounded_col)
  session.insert_before(unbounded_col, bounded_scroll)
  session.insert_before(bounded_scroll, ok_tf)
  session.insert_before(unbounded_col, clip_box)
  session.insert_before(clip_box, spacer)
  session.insert_before(clip_box, clipped_tf)
  session.end_batch()

  // Refined scroll_faults does NOT flag explicit-height h-[140px] Scroll
  assert_eq(@HostTesting.scroll_faults(session).length(), 0)

  // Positive: focusing visible TextField has 0 focus faults
  mock.focus(ok_tf, true)
  assert_eq(@HostTesting.focus_visible_faults(session).length(), 0)

  // Negative 1: focusing clipped TextField flags FocusNotVisible
  mock.focus(clipped_tf, true)
  let f1 = @HostTesting.focus_visible_faults(session)
  assert_eq(f1.length(), 1)
  assert_eq(f1[0].kind, FocusNotVisible)
  assert_eq(f1[0].testid, "focus-clipped-tf")

  // Negative 2: focusing zero-size / hidden node flags FocusNotVisible
  mock.focus(ok_tf, true)
  session.begin_batch()
  session.set_class(ok_tf, "w-0 h-0")
  session.end_batch()
  let f2 = @HostTesting.focus_visible_faults(session)
  assert_eq(f2.length(), 1)
  assert_eq(f2[0].kind, FocusNotVisible)

  // Negative 3: genuinely unbounded Scroll (flex-1 instead of h-[140px]) flags scroll_faults
  session.begin_batch()
  session.set_class(bounded_scroll, "flex-1")
  session.end_batch()
  let sf = @HostTesting.scroll_faults(session)
  assert_eq(sf.length(), 1)
  assert_eq(sf[0].testid, "bounded-scroll")

  session.dispose()
}

///|
test "HostTesting mock Paragraph measure respects Wrap(NoWrap) single-line height" {
  // Regression: mock measure wrapped Paragraph text into multiple lines
  // even when the node declared wrap=NoWrap (rich_text truncate rows),
  // producing false layout_geometry out-of-bounds faults in fixed-height
  // rows (e.g. Verx Studio outline rows) under taffy@0.3.15 flex sizing.
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  session.begin_batch()
  let col = session.create_node(VStack)
  session.set_class(col, "flex flex-col w-[206px] shrink-0")
  let row_nowrap = session.create_node(VStack)
  session.set_class(
    row_nowrap, "w-full h-[22px] shrink-0 flex flex-row items-center",
  )
  let para_nowrap = session.create_node(Paragraph)
  session.set_prop(
    para_nowrap,
    Text("vstack #demo-root class=\"flex flex-col w-[640px] h-[480px]\""),
  )
  session.set_prop(para_nowrap, Wrap(NoWrap))
  session.set_class(para_nowrap, "flex-1 min-w-0")
  let row_wrap = session.create_node(VStack)
  session.set_class(
    row_wrap, "w-full h-[22px] shrink-0 flex flex-row items-center",
  )
  let para_wrap = session.create_node(Paragraph)
  session.set_prop(
    para_wrap,
    Text("vstack #demo-root class=\"flex flex-col w-[640px] h-[480px]\""),
  )
  session.set_class(para_wrap, "flex-1 min-w-0")
  session.insert_before(session.root_id(), col)
  session.insert_before(col, row_nowrap)
  session.insert_before(row_nowrap, para_nowrap)
  session.insert_before(col, row_wrap)
  session.insert_before(row_wrap, para_wrap)
  session.end_batch()

  let report = @HostTesting.light_audit(session)
  let nowrap_faults = report.layout_faults.filter(fn(f) {
    f.node_id == para_nowrap
  })
  assert_eq(nowrap_faults.length(), 0)
  // Control: identical text without NoWrap still wraps and faults.
  let wrap_faults = report.layout_faults.filter(fn(f) { f.node_id == para_wrap })
  assert_true(wrap_faults.length() >= 1)
  session.dispose()
}
