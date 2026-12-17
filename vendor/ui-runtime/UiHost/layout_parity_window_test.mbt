///|
test "UiHostSession WindowKey stale-event gating and FrameLateGate chain-break" {
  let scheduled : Array[(Double) -> Unit] = []
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let ops = mock.host_ops_with(schedule_frame=fn(cb) { scheduled.push(cb) })
  let table = @UiHostCore.WindowSlotTable::new()
  let key1 = table.alloc()
  let session = @UiHost.UiHostSession::new(ops, window_key=key1)

  let clicks : Array[Int32] = []
  session.begin_batch()
  let btn = session.create_node(Button)
  session.set_prop(btn, Title("Run"))
  session.set_event_listener(
    btn,
    has_events=true,
    Some(fn(ev) { if ev is Press { clicks.push(1) } }),
  )
  session.insert_before(session.root_id(), btn)
  session.end_batch()

  assert_eq(session.window_key(), key1)
  assert_true(session.emit_window_event(key1, btn, Press))
  assert_eq(clicks.length(), 1)

  // Stale key from another generation is rejected
  let stale_key = @UiHostCore.WindowKey::make(key1.wid(), key1.gen() + 1U)
  assert_false(session.emit_window_event(stale_key, btn, Press))
  assert_eq(clicks.length(), 1)
  assert_eq(session.stale_event_rejected_count(), 1L)

  // Animation loop schedules frames and breaks chain when animation finishes
  let av = @UiHostCore.AnimValue::new(0.0, registry=session.anim_registry())
  av.timing(1.0, duration_ms=30.0, easing=Linear)
  assert_true(session.has_active_animations())
  assert_true(scheduled.length() >= 1)
  let stale_cb = scheduled[0]
  // Drive frames until settled
  let mut idx = 0
  while idx < scheduled.length() && idx < 16 {
    scheduled[idx]((idx + 1).to_double() * 20.0)
    idx += 1
  }
  assert_false(session.has_active_animations())
  assert_false(session.frame_late_gate().is_running())
  assert_true(session.frame_late_gate().broken_count() >= 1L)

  // Re-invoking captured stale display-link callback after chain-break is rejected
  stale_cb(999.0)
  assert_true(session.frame_late_gate().late_rejected_count() >= 1L)

  session.dispose()
  assert_false(session.emit_window_event(key1, btn, Press))
}

///|
test "UiHostSession::compute_fresh_layout_rects matches incremental layout across Scroll sticky, Grid, ZStack, and Popover" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=360.0,
    scale=2.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col w-full h-full p-2 gap-2")

  let grid = session.create_node(Grid)
  session.set_class(grid, "grid grid-cols-2 gap-2 shrink-0")
  let g0 = session.create_node(VStack)
  session.set_class(g0, "h-8")
  let g0_lbl = session.create_node(Label)
  session.set_prop(g0_lbl, Text("Cell A"))
  let g1 = session.create_node(ZStack)
  session.set_prop(g1, Align(Center))
  session.set_class(g1, "h-8")
  let g1_lbl = session.create_node(Label)
  session.set_prop(g1_lbl, Text("Centered"))

  let scroll = session.create_node(Scroll)
  session.set_class(scroll, "flex-1")
  let hdr = session.create_node(Label)
  session.set_prop(hdr, Sticky(true))
  session.set_prop(hdr, Text("Section"))
  let item = session.create_node(Button)
  session.set_prop(item, Title("Action"))

  let pop = session.create_node(Popover)
  session.set_prop(pop, Open(true))
  session.set_prop(pop, AnchorWidth(120.0))
  let pop_lbl = session.create_node(Label)
  session.set_prop(pop_lbl, Text("Popover item"))

  session.insert_before(session.root_id(), root_col)
  session.insert_before(root_col, grid)
  session.insert_before(grid, g0)
  session.insert_before(g0, g0_lbl)
  session.insert_before(grid, g1)
  session.insert_before(g1, g1_lbl)
  session.insert_before(root_col, scroll)
  session.insert_before(scroll, hdr)
  session.insert_before(scroll, item)
  session.insert_before(root_col, pop)
  session.insert_before(pop, pop_lbl)
  session.end_batch()

  // Incremental edit on g0_lbl triggers partial layout
  session.begin_batch()
  session.set_prop(g0_lbl, Text("Cell A updated"))
  session.end_batch()

  let cached = session.snapshot_layout_rects()
  let fresh = session.compute_fresh_layout_rects()
  assert_eq(cached.length(), fresh.length())
  for id, c in cached {
    assert_eq(fresh.get(id), Some(c))
  }
  session.dispose()
}

///|
test "UiHostSession::compute_fresh_layout_rects preserves Scroll document padding and align" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=360.0,
    scale=2.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let scroll = session.create_node(Scroll)
  session.set_class(scroll, "w-[360px] h-[300px] flex flex-col p-4 pt-12 gap-3")
  let card = session.create_node(VStack)
  session.set_class(card, "flex flex-col p-2")
  let lbl = session.create_node(Label)
  session.set_prop(lbl, Text("Padded Scroll Content"))
  session.insert_before(session.root_id(), scroll)
  session.insert_before(scroll, card)
  session.insert_before(card, lbl)
  session.end_batch()

  let cached = session.snapshot_layout_rects()
  let fresh = session.compute_fresh_layout_rects()
  assert_eq(cached.length(), fresh.length())
  for id, c in cached {
    assert_eq(fresh.get(id), Some(c))
  }
  session.dispose()
}
