///|
/// Phase 2 dogfooding simulation (`native+js`): 60-frame virtualized feed/table
/// exercising `WorkMeter`, `WorkCursor`, `VirtualListState`, `ListFlipTracker`,
/// `@FabricStyle.StyleEngine`, and `FabricCoordinator::should_present_frame` across:
/// - 20 idle quiet frames
/// - 20 visual-only hover/theme frames
/// - 10 offscreen prepend/append frames during active FLIP
/// - 10 visible scroll/mutation frames.

///|
priv struct FeedSimDriver {
  mut patches : Int32
  mut layouts : Int32
  mut presents : Int32
}

///|
fn FeedSimDriver::new() -> FeedSimDriver {
  { patches: 0, layouts: 0, presents: 0, }
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn platform_kind(_self) {
  @Fabric.PlatformKind::MacOS
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn create_node(
  _self,
  _id,
  _kind,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn mount_node(
  _self,
  _p,
  _c,
  _b,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn unmount_node(
  _self,
  _id,
  _d,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn patch_node_props(
  self,
  _id,
  _p,
) {
  self.patches += 1
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn apply_layout_and_transform(
  self,
  _id,
  _f,
  _t,
  _o,
) {
  self.layouts += 1
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn measure_text(
  _self,
  _t,
  _fs,
  _fw,
  _mw,
) {
  (40.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn viewport_metrics(_self) {
  (1280.0, 800.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn set_scroll_state(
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
impl @Fabric.ToolkitDriver for FeedSimDriver with fn apply_nav_layer(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn present_overlay(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn configure_input_and_focus(
  _self,
  _f,
  _s,
  _k,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn sync_ax_node(
  _self,
  _id,
  _p,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FeedSimDriver with fn request_display_frame(
  _self,
  _active,
  _now,
) {
  ()
}

///|
test "dogfood: 60-frame virtualized feed simulation with WorkMeter, QuietDelta FLIP preservation, and quiet-frame present skip" {
  let sim_clock_ns = Ref(0L)
  let meter = @Fabric.WorkMeter::new(clock=() => sim_clock_ns.val)
  let driver = FeedSimDriver::new()
  let coord = @Fabric.FabricCoordinator::new(driver)
  coord.set_work_meter(Some(meter))

  let vlist = @Fabric.VirtualListState::new(
    100,
    count=1000,
    estimated_size=40.0,
  )
  coord.create_node(100, Scroll)
  coord.insert_node(1, 100)
  let mut keys : Array[String] = Array(capacity=1000)
  for i in 0..<1000 {
    keys.push("feed-" + i.to_string())
  }
  for slot in 0..<10 {
    let cid = 2 + slot
    coord.create_node(cid, View)
    coord.insert_node(100, cid)
    coord.set_layout_frame(
      cid,
      @Fabric.Rect::new(x=0.0, y=slot.to_double() * 40.0, w=640.0, h=40.0),
    )
  }

  let engine = @FabricStyle.StyleEngine::new()
  let res_base = engine.resolve(
    class_str="px-4 py-2 bg-white text-gray-900 rounded-md",
  )
  let (vp_base, _) = @FabricStyle.diff_visuals(None, res_base.visuals)
  let (props_base, _) = @Fabric.visual_patch_to_view_props(
    None,
    res_base.visuals,
    vp_base,
  )
  let res_hover = engine.resolve(
    class_str="px-4 py-2 bg-blue-500 text-white rounded-md",
  )
  let (vp_hover, _) = @FabricStyle.diff_visuals(
    Some(res_base.visuals),
    res_hover.visuals,
  )
  let (raw_hover, _) = @Fabric.visual_patch_to_view_props(
    Some(res_base.visuals),
    res_hover.visuals,
    vp_hover,
  )
  let (vp_unhover, _) = @FabricStyle.diff_visuals(
    Some(res_hover.visuals),
    res_base.visuals,
  )
  let (raw_unhover, _) = @Fabric.visual_patch_to_view_props(
    Some(res_hover.visuals),
    res_base.visuals,
    vp_unhover,
  )
  ignore(coord.step_display_frame(0.0))

  // Viewport scrolled to index [400..410) (y = 16000.0, h = 400.0).
  let mut scroll_y = 16000.0
  let mut vis_start = 400
  let mut vis_end = 410
  let tracker = @Fabric.ListFlipTracker::new(
    keys=keys[:],
    showing=keys[vis_start:vis_end],
  )
  tracker.begin_flips(10)

  let cursor = meter.cursor()
  let mut presents_skipped = 0
  let mut flip_resets_saved = 0
  let mut frame_idx = 0

  // Phase A (20 frames): idle quiet frames -> 0 layout, 0 repaint, 20 skipped presents.
  for _ in 0..<20 {
    frame_idx += 1
    sim_clock_ns.val += 16000L
    meter.with_seg(() => {
      for slot in 0..<10 {
        coord.set_layout_frame(
          2 + slot,
          @Fabric.Rect::new(x=0.0, y=slot.to_double() * 40.0, w=640.0, h=40.0),
        )
      }
      let (d_quiet, changed) = props_base.diff_from(props_base)
      assert_false(changed)
      assert_true(d_quiet.is_quiet_frame())
      ignore(tracker.reconcile_keys(keys[:], keys[vis_start:vis_end]))
      let summary = coord.step_display_frame(frame_idx.to_double() * 16.0)
      assert_true(summary.is_quiet_frame())
      assert_true(coord.is_quiet_frame())
      if coord.should_present_frame() {
        driver.presents += 1
      } else {
        presents_skipped += 1
      }
    })
  }

  // Phase B (20 frames): visual-only hover/theme frames -> 0 layout, 20 visual-only repaints.
  let mut hovered = false
  let mut prev_props = props_base
  for _ in 0..<20 {
    frame_idx += 1
    sim_clock_ns.val += 16000L
    meter.with_seg(() => {
      hovered = !hovered
      let next_raw = if hovered { raw_hover } else { raw_unhover }
      let (delta_vis, changed_vis) = next_raw.diff_from(prev_props)
      prev_props = next_raw
      assert_true(changed_vis)
      assert_true(delta_vis.is_visual_only())
      coord.patch_props(2, delta_vis)
      meter.record_patch_frame(delta_vis)
      ignore(coord.step_display_frame(frame_idx.to_double() * 16.0))
      assert_false(coord.is_quiet_frame())
      if coord.should_present_frame() {
        driver.presents += 1
      } else {
        presents_skipped += 1
      }
    })
  }

  // Phase C (10 frames): offscreen prepend/append during active FLIP -> QuietDelta (0 FLIP resets).
  let mut pre_seq = 0
  let mut post_seq = 0
  for step in 0..<10 {
    frame_idx += 1
    sim_clock_ns.val += 16000L
    meter.with_seg(() => {
      let before_span = vlist.visible_window(scroll_y, 400.0).to_visible_span()
      let next_keys : Array[String] = Array(capacity=keys.length() + 25)
      if step % 2 == 0 {
        for _ in 0..<25 {
          next_keys.push("pre-" + pre_seq.to_string())
          pre_seq += 1
        }
        next_keys.append(keys)
        scroll_y += 25.0 * 40.0
        vis_start += 25
        vis_end += 25
      } else {
        next_keys.append(keys)
        for _ in 0..<25 {
          next_keys.push("post-" + post_seq.to_string())
          post_seq += 1
        }
      }
      vlist.set_count(next_keys.length())
      let kind = vlist.classify_flip_quiet(
        keys[:],
        next_keys[:],
        before_span,
        scroll_y,
        400.0,
      )
      assert_eq(kind, @Fabric.FlipQuietKind::QuietDelta)
      let tracked_kind = tracker.reconcile_keys(
        next_keys[:],
        next_keys[vis_start:vis_end],
      )
      assert_eq(tracked_kind, @Fabric.FlipQuietKind::QuietDelta)
      assert_eq(tracker.active_flips(), 10)
      flip_resets_saved += 1
      keys = next_keys
      meter.bump(@Fabric.WorkCounter::ListReconciles)
      meter.bump(@Fabric.WorkCounter::RepaintFrames)
      coord.patch_props(100, {
        ..@Fabric.ViewPropsPatch::empty(),
        native_value: Some(scroll_y / vlist.content_len()),
      })
      ignore(coord.step_display_frame(frame_idx.to_double() * 16.0))
      if coord.should_present_frame() {
        driver.presents += 1
      } else {
        presents_skipped += 1
      }
    })
  }
  assert_eq(driver.layouts, 10)

  // Phase D (10 frames): visible scroll/mutation frames -> layout passes + visible FLIP reset.
  for step in 0..<10 {
    frame_idx += 1
    sim_clock_ns.val += 16000L
    meter.with_seg(() => {
      let next_keys = keys.copy()
      if step == 0 {
        // Mutate visible boundary row to verify QuietReset triggers cleanly.
        next_keys[vis_start] = "visible-edited-" + step.to_string()
      } else {
        scroll_y += 40.0
        vis_start += 1
        vis_end += 1
      }
      let tracked_kind = tracker.reconcile_keys(
        next_keys[:],
        next_keys[vis_start:vis_end],
      )
      if step == 0 {
        assert_eq(tracked_kind, @Fabric.FlipQuietKind::QuietReset)
      }
      keys = next_keys
      ignore(vlist.set_item_size(vis_start, 44.0 + step.to_double()))
      for slot in 0..<10 {
        coord.set_layout_frame(
          2 + slot,
          @Fabric.Rect::new(
            x=0.0,
            y=slot.to_double() * 44.0 + step.to_double(),
            w=640.0,
            h=44.0,
          ),
        )
      }
      meter.bump(@Fabric.WorkCounter::ListReconciles)
      meter.record_layout_frame(rebuilt=true, repainted=true)
      ignore(coord.step_display_frame(frame_idx.to_double() * 16.0))
      if coord.should_present_frame() {
        driver.presents += 1
      } else {
        presents_skipped += 1
      }
    })
  }

  let delta = cursor.take(meter)
  assert_eq(frame_idx, 60)
  assert_eq(delta.layout_passes, 10L)
  assert_eq(delta.quiet_frames, 20L)
  assert_eq(delta.visual_only_frames, 20L)
  assert_eq(delta.repaint_frames, 40L)
  assert_eq(delta.rebuild_frames, 10L)
  assert_eq(delta.list_reconciles, 20L)
  assert_eq(delta.segs, 60L)
  assert_eq(delta.reentered, 0L)
  assert_eq(presents_skipped, 20)
  assert_eq(flip_resets_saved, 10)
  assert_eq(tracker.reset_count(), 1)
  assert_eq(driver.presents, 40)
  assert_eq(driver.patches, 30)
  assert_eq(driver.layouts, 110)

  println(
    "feed_dogfood_60f: LayoutPasses=" +
    delta.layout_passes.to_string() +
    " QuietFrames=" +
    delta.quiet_frames.to_string() +
    " VisualOnlyFrames=" +
    delta.visual_only_frames.to_string() +
    " RepaintFrames=" +
    delta.repaint_frames.to_string() +
    " RebuildFrames=" +
    delta.rebuild_frames.to_string() +
    " ListReconciles=" +
    delta.list_reconciles.to_string() +
    " presents_skipped=" +
    presents_skipped.to_string() +
    " flip_resets_saved=" +
    flip_resets_saved.to_string(),
  )
}
