///|
test "Fabric 0.5.3 unified Fenwick VirtualListState: variable sizes, windowing, align, anchor, and grid" {
  let list = @Fabric.VirtualListState::new(
    1,
    count=100,
    estimated_size=40.0,
    gap=4.0,
    padding_start=10.0,
    padding_end=14.0,
  )
  // Initial content_len: 10 + 14 + 100*40 + 99*4 = 4420
  assert_eq(list.content_len(), 4420.0)
  assert_eq(list.item_offset(0), 10.0)
  assert_eq(list.item_offset(1), 54.0)
  assert_eq(list.item_offset(10), 10.0 + 10.0 * 44.0)
  assert_false(list.is_item_measured(2))
  assert_eq(list.measured_item_size(2), None)

  // O(log N) in-place Fenwick update on measured height
  let delta = list.set_item_size(2, 100.0)
  assert_eq(delta, 60.0)
  assert_true(list.is_item_measured(2))
  assert_eq(list.measured_item_size(2), Some(100.0))
  assert_eq(list.item_offset(2), 10.0 + 2.0 * 44.0)
  assert_eq(list.item_offset(3), 10.0 + 2.0 * 44.0 + 104.0)
  assert_eq(list.content_len(), 4480.0)

  // Gap-only interval [50.5, 53.5) lies strictly inside item 0's trailing 4px gap [50, 54) -> None
  assert_eq(list.items_in(50.5, 53.5), None)

  // Visible window with overscan
  let win = list.visible_window(100.0, 200.0, overscan=50.0)
  assert_true(win.start_index <= 1)
  assert_true(win.end_index > 5)
  assert_eq(win.total_height, 4480.0)

  // Scroll-to-index alignment modes: Start, Center, End, Auto
  let off_start = list.scroll_offset_for_index(10, 300.0, align=Start)
  assert_eq(off_start, list.item_offset(10))
  let off_center = list.scroll_offset_for_index(10, 300.0, align=Center)
  assert_eq(off_center, list.item_offset(10) + 20.0 - 150.0)
  let off_end = list.scroll_offset_for_index(10, 300.0, align=End)
  assert_eq(off_end, list.item_offset(10) + 40.0 - 300.0)
  // Auto stays put when item 10 is already visible in [450, 750]
  let off_auto_vis = list.scroll_offset_for_index(
    10,
    300.0,
    align=Auto,
    current_offset=450.0,
  )
  assert_eq(off_auto_vis, 450.0)

  // Anchor capture & restore + measure_item anchor preservation above viewport
  let anchor = list.anchor_at(520.0)
  match anchor {
    Some((a_idx, in_off)) => {
      assert_true(a_idx > 3)
      let restored = list.restore_anchor(a_idx, in_off, viewport_extent=300.0)
      assert_true((restored - 520.0).abs() < 1.0e-6)
    }
    None => fail("expected visible anchor")
  }
  // Growing item 0 above scroll_offset=520 shifts anchor by +30
  let shift = list.measure_item(
    0,
    70.0,
    current_offset=520.0,
    viewport_extent=300.0,
  )
  assert_eq(shift, 30.0)
  // Growing item 50 below scroll_offset=520 produces 0 anchor shift
  assert_eq(
    list.measure_item(50, 90.0, current_offset=520.0, viewport_extent=300.0),
    0.0,
  )

  // Stateless compute_virtual_window over variable sizes
  let sw = @Fabric.compute_virtual_window(
    [50.0, 100.0, 50.0, 80.0, 120.0],
    scroll_offset=100.0,
    viewport_extent=100.0,
    overscan=0.0,
  )
  assert_eq(sw.start_index, 1)
  assert_eq(sw.end_index, 3)
  assert_eq(sw.top_spacer, 50.0)
  assert_eq(sw.bottom_spacer, 200.0)
  assert_eq(sw.total_height, 400.0)

  // 10,000-item Fenwick scale sanity + direct grid mutation coherence
  let big = @Fabric.VirtualListState::new(
    2,
    count=10000,
    estimated_size=32.0,
    gap=2.0,
  )
  assert_eq(big.item_offset(9999), 9999.0 * 34.0)
  ignore(big.set_item_size(5000, 132.0))
  assert_eq(big.item_offset(9999), 9999.0 * 34.0 + 100.0)
  big.grid = Some(
    @Fabric.GridGeometry::new(columns=4, row_spacing=8.0, cell_height=64.0),
  )
  // 2500 rows * 64 + 2499 * 8 = 160000 + 19992 = 179992
  assert_eq(big.content_len(), 179992.0)
}

