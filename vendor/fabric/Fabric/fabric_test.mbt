///|
test "visual_patch_to_view_props emits reset-safe clears when classes are removed" {
  let engine = @FabricStyle.StyleEngine::new()
  let r1 = engine.resolve(
    class_str="bg-blue-500 border border-red-500 rounded-lg shadow-md cursor-pointer",
  )
  let (p1, c1) = @FabricStyle.diff_visuals(None, r1.visuals)
  assert_true(c1)
  let (vp1, vc1) = @Fabric.visual_patch_to_view_props(None, r1.visuals, p1)
  assert_true(vc1)
  assert_true(vp1.background is Some(_))
  assert_true(vp1.border_widths is Some(_))
  assert_true(vp1.shadow is Some(_))
  assert_eq(vp1.cursor, Some(2))

  let r2 = engine.resolve(class_str="")
  let (p2, c2) = @FabricStyle.diff_visuals(Some(r1.visuals), r2.visuals)
  assert_true(c2)
  let (vp2, vc2) = @Fabric.visual_patch_to_view_props(
    Some(r1.visuals),
    r2.visuals,
    p2,
  )
  assert_true(vc2)
  assert_eq(vp2.border_width, Some(0.0))
  assert_eq(vp2.corner_radius, Some(0.0))
  assert_eq(vp2.cursor, Some(0))
  assert_true(vp2.shadow is Some(_))
}

///|
priv struct StubDriver {
  mut frames_requested : Int32
  mut created : Int32
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn platform_kind(_self) {
  @Fabric.PlatformKind::MacOS
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn create_node(self, _id, _kind) {
  self.created += 1
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn mount_node(_self, _p, _c, _b) {
  ()
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn unmount_node(_self, _id, _d) {
  ()
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn patch_node_props(
  _self,
  _id,
  _p,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn apply_layout_and_transform(
  _self,
  _id,
  _f,
  _t,
  _o,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn measure_text(
  _self,
  _t,
  _fs,
  _fw,
  _mw,
) {
  (40.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn viewport_metrics(_self) {
  (800.0, 600.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn set_scroll_state(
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
impl @Fabric.ToolkitDriver for StubDriver with fn apply_nav_layer(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn present_overlay(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn configure_input_and_focus(
  _self,
  _f,
  _s,
  _k,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn sync_ax_node(_self, _id, _p) {
  ()
}

///|
impl @Fabric.ToolkitDriver for StubDriver with fn request_display_frame(
  self,
  _active,
  _now,
) {
  self.frames_requested += 1
}

///|
test "FabricCoordinator and HostRing alias drive ToolkitDriver cleanly" {
  let drv : StubDriver = { frames_requested: 0, created: 0, }
  let coord : @Fabric.HostRing[StubDriver] = @Fabric.FabricCoordinator::new(drv)
  coord.create_node(2, @Fabric.ViewKind::View)
  coord.insert_node(1, 2)
  let summary = coord.step_display_frame(16.0)
  assert_eq(drv.created, 1)
  assert_eq(drv.frames_requested, 1)
  assert_eq(summary.wants_next_frame, false)
}

///|
test "ViewPropsPatch::diff_from suppresses identical fields and forwards input/canvas" {
  let prev = {
    ..@Fabric.ViewPropsPatch::empty(),
    text: Some("hello"),
    font_size: Some(14.0),
    input_value: Some("abc"),
  }
  let same = {
    ..@Fabric.ViewPropsPatch::empty(),
    text: Some("hello"),
    font_size: Some(14.0),
  }
  let (d1, c1) = same.diff_from(prev)
  assert_eq(c1, false)
  assert_eq(d1.text, None)
  let next = {
    ..@Fabric.ViewPropsPatch::empty(),
    text: Some("world"),
    input_value: Some("abc"),
  }
  let (d2, c2) = next.diff_from(prev)
  assert_eq(c2, true)
  assert_eq(d2.text, Some("world"))
  assert_eq(d2.input_value, Some("abc"))
}

///|
test "HoverTracker emits innermost-leave then outermost-enter and inv_transform_local_pt works" {
  let ht = @Fabric.HoverTracker::new()
  let ev1 = ht.move_over([2, 3, 4])
  assert_eq(ev1.length(), 3)
  assert_eq(ev1[0], { kind: @Fabric.HoverEventKind::MouseEnter, id: 2, })
  let ev2 = ht.move_over([2, 5])
  assert_eq(ev2.length(), 3)
  assert_eq(ev2[0], { kind: @Fabric.HoverEventKind::MouseLeave, id: 4, })
  assert_eq(ev2[1], { kind: @Fabric.HoverEventKind::MouseLeave, id: 3, })
  assert_eq(ev2[2], { kind: @Fabric.HoverEventKind::MouseEnter, id: 5, })
  let frame = @Fabric.Rect::new(x=0.0, y=0.0, w=100.0, h=40.0)
  let tr : @Fabric.Transform2D = {
    tx: 10.0,
    ty: 5.0,
    sx: 2.0,
    sy: 2.0,
    rotate_deg: 0.0,
  }
  let pt = @Fabric.inv_transform_local_pt(60.0, 25.0, frame, tr)
  assert_eq(pt, Some((50.0, 20.0)))
}

///|
test "Typography estimator, AsyncTextPrewarmQueue, LayoutTreeAuditReport, and AxRole ordinal" {
  let (w, h) = @Fabric.estimate_text_box("Hello 世界", 14.0, 400, 0.0, 0.0, 0)
  assert_true(w > 50.0 && h > 14.0)
  let q = @Fabric.AsyncTextPrewarmQueue::new(
    policy=@Fabric.TextPrewarmPolicy::new(sync_batch_cap=1),
  )
  let split = q.split_sync_and_async([
    @Fabric.TextMeasureRequest::new("a", "first", priority=1),
    @Fabric.TextMeasureRequest::new("b", "second", priority=10),
  ])
  assert_eq(split.sync_items.length(), 1)
  assert_eq(split.sync_items[0].key, "b")
  assert_eq(split.queued_count, 1)
  let rep : @Fabric.LayoutTreeAuditReport = {
    total_nodes: 5,
    scrollport_crush_count: 0,
    collapsed_box_count: 0,
    text_clip_count: 0,
    sibling_overlap_count: 0,
    native_drift_count: 0,
    issues: [],
  }
  assert_eq(rep.has_issues(), false)
  assert_true(rep.to_json_string().contains("\"issue_count\":0"))
  assert_eq(@Fabric.AxRole::from_holt_ordinal(1), @Fabric.AxRole::AxButton)
  assert_eq(@Fabric.AxRole::from_holt_ordinal(44), @Fabric.AxRole::AxDialog)
  assert_eq(@Fabric.AxRole::from_holt_ordinal(46), @Fabric.AxRole::AxTooltip)
}
