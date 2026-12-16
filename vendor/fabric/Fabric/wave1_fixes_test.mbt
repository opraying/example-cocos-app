///|
/// Regression tests for Wave 1 `opraying/fabric@0.5.20` fixes:
/// - `B-P0-05`: ScrollDragMove single-frame coalescing, OS timestamp delivery,
///   and causal-order `PointerMove` / `ScrollDragMove` coalescing.
/// - `B-P0-06`: `FabricCoordinator::detach_node_state` cleanup of `nav.node_frames`
///   and `hovered_node` while preserving deferred `nav.leaving` animations.
/// - RN-Loom `FramePacer::reset_frame_clock()` + `>10_000.0ms` sleep-spike drop.
/// - RN-Loom `FrameProfiler` `other_us` wall-residual & exclusive nested phases.

///|
priv struct Wave1Driver {
  layouts : Array[(Int32, @Fabric.Rect, @Fabric.Transform2D, Double)]
  unmounted : Array[(Int32, Bool)]
  recycled : Array[(Int32, @Fabric.ViewKind)]
}

///|
fn Wave1Driver::new() -> Wave1Driver {
  { layouts: [], unmounted: [], recycled: [], }
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn platform_kind(_self) {
  @Fabric.PlatformKind::MacOS
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn create_node(
  _self,
  _id,
  _kind,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn mount_node(_self, _p, _c, _b) {
  ()
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn unmount_node(
  self,
  id,
  destroy,
) {
  self.unmounted.push((id, destroy))
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn recycle_node(self, id, kind) {
  self.recycled.push((id, kind))
  true
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn patch_node_props(
  _self,
  _id,
  _p,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn apply_layout_and_transform(
  self,
  id,
  frame,
  tr,
  opacity,
) {
  self.layouts.push((id, frame, tr, opacity))
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn measure_text(
  _self,
  _t,
  _fs,
  _fw,
  _mw,
) {
  (40.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn viewport_metrics(_self) {
  (800.0, 600.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn set_scroll_state(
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
impl @Fabric.ToolkitDriver for Wave1Driver with fn apply_nav_layer(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn present_overlay(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn configure_input_and_focus(
  _self,
  _f,
  _s,
  _k,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn sync_ax_node(_self, _id, _p) {
  ()
}

///|
impl @Fabric.ToolkitDriver for Wave1Driver with fn request_display_frame(
  _self,
  _active,
  _now,
) {
  ()
}

///|
test "B-P0-05: two 120Hz ScrollDragMoves batched in 1 frame produce vy ~= 1.0 px/ms (not 8.333)" {
  let drv = Wave1Driver::new()
  let coord = @Fabric.FabricCoordinator::new(drv)
  let sid = 10
  coord.create_node(sid, @Fabric.ViewKind::Scroll)
  coord.insert_node(1, sid)
  coord.register_scroll(
    @Fabric.ScrollViewState::new(
      sid,
      content_w=400.0,
      content_h=2000.0,
      viewport_w=400.0,
      viewport_h=400.0,
    ),
  )

  // Frame 0 (t = 0.0ms): begin drag
  coord.push_input(@Fabric.HostInputEvent::ScrollDragBegin(scroll_id=sid))
  ignore(coord.step_display_frame(0.0))

  // Frame 1 (t = 16.667ms): two 120Hz dy = 8.333 ScrollDragMove events batched in one frame
  coord.push_input(
    @Fabric.HostInputEvent::ScrollDragMove(scroll_id=sid, dx=0.0, dy=8.333),
  )
  coord.push_input(
    @Fabric.HostInputEvent::ScrollDragMove(scroll_id=sid, dx=0.0, dy=8.333),
  )
  ignore(coord.step_display_frame(16.667))

  match coord.scrolls.scrolls.get(sid) {
    Some(s) => {
      assert_true((s.y - 16.666).abs() < 0.01)
      match s.phase {
        Drag(vy~, ..) => assert_true((vy - 1.0).abs() < 0.01)
        _ => fail("expected Drag phase")
      }
    }
    None => fail("expected scroll state")
  }

  // Timestamp-carrying ScrollDragMoveAt: distinct 120Hz samples keep exact per-sample dt,
  // while duplicate-timestamp samples coalesce without dt=1.0ms inflation.
  let sid2 = 11
  coord.create_node(sid2, @Fabric.ViewKind::Scroll)
  coord.insert_node(1, sid2)
  coord.register_scroll(
    @Fabric.ScrollViewState::new(
      sid2,
      content_w=400.0,
      content_h=2000.0,
      viewport_w=400.0,
      viewport_h=400.0,
    ),
  )
  coord.push_input(
    @Fabric.HostInputEvent::ScrollDragBeginAt(scroll_id=sid2, timestamp_ms=0.0),
  )
  coord.push_scroll_drag_move_at(sid2, 0.0, 8.333, 8.333)
  coord.push_scroll_drag_move_at(sid2, 0.0, 8.333, 16.667)
  ignore(coord.step_display_frame(16.667))
  match coord.scrolls.scrolls.get(sid2) {
    Some(s) => {
      assert_true((s.y - 16.666).abs() < 0.01)
      match s.phase {
        Drag(vy~, ..) => assert_true((vy - 1.0).abs() < 0.01)
        _ => fail("expected Drag phase on timestamped scroll")
      }
    }
    None => fail("expected scroll state for sid2")
  }

  // Same-timestamp ScrollDragMoveAt pair coalesces cleanly instead of dt=1.0ms inflation
  coord.push_scroll_drag_move_at(sid2, 0.0, 8.333, 33.334)
  coord.push_scroll_drag_move_at(sid2, 0.0, 8.333, 33.334)
  ignore(coord.step_display_frame(33.334))
  match coord.scrolls.scrolls.get(sid2) {
    Some(s) =>
      match s.phase {
        Drag(vy~, ..) => assert_true((vy - 1.0).abs() < 0.01)
        _ => fail("expected Drag phase after coalesced same-ts moves")
      }
    None => fail("expected scroll state for sid2")
  }
}

///|
test "B-P0-05: coalesce_host_inputs preserves causal order (A1, B1, A2 separate; A1, A2 merged)" {
  // Consecutive same-target PointerMoves coalesce to latest coordinates
  let pm_merged = @Fabric.coalesce_host_inputs([
    @Fabric.HostInputEvent::PointerMove(x=1.0, y=2.0, hit_id=5),
    @Fabric.HostInputEvent::PointerMove(x=10.0, y=20.0, hit_id=5),
  ])
  assert_eq(pm_merged, [
    @Fabric.HostInputEvent::PointerMove(x=10.0, y=20.0, hit_id=5),
  ])

  // Causal barrier on same target (A1, B1, A2) MUST stay separate
  let pm_causal = @Fabric.coalesce_host_inputs([
    @Fabric.HostInputEvent::PointerMove(x=1.0, y=2.0, hit_id=5),
    @Fabric.HostInputEvent::PointerDown(x=1.0, y=2.0, hit_id=5),
    @Fabric.HostInputEvent::PointerMove(x=10.0, y=20.0, hit_id=5),
  ])
  assert_eq(pm_causal.length(), 3)

  // Intervening PointerMove on another target MUST stay separate so hovered_node ends on target 5
  let pm_cross = @Fabric.coalesce_host_inputs([
    @Fabric.HostInputEvent::PointerMove(x=1.0, y=2.0, hit_id=5),
    @Fabric.HostInputEvent::PointerMove(x=3.0, y=4.0, hit_id=6),
    @Fabric.HostInputEvent::PointerMove(x=10.0, y=20.0, hit_id=5),
  ])
  assert_eq(pm_cross.length(), 3)

  // ScrollDragMove with intervening ScrollDragEnd on same target stays separate
  let drag_causal = @Fabric.coalesce_host_inputs([
    @Fabric.HostInputEvent::ScrollDragMove(scroll_id=10, dx=0.0, dy=5.0),
    @Fabric.HostInputEvent::ScrollDragEnd(scroll_id=10, vx=None, vy=None),
    @Fabric.HostInputEvent::ScrollDragMove(scroll_id=10, dx=0.0, dy=7.0),
  ])
  assert_eq(drag_causal.length(), 3)

  // ScrollDragMove across unrelated target coalesces cleanly
  let drag_unrelated = @Fabric.coalesce_host_inputs([
    @Fabric.HostInputEvent::ScrollDragMove(scroll_id=10, dx=1.0, dy=5.0),
    @Fabric.HostInputEvent::PointerMove(x=0.0, y=0.0, hit_id=99),
    @Fabric.HostInputEvent::ScrollDragMove(scroll_id=10, dx=2.0, dy=6.0),
  ])
  assert_eq(drag_unrelated, [
    @Fabric.HostInputEvent::ScrollDragMove(scroll_id=10, dx=3.0, dy=11.0),
    @Fabric.HostInputEvent::PointerMove(x=0.0, y=0.0, hit_id=99),
  ])
}

///|
test "B-P0-06: detach_node_state cleans nav.node_frames, hovered_node, scroll_styles while preserving nav.leaving" {
  let drv = Wave1Driver::new()
  let coord = @Fabric.FabricCoordinator::new(drv)
  let id = 42
  let frame = @Fabric.Rect::new(x=12.0, y=34.0, w=120.0, h=48.0)

  coord.create_node(id, @Fabric.ViewKind::Scroll)
  coord.insert_node(1, id)
  coord.set_layout_frame(id, frame)
  coord.patch_props(id, {
    ..@Fabric.ViewPropsPatch::empty(),
    scroll: Some({ ..@Fabric.ScrollStyleSpec::default(), overscroll: Contain, }),
    touch_action: Some(@Fabric.TouchActionSpec::manipulation()),
  })
  coord.push_input(
    @Fabric.HostInputEvent::PointerMove(x=20.0, y=40.0, hit_id=id),
  )
  coord.flush_pending_inputs(0.0)

  assert_true(coord.nav.node_frames.contains(id))
  assert_eq(coord.hovered_node, id)
  assert_true(coord.scrolls.scroll_style(id) is Some(_))
  assert_true(coord.scrolls.touch_action(id) is Some(_))

  // Delete with animate_leave=true: cleans node_frames, hovered_node, scroll_styles/touch_actions,
  // while preserving nav.leaving for deferred unmount!
  coord.delete_node(id, animate_leave=true)
  assert_false(coord.nav.node_frames.contains(id))
  assert_eq(coord.hovered_node, 0)
  assert_eq(coord.scrolls.scroll_style(id), None)
  assert_eq(coord.scrolls.touch_action(id), None)
  assert_true(coord.nav.wants_frames())
  assert_eq(drv.unmounted.length(), 0)

  // Mid-leave frame animates using the captured frame (NOT Rect::zero())
  drv.layouts.clear()
  let s1 = coord.step_display_frame(50.0)
  assert_true(s1.nav_active)
  assert_eq(drv.unmounted.length(), 0)
  assert_true(drv.layouts.length() >= 1)
  assert_eq(drv.layouts[0].0, id)
  assert_eq(drv.layouts[0].1, frame)
  assert_false(coord.nav.node_frames.contains(id))

  // Final leave frame completes and unmounts with destroy=true
  let s2 = coord.step_display_frame(50.0 + @Fabric.NAV_LEAVE_MS)
  assert_false(s2.nav_active)
  assert_false(coord.nav.wants_frames())
  assert_eq(drv.unmounted, [(id, true)])

  // Unrelated hovered_node is NOT disturbed when another node is deleted,
  // and recycle_node also cleans node_frames + matching hovered_node.
  let keep_hover = 99
  let rec_id = 44
  coord.create_node(keep_hover, @Fabric.ViewKind::View)
  coord.insert_node(1, keep_hover)
  coord.create_node(rec_id, @Fabric.ViewKind::View)
  coord.insert_node(1, rec_id)
  coord.set_layout_frame(rec_id, frame)
  coord.push_input(
    @Fabric.HostInputEvent::PointerMove(x=1.0, y=1.0, hit_id=keep_hover),
  )
  coord.flush_pending_inputs(300.0)
  assert_eq(coord.hovered_node, keep_hover)
  assert_true(coord.recycle_node(rec_id))
  assert_false(coord.nav.node_frames.contains(rec_id))
  assert_eq(coord.hovered_node, keep_hover)
}

///|
test "RN-Loom FramePacer: reset_frame_clock and >10_000.0ms sleep-spike drop" {
  let pacer = @Fabric.FramePacer::new()
  let mut t = 0.0
  for _ in 0..<8 {
    let d = pacer.record_frame(t, 4.0)
    assert_eq(d.divisor, 1)
    t += 8.33
  }
  let pred_before = pacer.predicted_ms()

  // 1. Frame work spike > 10_000.0ms (e.g. debugger pause inside frame) is dropped cleanly
  let spike1 = pacer.record_frame(t + 8.33, 15000.0)
  t += 8.33
  assert_eq(spike1.divisor, 1)
  assert_eq(pacer.dropped_spike_count(), 1)
  assert_eq(pacer.late_count(), 0)
  assert_eq(pacer.demote_count(), 0)
  assert_eq(pacer.predicted_ms(), pred_before)

  // 2. Inter-frame wall-clock jump > 10_000.0ms without reset_frame_clock is also dropped
  t += 25000.0
  let spike2 = pacer.record_frame(t, 20.0)
  assert_eq(spike2.divisor, 1)
  assert_eq(pacer.dropped_spike_count(), 2)
  assert_eq(pacer.late_count(), 0)
  assert_eq(pacer.demote_count(), 0)
  assert_eq(pacer.predicted_ms(), pred_before)

  // 3. Normal frame resumes immediately after re-anchoring
  t += 8.33
  ignore(pacer.record_frame(t, 10.5))
  t += 8.33
  ignore(pacer.record_frame(t, 10.5))
  assert_eq(pacer.divisor(), 1)

  // 4. reset_frame_clock() clears consecutive_over and re-anchors wall clock across a 60s sleep
  pacer.reset_frame_clock()
  t += 60000.0
  let after_resume = pacer.record_frame(t, 10.5)
  assert_eq(after_resume.divisor, 1)
  assert_eq(pacer.demote_count(), 0)
  // Explicit reset_frame_clock() prevents the 60s gap from counting as an unexpected spike
  assert_eq(pacer.dropped_spike_count(), 2)

  pacer.reset()
  assert_eq(pacer.dropped_spike_count(), 0)
}

///|
test "RN-Loom FrameProfiler: exclusive nested phases and other_us wall-residual accounting" {
  let prof = @Fabric.FrameProfiler::new(capacity=3)

  // Frame 1: total wall = 1000us; nested Input -> Reconcile -> Style + Commit = 750us; other_us = 250us
  prof.begin_frame(1000L)
  // 50us unattributed before Input
  prof.begin_phase(@Fabric.FramePhase::Input, 1050L)
  // 100us Input before nested Reconcile pauses Input
  prof.begin_phase(@Fabric.FramePhase::Reconcile, 1150L)
  // 200us Reconcile before nested Style pauses Reconcile
  prof.begin_phase(@Fabric.FramePhase::Style, 1350L)
  prof.end_phase(1500L) // +150us Style, resumes Reconcile
  prof.end_phase(1550L) // +50us Reconcile (total 250us), resumes Input
  prof.end_phase(1600L) // +50us Input (total 150us)
  // 100us unattributed gap
  let mut clock = 1700L
  let res = prof.with_phase(@Fabric.FramePhase::Commit, () => clock, () => {
    clock = 1900L
    42
  })
  assert_eq(res, 42)
  // 100us unattributed tail -> total wall = 1000us
  let s1 = prof.end_frame(2000L, layout_skipped=true, nodes_patched=5)

  assert_eq(s1.input_us, 150L)
  assert_eq(s1.reconcile_us, 250L)
  assert_eq(s1.style_us, 150L)
  assert_eq(s1.layout_us, 0L)
  assert_eq(s1.commit_us, 200L)
  assert_eq(s1.accounted_us(), 750L)
  assert_eq(s1.total_us, 1000L)
  assert_eq(s1.other_us(), 250L)
  assert_eq(prof.other_us_at(0), Some(250L))
  assert_eq(prof.avg_other_us(), 250.0)
  assert_eq(prof.max_other_us(), 250L)
  assert_eq(prof.summary().avg_other_us(), 250.0)

  // Manual sample where sum(stages) > total_us clamps other_us() cleanly to 0
  let over = @Fabric.FrameSample::new(
    input_us=100L,
    layout_us=100L,
    total_us=150L,
  )
  assert_eq(over.other_us(), 0L)
  prof.record_sample(over)

  // Frame 3: 500us wall, 100us layout -> 400us other_us
  prof.record(layout_us=100L, total_us=500L)
  assert_eq(prof.other_us_at(1), Some(0L))
  assert_eq(prof.other_us_at(2), Some(400L))
  assert_eq(prof.max_other_us(), 400L)
  assert_true(
    (prof.avg_other_us() - (250.0 + 0.0 + 400.0) / 3.0).abs() < 1.0e-6,
  )
}