///|
test "Fabric 0.5.3 FramePacer anti-ping-pong hysteresis, probe verification, and idle mode" {
  let pacer = @Fabric.FramePacer::new()
  let mut t = 0.0
  for _ in 0..<10 {
    let d = pacer.record_frame(t, 4.0)
    assert_eq(d.target_fps, 120)
    assert_eq(d.divisor, 1)
    t += 8.33
  }
  // Single outlier spike + clean recovery must NOT demote
  let spike = pacer.record_frame(t, 25.0)
  t += 8.33
  assert_eq(spike.divisor, 1)
  let recover = pacer.record_frame(t, 4.2)
  t += 8.33
  assert_eq(recover.divisor, 1)
  assert_eq(pacer.late_count(), 1)
  assert_eq(pacer.demote_count(), 0)

  // 3 consecutive over-budget frames demote 120Hz -> 60Hz
  ignore(pacer.record_frame(t, 10.5))
  t += 8.33
  ignore(pacer.record_frame(t, 10.5))
  t += 8.33
  let d3 = pacer.record_frame(t, 10.5)
  assert_eq(d3.divisor, 2)
  assert_eq(d3.target_fps, 60)
  assert_eq(d3.tier, @Fabric.FramePacerTier::Standard60)
  assert_true(d3.changed)
  assert_eq(pacer.demote_count(), 1)

  // Wait past 2000ms cooldown with >=30 clean frames -> enters 16-frame probe
  t += 2100.0
  let mut promoted = false
  for _ in 0..<60 {
    let d = pacer.record_frame(t, 3.0)
    t += 16.67
    if d.divisor == 1 {
      promoted = true
      assert_true(pacer.is_probing())
      break
    }
  }
  assert_true(promoted)

  // Abort probe on hot frame -> falls back to divisor 2 & doubles cooldown to 4000ms
  let abort = pacer.record_frame(t, 9.5)
  assert_eq(abort.divisor, 2)
  assert_eq(pacer.probe_abort_count(), 1)
  assert_eq(pacer.cooldown_ms(), 4000.0)

  // Idle / wake transitions
  let idle_d = pacer.record_frame(t + 16.0, 0.0, active=false)
  assert_true(pacer.is_idle())
  assert_eq(idle_d.target_fps, 0)
  assert_eq(idle_d.tier, @Fabric.FramePacerTier::Idle)
  let wake_d = pacer.record_frame(t + 500.0, 3.0, active=true)
  assert_false(pacer.is_idle())
  assert_true(wake_d.changed)
}

///|
test "Fabric 0.5.3 FrameCommitQueue coalesces last-write-wins in single commit" {
  let q = @Fabric.FrameCommitQueue::new()
  let log : Array[String] = []
  let mut scopes = 0

  // Empty drain does not invoke commit_scope
  assert_eq(
    q.drain_in_single_commit(fn(run) {
      scopes += 1
      run()
    }),
    0,
  )
  assert_eq(scopes, 0)

  // Duplicate key 10 coalesces to last write while preserving insertion order [10, 20]
  q.enqueue(10, fn() { log.push("10-old") })
  q.enqueue(20, fn() { log.push("20") })
  q.enqueue(10, fn() { log.push("10-new") })
  assert_eq(q.pending_len(), 2)

  let ran = q.drain_in_single_commit(fn(run) {
    scopes += 1
    run()
  })
  assert_eq(ran, 2)
  assert_eq(scopes, 1)
  assert_eq(q.pending_len(), 0)
  assert_eq(q.total_commits(), 1)
  assert_eq(q.total_actions(), 2)
  assert_eq(log, ["10-new", "20"])
}

