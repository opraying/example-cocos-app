///|
/// Quantitative unit and load tests (`native+js`) for `WorkMeter`, `WorkCursor`,
/// `FlipQuietKind::{QuietReset, QuietDelta}`, visible-span FLIP preservation on
/// 1,000-row virtual lists, and `is_quiet_frame` redraw/present skipping.

///|
priv struct QuietTestDriver {
  mut patches : Int32
  mut layouts : Int32
  mut presents : Int32
}

///|
fn QuietTestDriver::new() -> QuietTestDriver {
  { patches: 0, layouts: 0, presents: 0, }
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn platform_kind(_self) {
  @Fabric.PlatformKind::MacOS
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn create_node(
  _self,
  _id,
  _kind,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn mount_node(
  _self,
  _p,
  _c,
  _b,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn unmount_node(
  _self,
  _id,
  _d,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn patch_node_props(
  self,
  _id,
  _p,
) {
  self.patches += 1
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn apply_layout_and_transform(
  self,
  _id,
  _f,
  _t,
  _o,
) {
  self.layouts += 1
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn measure_text(
  _self,
  _t,
  _fs,
  _fw,
  _mw,
) {
  (40.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn viewport_metrics(_self) {
  (1280.0, 800.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn set_scroll_state(
  _self,
  _id,
  _ox,
  _oy,
  _z,
  _cw,
  _ch,
  _ia,
  _iv,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn apply_nav_layer(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn present_overlay(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn configure_input_and_focus(
  _self,
  _f,
  _s,
  _k,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn sync_ax_node(
  _self,
  _id,
  _p,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for QuietTestDriver with fn request_display_frame(
  _self,
  _active,
  _now,
) {
  ()
}

///|
test "WorkMeter disabled mode has zero overhead and never invokes clock" {
  let clock_calls = Ref(0)
  let meter = @Fabric.WorkMeter::new(enabled=false, clock=fn() {
    clock_calls.val += 1
    100L
  })
  assert_false(meter.is_enabled())
  let cursor = meter.cursor()

  meter.begin_seg()
  meter.bump(@Fabric.WorkCounter::Effects, delta=5L)
  meter.bump(@Fabric.WorkCounter::LayoutPasses)
  meter.record_layout_frame(rebuilt=true, repainted=true)
  meter.record_visual_only_frame()
  meter.record_quiet_frame()
  let res = meter.with_seg(fn() { 42 })
  assert_eq(res, 42)
  assert_eq(meter.end_seg(), 0L)

  assert_eq(clock_calls.val, 0)
  assert_eq(meter.seg_depth(), 0)
  assert_eq(meter.seg_time(), 0L)
  assert_true(meter.snapshot().is_zero())
  assert_true(cursor.take(meter).is_zero())

  // Enabling at runtime begins tracking immediately.
  meter.set_enabled(true)
  assert_true(meter.is_enabled())
  meter.bump(@Fabric.WorkCounter::Effects, delta=2L)
  assert_eq(cursor.peek(meter).effects, 2L)
}

///|
test "WorkMeter re-entrant segment nesting and injectable test clock avoid double counting" {
  let now_ns = Ref(1000L)
  let meter = @Fabric.WorkMeter::new(clock=fn() { now_ns.val })
  let c0 = meter.cursor()

  // Outer segment [1000..1500] containing nested inner [1100..1350] containing leaf [1200..1250].
  meter.begin_seg()
  now_ns.val = 1100L
  let inner_val = meter.with_seg(() => {
    now_ns.val = 1200L
    meter.begin_seg()
    now_ns.val = 1250L
    let leaf_dur = meter.end_seg()
    assert_eq(leaf_dur, 50L)
    now_ns.val = 1350L
    "nested-ok"
  })
  assert_eq(inner_val, "nested-ok")
  now_ns.val = 1500L
  let outer_dur = meter.end_seg()
  assert_eq(outer_dur, 500L)

  // Unmatched end_seg is safe no-op.
  assert_eq(meter.end_seg(), 0L)
  assert_eq(meter.seg_depth(), 0)

  let d = c0.take(meter)
  assert_eq(d.segs, 3L)
  assert_eq(d.reentered, 2L)
  assert_eq(d.seg_time, 500L)

  // Error unwind inside with_seg still closes the segment cleanly.
  let err_caught = try {
    let _ : Int32 = meter.with_seg(() => {
      now_ns.val = 2000L
      fail("boom")
    })
    false
  } catch {
    _ => true
  }
  assert_true(err_caught)
  assert_eq(meter.seg_depth(), 0)
  let d2 = c0.take(meter)
  assert_eq(d2.segs, 1L)
  assert_eq(d2.reentered, 0L)
  assert_eq(d2.seg_time, 500L)
}

///|
test "WorkMeter + WorkCursor prove 0 layout passes on visual-only and quiet frames" {
  let now_ns = Ref(0L)
  let meter = @Fabric.WorkMeter::new(clock=fn() { now_ns.val })
  let cursor = meter.cursor()

  let engine = @FabricStyle.StyleEngine::new()
  let r1 = engine.resolve(class_str="p-3 bg-white text-gray-900 rounded-md")
  let (vp1, _) = @FabricStyle.diff_visuals(None, r1.visuals)
  let (props1, _) = @Fabric.visual_patch_to_view_props(None, r1.visuals, vp1)

  // 1) Initial rebuild frame (1 layout pass, 1 rebuild, 1 repaint).
  meter.with_seg(fn() {
    now_ns.val += 100L
    meter.record_patch_frame(props1, rebuilt=true)
    meter.bump(@Fabric.WorkCounter::Effects, delta=3L)
    meter.bump(@Fabric.WorkCounter::ListReconciles)
  })
  let d_init = cursor.take(meter)
  assert_eq(d_init.layout_passes, 1L)
  assert_eq(d_init.rebuild_frames, 1L)
  assert_eq(d_init.repaint_frames, 1L)
  assert_eq(d_init.visual_only_frames, 0L)
  assert_eq(d_init.quiet_frames, 0L)
  assert_eq(d_init.effects, 3L)
  assert_eq(d_init.list_reconciles, 1L)
  assert_eq(d_init.segs, 1L)
  assert_eq(d_init.seg_time, 100L)

  // 2) 100 visual-only color/background frames -> 0 layout passes!
  let r2 = engine.resolve(class_str="p-3 bg-blue-500 text-white rounded-md")
  let (vp2, _) = @FabricStyle.diff_visuals(Some(r1.visuals), r2.visuals)
  let (raw2, _) = @Fabric.visual_patch_to_view_props(
    Some(r1.visuals),
    r2.visuals,
    vp2,
  )
  let (delta_vis, changed_vis) = raw2.diff_from(props1)
  assert_true(changed_vis)
  assert_true(delta_vis.is_visual_only())
  for _ in 0..<100 {
    meter.with_seg(fn() {
      now_ns.val += 20L
      meter.record_patch_frame(delta_vis)
    })
  }
  let d_vis = cursor.take(meter)
  assert_eq(d_vis.layout_passes, 0L)
  assert_eq(d_vis.rebuild_frames, 0L)
  assert_eq(d_vis.visual_only_frames, 100L)
  assert_eq(d_vis.repaint_frames, 100L)
  assert_eq(d_vis.quiet_frames, 0L)
  assert_eq(d_vis.segs, 100L)
  assert_eq(d_vis.seg_time, 2000L)

  // 3) 100 quiet zero-diff frames -> 0 layout passes AND 0 repaints!
  let (delta_quiet, changed_quiet) = raw2.diff_from(raw2)
  assert_false(changed_quiet)
  assert_true(delta_quiet.is_quiet_frame())
  for _ in 0..<100 {
    meter.record_patch_frame(delta_quiet)
  }
  let d_quiet = cursor.take(meter)
  assert_eq(d_quiet.layout_passes, 0L)
  assert_eq(d_quiet.repaint_frames, 0L)
  assert_eq(d_quiet.visual_only_frames, 0L)
  assert_eq(d_quiet.quiet_frames, 100L)

  // Monotone cumulative totals remain preserved on the meter.
  let total = meter.snapshot()
  assert_eq(total.get(@Fabric.WorkCounter::LayoutPasses), 1L)
  assert_eq(total.get(@Fabric.WorkCounter::VisualOnlyFrames), 100L)
  assert_eq(total.get(@Fabric.WorkCounter::QuietFrames), 100L)
}

///|
test "1,000-row VirtualListState + ListFlipTracker: offscreen prepend/append -> QuietDelta (0 FLIP resets), visible/boundary mutation -> QuietReset" {
  let vlist = @Fabric.VirtualListState::new(10, count=1000, estimated_size=40.0)
  let keys : Array[String] = Array(capacity=1000)
  for i in 0..<1000 {
    keys.push("row-" + i.to_string())
  }
  // Viewport height = 400px (10 rows), scrolled to y = 16000px -> visible [400, 410).
  let win0 = vlist.visible_window(16000.0, 400.0)
  assert_eq(win0.start_index, 400)
  assert_eq(win0.end_index, 410)
  let span0 = win0.to_visible_span()

  let tracker = @Fabric.ListFlipTracker::new(
    keys=keys[:],
    showing=keys[400:410],
  )
  tracker.begin_flips(10)
  assert_eq(tracker.active_flips(), 10)

  // (a) Prepend 100 rows strictly above viewport; anchor preserves scroll on row-400 (now index 500, y=20000).
  let prepended : Array[String] = Array(capacity=1100)
  for i in 0..<100 {
    prepended.push("pre-" + i.to_string())
  }
  prepended.append(keys)
  vlist.set_count(1100)
  let kind_prepend = vlist.classify_flip_quiet(
    keys[:],
    prepended[:],
    span0,
    20000.0,
    400.0,
  )
  assert_eq(kind_prepend, @Fabric.FlipQuietKind::QuietDelta)
  assert_eq(
    tracker.reconcile_keys(prepended[:], prepended[500:510]),
    @Fabric.FlipQuietKind::QuietDelta,
  )
  assert_eq(tracker.reset_count(), 0)
  assert_eq(tracker.delta_count(), 1)
  assert_eq(tracker.active_flips(), 10)

  // (b) Append 200 rows strictly below viewport -> QuietDelta (0 FLIP resets).
  let appended = prepended.copy()
  for i in 0..<200 {
    appended.push("post-" + i.to_string())
  }
  vlist.set_count(1300)
  let win1 = vlist.visible_window(20000.0, 400.0).to_visible_span()
  let kind_append = vlist.classify_flip_quiet(
    prepended[:],
    appended[:],
    win1,
    20000.0,
    400.0,
  )
  assert_eq(kind_append, @Fabric.FlipQuietKind::QuietDelta)
  assert_eq(
    tracker.reconcile_keys(appended[:], appended[500:510]),
    @Fabric.FlipQuietKind::QuietDelta,
  )
  assert_eq(tracker.reset_count(), 0)
  assert_eq(tracker.delta_count(), 2)
  assert_eq(tracker.active_flips(), 10)

  // (c) Scroll by 2 rows + offscreen append -> showing ∪ before_showing = [500..512) -> QuietDelta.
  let scrolled_append = appended.copy()
  scrolled_append.push("post-200")
  vlist.set_count(1301)
  assert_eq(
    vlist.classify_flip_quiet(
      appended[:],
      scrolled_append[:],
      win1,
      20080.0,
      400.0,
    ),
    @Fabric.FlipQuietKind::QuietDelta,
  )
  assert_eq(
    tracker.reconcile_keys(scrolled_append[:], scrolled_append[502:512]),
    @Fabric.FlipQuietKind::QuietDelta,
  )
  assert_eq(tracker.reset_count(), 0)
  assert_eq(tracker.active_flips(), 10)

  // (d) Identical frame increments quiet_frame_count and keeps FLIPs alive.
  assert_eq(
    tracker.reconcile_keys(scrolled_append[:], scrolled_append[502:512]),
    @Fabric.FlipQuietKind::QuietDelta,
  )
  assert_eq(tracker.quiet_frame_count(), 1)
  assert_eq(tracker.reset_count(), 0)

  // (e) Mutate data on a visible row -> QuietReset!
  assert_eq(
    @Fabric.classify_flip_quiet(
      scrolled_append[:],
      scrolled_append[:],
      scrolled_append[502:512],
      scrolled_append[502:512],
      mutated_keys=[scrolled_append[506]],
    ),
    @Fabric.FlipQuietKind::QuietReset,
  )

  // (f) Delete first boundary row (index 502) -> QuietReset!
  let del_first = scrolled_append.copy()
  ignore(del_first.remove(502))
  assert_eq(
    @Fabric.classify_flip_quiet(
      scrolled_append[:],
      del_first[:],
      scrolled_append[502:512],
      del_first[502:512],
    ),
    @Fabric.FlipQuietKind::QuietReset,
  )

  // (g) Mutate/replace last boundary row (index 511) -> QuietReset and resets active FLIPs!
  let mut_last = scrolled_append.copy()
  mut_last[511] = "row-411-mutated"
  assert_eq(
    tracker.reconcile_keys(mut_last[:], mut_last[502:512]),
    @Fabric.FlipQuietKind::QuietReset,
  )
  assert_eq(tracker.reset_count(), 1)
  assert_eq(tracker.active_flips(), 0)

  // (h) Insert inside visible span -> QuietReset!
  let ins_mid = mut_last.copy()
  ins_mid.insert(507, "inserted-mid")
  assert_eq(
    @Fabric.classify_flip_quiet(
      mut_last[:],
      ins_mid[:],
      mut_last[502:512],
      ins_mid[502:512],
    ),
    @Fabric.FlipQuietKind::QuietReset,
  )
}

///|
test "FabricCoordinator is_quiet_frame skips redundant present on zero-diff frames" {
  let driver = QuietTestDriver::new()
  let coord = @Fabric.FabricCoordinator::new(driver)
  let meter = @Fabric.WorkMeter::new()
  coord.set_work_meter(Some(meter))
  let cursor = meter.cursor()

  let present_if_needed = fn() {
    if coord.should_present_frame() {
      driver.presents += 1
    }
  }

  // Frame 1: create node + layout + prop patch -> NOT quiet -> presents once.
  coord.create_node(2, View)
  coord.insert_node(1, 2)
  let rect = @Fabric.Rect::new(x=0.0, y=0.0, w=200.0, h=40.0)
  coord.set_layout_frame(2, rect)
  let s1 = coord.step_display_frame(16.0)
  assert_false(coord.is_quiet_frame())
  assert_true(coord.should_present_frame())
  assert_true(s1.is_quiet_frame())
  present_if_needed()
  assert_eq(driver.presents, 1)
  assert_eq(driver.layouts, 1)

  // Frames 2..11: identical layout triple + empty ViewPropsPatch -> quiet frame, 0 redundant presents!
  for i in 2..<12 {
    let empty_patch = @Fabric.ViewPropsPatch::empty()
    assert_true(empty_patch.is_quiet_frame())
    coord.set_layout_frame(2, rect)
    coord.patch_props(2, empty_patch)
    let si = coord.step_display_frame(i.to_double() * 16.0)
    assert_true(si.is_quiet_frame())
    assert_true(coord.is_quiet_frame())
    assert_false(coord.should_present_frame())
    present_if_needed()
  }
  assert_eq(driver.presents, 1)
  assert_eq(driver.layouts, 1)
  assert_eq(cursor.take(meter).quiet_frames, 10L)

  // Frame 12: visual-only patch -> NOT quiet -> presents again.
  let blue : @Fabric.ColorRGBA = { r: 0.1, g: 0.4, b: 0.9, a: 1.0, }
  let vis_patch = { ..@Fabric.ViewPropsPatch::empty(), background: Some(blue), }
  assert_false(vis_patch.is_quiet_frame())
  coord.patch_props(2, vis_patch)
  ignore(coord.step_display_frame(200.0))
  assert_false(coord.is_quiet_frame())
  present_if_needed()
  assert_eq(driver.presents, 2)
  assert_eq(driver.patches, 11)
}
