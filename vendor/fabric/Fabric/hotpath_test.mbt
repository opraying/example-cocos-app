///|
priv struct CountDriver {
  mut layouts : Int32
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn platform_kind(_self) {
  @Fabric.PlatformKind::MacOS
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn create_node(
  _self,
  _id,
  _kind,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn mount_node(_self, _p, _c, _b) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn unmount_node(_self, _id, _d) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn patch_node_props(
  _self,
  _id,
  _p,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn apply_layout_and_transform(
  self,
  _id,
  _f,
  _t,
  _o,
) {
  self.layouts += 1
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn measure_text(
  _self,
  _t,
  _fs,
  _fw,
  _mw,
) {
  (40.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn viewport_metrics(_self) {
  (800.0, 600.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn set_scroll_state(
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
impl @Fabric.ToolkitDriver for CountDriver with fn apply_nav_layer(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn present_overlay(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn configure_input_and_focus(
  _self,
  _f,
  _s,
  _k,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn sync_ax_node(_self, _id, _p) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CountDriver with fn request_display_frame(
  _self,
  _active,
  _now,
) {
  ()
}

///|
test "hot path: FrameCommitQueue keeps order, last-write-wins and re-entrancy across reused buffers" {
  let q = @Fabric.FrameCommitQueue::new()
  let log : Array[String] = []
  let scopes = Ref(0)
  let scope = fn(body : () -> Unit) {
    scopes.val += 1
    body()
  }
  assert_eq(q.drain_in_single_commit(scope), 0)
  assert_eq(scopes.val, 0)
  for frame = 0; frame < 3; frame = frame + 1 {
    q.enqueue(3, () => log.push("3a\{frame}"))
    q.enqueue(1, () => log.push("1a\{frame}"))
    q.enqueue(3, () => log.push("3b\{frame}"))
    q.enqueue(2, () => {
      log.push("2\{frame}")
      // Re-entrant enqueue lands in the next commit, not this one.
      q.enqueue(9, () => log.push("late\{frame}"))
    })
    assert_eq(q.pending_len(), 3)
    assert_eq(q.drain_in_single_commit(scope), 3)
    assert_eq(q.pending_len(), 1)
    assert_eq(q.drain_in_single_commit(scope), 1)
  }
  assert_eq(log, [
    "3b0", "1a0", "20", "late0", "3b1", "1a1", "21", "late1", "3b2", "1a2", "22",
    "late2",
  ])
  assert_eq(scopes.val, 6)
  assert_eq(q.total_commits(), 6)
  assert_eq(q.total_actions(), 12)
  q.enqueue(5, () => log.push("dropped"))
  q.clear()
  assert_eq(q.pending_len(), 0)
  assert_eq(q.drain_in_single_commit(scope), 0)
  q.enqueue(5, () => log.push("after-clear"))
  assert_eq(q.drain_in_single_commit(scope), 1)
  assert_eq(log[log.length() - 1], "after-clear")
}

///|
test "hot path: set_layout_transform dedupes unchanged triples and re-emits after remount/reset" {
  let drv : CountDriver = { layouts: 0, }
  let coord = @Fabric.FabricCoordinator::new(drv)
  coord.create_node(2, @Fabric.ViewKind::View)
  coord.insert_node(1, 2)
  let f = @Fabric.Rect::new(x=0.0, y=0.0, w=100.0, h=50.0)
  let t = @Fabric.Transform2D::translate(4.0, 2.0)
  coord.set_layout_transform(2, f, t, 0.5)
  coord.set_layout_transform(2, f, t, 0.5)
  coord.set_layout_frame(2, f)
  assert_eq(drv.layouts, 1)
  // set_layout_frame keeps the stored transform/opacity.
  coord.set_layout_frame(2, @Fabric.Rect::new(x=0.0, y=0.0, w=100.0, h=60.0))
  assert_eq(drv.layouts, 2)
  coord.set_layout_transform(2, f, t, 0.5)
  coord.set_layout_transform(2, f, t, 0.75)
  coord.set_layout_transform(2, f, @Fabric.Transform2D::identity(), 0.75)
  assert_eq(drv.layouts, 5)
  // Remount drops the signature, so the same triple is emitted again.
  coord.remove_node(2)
  coord.insert_node(1, 2)
  coord.set_layout_transform(2, f, @Fabric.Transform2D::identity(), 0.75)
  assert_eq(drv.layouts, 6)
  coord.reset_for_reload()
  coord.set_layout_transform(2, f, @Fabric.Transform2D::identity(), 0.75)
  assert_eq(drv.layouts, 7)
  let s = coord.step_display_frame(16.0)
  assert_eq(s.emitted_events, 0)
  assert_eq(coord.take_guest_events().length(), 0)
}

///|
test "hot path: diff_from compares in place (NaN, arrays, always-forwarded fields)" {
  let nan = 0.0 / 0.0
  let prev = {
    ..@Fabric.ViewPropsPatch::empty(),
    font_size: Some(nan),
    letter_spacing: Some(1.5),
    text: Some("x"),
  }
  let next = {
    ..@Fabric.ViewPropsPatch::empty(),
    font_size: Some(nan),
    letter_spacing: Some(1.5),
    text: Some("x"),
    input_value: Some("typed"),
  }
  let (d, changed) = next.diff_from(prev)
  assert_true(changed)
  // NaN never equals itself, so it keeps being forwarded (as before).
  assert_true(d.font_size is Some(_))
  assert_eq(d.letter_spacing, None)
  assert_eq(d.text, None)
  assert_eq(d.input_value, Some("typed"))
  let (d2, c2) = prev.diff_from(prev)
  assert_true(c2)
  assert_eq(d2.letter_spacing, None)
  let clean = { ..@Fabric.ViewPropsPatch::empty(), letter_spacing: Some(1.5), }
  let (d3, c3) = clean.diff_from(clean)
  assert_false(c3)
  assert_true(d3.is_empty())
}

///|
test "bench: diff_from 55-field patch, unchanged" (b : @bench.T) {
  let p = {
    ..@Fabric.ViewPropsPatch::empty(),
    text: Some("hello"),
    font_size: Some(14.0),
    font_weight: Some(600),
    line_height: Some(20.0),
    background: Some(
      ({ r: 10.0, g: 20.0, b: 30.0, a: 255.0, } : @Fabric.ColorRGBA),
    ),
    corner_radius: Some(8.0),
    border_width: Some(1.0),
    hidden: Some(false),
    clips: Some(true),
    letter_spacing: Some(0.2),
    italic: Some(false),
    max_lines: Some(2),
  }
  b.bench(() => b.keep(p.diff_from(p)))
}

///|
test "bench: set_layout_transform x1000 unchanged + step_display_frame" (
  b : @bench.T,
) {
  let drv : CountDriver = { layouts: 0, }
  let coord = @Fabric.FabricCoordinator::new(drv)
  for id = 2; id < 1002; id = id + 1 {
    coord.create_node(id, @Fabric.ViewKind::View)
    coord.insert_node(1, id)
  }
  let t = @Fabric.Transform2D::identity()
  b.bench(() => {
    for id = 2; id < 1002; id = id + 1 {
      coord.set_layout_transform(
        id,
        @Fabric.Rect::new(x=0.0, y=id.to_double(), w=100.0, h=20.0),
        t,
        1.0,
      )
    }
    b.keep(coord.step_display_frame(16.0))
  })
}

///|
test "bench: FrameCommitQueue 256 keys x2 enqueue + drain" (b : @bench.T) {
  let q = @Fabric.FrameCommitQueue::new()
  let hits = Ref(0)
  let act = () => hits.val += 1
  let scope = fn(body : () -> Unit) { body() }
  b.bench(() => {
    for k = 0; k < 256; k = k + 1 {
      q.enqueue(k, act)
    }
    for k = 0; k < 256; k = k + 1 {
      q.enqueue(k, act)
    }
    b.keep(q.drain_in_single_commit(scope))
  })
}