///|
test "Fabric 0.5.3 ReadyGateTracker lifecycle, timeout reveal, and timeout parser" {
  assert_eq(@Fabric.parse_ready_gate_timeout_ms(""), 1000.0)
  assert_eq(@Fabric.parse_ready_gate_timeout_ms(" 250.5 "), 250.5)
  assert_eq(@Fabric.parse_ready_gate_timeout_ms("bad"), 1000.0)

  let gates = @Fabric.ReadyGateTracker::new()
  assert_true(gates.register(7, now_ms=100.0, timeout_ms=500.0))
  assert_true(gates.register(8, now_ms=100.0, timeout_ms=200.0))
  assert_true(gates.is_holding(7))
  assert_true(gates.has_pending())

  // Explicit ready reveals node 7
  assert_eq(gates.set_ready(7, true, now_ms=150.0), Some(false))
  assert_false(gates.is_holding(7))
  // Re-registering an already-settled gate is a no-op
  assert_false(gates.register(7, now_ms=160.0, timeout_ms=500.0))

  // Tick at 250ms: node 8 has elapsed 150ms < 200ms -> still pending
  assert_eq(gates.tick(250.0), [])
  assert_true(gates.is_holding(8))

  // Tick at 300ms: node 8 times out and reveals
  assert_eq(gates.tick(300.0), [8])
  assert_false(gates.is_holding(8))
  assert_false(gates.has_pending())
  match gates.snapshot(8, now_ms=300.0) {
    Some(snap) => {
      assert_eq(snap.phase, @Fabric.ReadyGatePhase::TimedOut)
      assert_eq(snap.elapsed_ms, 200.0)
      assert_false(snap.holding_presentation)
    }
    None => fail("expected snapshot for node 8")
  }
}

///|
test "Fabric 0.5.3 BiDi selection normalization, link hit-testing, and RTL polygon builder" {
  assert_eq(@Fabric.normalize_bidi_interval(120.0, 40.0), (40.0, 120.0))
  assert_true(@Fabric.bidi_interval_contains(80.0, 120.0, 40.0))
  assert_false(@Fabric.bidi_interval_contains(40.0, 40.0, 40.0))

  let rtl_rect = @Fabric.Rect::new(x=120.0, y=30.0, w=-80.0, h=-20.0)
  assert_eq(
    @Fabric.normalize_bidi_rect(rtl_rect),
    @Fabric.Rect::new(x=40.0, y=10.0, w=80.0, h=20.0),
  )
  assert_eq(
    @Fabric.bidi_rect_from_span(120.0, 40.0, 10.0, 20.0),
    @Fabric.Rect::new(x=40.0, y=10.0, w=80.0, h=20.0),
  )
  assert_true(@Fabric.bidi_link_hit_test(80.0, 20.0, 120.0, 40.0, 10.0, 30.0))
  assert_false(@Fabric.bidi_link_hit_test(10.0, 20.0, 120.0, 40.0, 10.0, 30.0))

  // build_selection_polygons directly normalizes reversed RTL line spans
  let polys = @Fabric.build_selection_polygons([
    @Fabric.Rect::new(x=120.0, y=10.0, w=-80.0, h=20.0),
    @Fabric.Rect::new(x=100.0, y=32.0, w=-60.0, h=20.0),
  ])
  assert_eq(polys.length(), 1)
  let bounds = @Fabric.selection_polygon_bounds(polys[0])
  assert_eq(bounds, @Fabric.Rect::new(x=40.0, y=10.0, w=80.0, h=42.0))
}
