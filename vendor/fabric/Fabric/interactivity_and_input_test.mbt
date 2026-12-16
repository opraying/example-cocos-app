///|
/// End-to-end tests for `HostInputEvent::{ContextMenu, Pinch, Rotation, KeyUp}`,
/// `GESTURE_PHASE_*`, `flush_pending_inputs`, `cursor_css_name`, `is_focus_target`,
/// positive/negative `tab_index` focus order, and `ViewPropsPatch` projection for
/// `touch_action`, `pointer_events`, `cursor`, and `tab_index`.

///|
priv struct InputRecordDriver {
  patches : Array[(Int32, @Fabric.ViewPropsPatch)]
  scrolls : Array[(Int32, Double, Double)]
}

///|
fn InputRecordDriver::new() -> InputRecordDriver {
  { patches: [], scrolls: [], }
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn platform_kind(_self) {
  MacOS
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn create_node(
  _self,
  _id,
  _kind,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn mount_node(
  _self,
  _parent,
  _child,
  _before,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn unmount_node(
  _self,
  _id,
  _destroy,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn patch_node_props(
  self,
  id,
  patch,
) {
  self.patches.push((id, patch))
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn apply_layout_and_transform(
  _self,
  _id,
  _frame,
  _transform,
  _opacity,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn measure_text(
  _self,
  _text,
  _font_size,
  _font_weight,
  _max_width,
) {
  (40.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn viewport_metrics(_self) {
  (800.0, 600.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn set_scroll_state(
  self,
  id,
  ox,
  oy,
  _zoom,
  _cw,
  _ch,
  _alpha,
  _vis,
) {
  self.scrolls.push((id, ox, oy))
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn apply_nav_layer(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn present_overlay(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn configure_input_and_focus(
  _self,
  _focus_id,
  _scope,
  _km_count,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn sync_ax_node(
  _self,
  _id,
  _patch,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for InputRecordDriver with fn request_display_frame(
  _self,
  _active,
  _now_ms,
) {
  ()
}

///|
test "cursor_css_name and visual_patch_to_view_props cover codes 0..20 and resets" {
  assert_eq(@Fabric.cursor_css_name(0), "auto")
  assert_eq(@Fabric.cursor_css_name(1), "default")
  assert_eq(@Fabric.cursor_css_name(2), "pointer")
  assert_eq(@Fabric.cursor_css_name(3), "text")
  assert_eq(@Fabric.cursor_css_name(4), "not-allowed")
  assert_eq(@Fabric.cursor_css_name(5), "grab")
  assert_eq(@Fabric.cursor_css_name(6), "grabbing")
  assert_eq(@Fabric.cursor_css_name(7), "ew-resize")
  assert_eq(@Fabric.cursor_css_name(8), "ns-resize")
  assert_eq(@Fabric.cursor_css_name(9), "nesw-resize")
  assert_eq(@Fabric.cursor_css_name(10), "nwse-resize")
  assert_eq(@Fabric.cursor_css_name(11), "col-resize")
  assert_eq(@Fabric.cursor_css_name(12), "row-resize")
  assert_eq(@Fabric.cursor_css_name(13), "move")
  assert_eq(@Fabric.cursor_css_name(14), "crosshair")
  assert_eq(@Fabric.cursor_css_name(15), "wait")
  assert_eq(@Fabric.cursor_css_name(16), "progress")
  assert_eq(@Fabric.cursor_css_name(17), "zoom-in")
  assert_eq(@Fabric.cursor_css_name(18), "zoom-out")
  assert_eq(@Fabric.cursor_css_name(19), "none")
  assert_eq(@Fabric.cursor_css_name(20), "help")
  assert_eq(@Fabric.cursor_css_name(999), "auto")
  assert_eq(@Fabric.cursor_code_from_css("zoom-in"), Some(17))
  assert_eq(@Fabric.cursor_code_from_css("help"), Some(20))

  let engine = @FabricStyle.StyleEngine::new()
  let r_wait = engine.resolve(class_str="w-[40] cursor-wait")
  let (p1, _) = @FabricStyle.diff_visuals(None, r_wait.visuals)
  let (vp1, c1) = @Fabric.visual_patch_to_view_props(None, r_wait.visuals, p1)
  assert_true(c1)
  assert_eq(vp1.cursor, Some(15))

  let r_zoom = engine.resolve(class_str="w-[40] cursor-zoom-in")
  let (p2, _) = @FabricStyle.diff_visuals(Some(r_wait.visuals), r_zoom.visuals)
  let (vp2, _) = @Fabric.visual_patch_to_view_props(
    Some(r_wait.visuals),
    r_zoom.visuals,
    p2,
  )
  assert_eq(vp2.cursor, Some(17))

  let r_none = engine.resolve(class_str="w-[40] cursor-none")
  let (p3, _) = @FabricStyle.diff_visuals(Some(r_zoom.visuals), r_none.visuals)
  let (vp3, _) = @Fabric.visual_patch_to_view_props(
    Some(r_zoom.visuals),
    r_none.visuals,
    p3,
  )
  assert_eq(vp3.cursor, Some(19))

  let r_clear = engine.resolve(class_str="w-[40]")
  let (p4, _) = @FabricStyle.diff_visuals(Some(r_none.visuals), r_clear.visuals)
  let (vp4, _) = @Fabric.visual_patch_to_view_props(
    Some(r_none.visuals),
    r_clear.visuals,
    p4,
  )
  assert_eq(vp4.cursor, Some(0))
}

///|
test "touch_action, pointer_events, and tab_index project through ViewPropsPatch with reset safety" {
  let engine = @FabricStyle.StyleEngine::new()
  let r0 = engine.resolve(class_str="w-[80] h-[40]")
  let (p0, _) = @FabricStyle.diff_visuals(None, r0.visuals)
  let (vp0, _) = @Fabric.visual_patch_to_view_props(None, r0.visuals, p0)
  assert_eq(vp0.touch_action, None)
  assert_eq(vp0.pointer_events, None)
  assert_eq(vp0.focusable, None)

  let r1 = engine.resolve(
    class_str="touch-pan-y touch-pinch-zoom pointer-events-box-only tabindex-[2]",
  )
  let (p1, _) = @FabricStyle.diff_visuals(Some(r0.visuals), r1.visuals)
  let (vp1, c1) = @Fabric.visual_patch_to_view_props(
    Some(r0.visuals),
    r1.visuals,
    p1,
  )
  assert_true(c1)
  assert_eq(
    vp1.touch_action.map(fn(t) { t.to_css() }),
    Some("pan-y pinch-zoom"),
  )
  assert_eq(vp1.pointer_events, Some(@Fabric.PointerEventsMode::BoxOnly))
  assert_eq(vp1.focusable, Some(3))

  // Sparse diff suppresses identical touch_action.
  let (_, changed_same) = vp1.diff_from(vp1)
  assert_false(changed_same)

  // Clearing emits explicit resets.
  let (p2, _) = @FabricStyle.diff_visuals(Some(r1.visuals), r0.visuals)
  let (vp2, c2) = @Fabric.visual_patch_to_view_props(
    Some(r1.visuals),
    r0.visuals,
    p2,
  )
  assert_true(c2)
  assert_eq(vp2.touch_action, Some(@Fabric.TouchActionSpec::default()))
  assert_eq(vp2.pointer_events, Some(@Fabric.PointerEventsMode::Auto))
  assert_eq(vp2.focusable, Some(0))
}

///|
test "ElementDeliveryRouter is_focus_target, tabindex=-1 focusability, and positive tab_stops order" {
  let drv = InputRecordDriver::new()
  let coord = @Fabric.FabricCoordinator::new(drv)
  let zero = 10
  let skip = 11
  let two = 12
  let one = 13
  for id in [zero, skip, two, one] {
    coord.create_node(id, View)
    coord.insert_node(1, id)
  }
  coord.patch_props(zero, {
    ..@Fabric.ViewPropsPatch::empty(),
    focusable: Some(@Fabric.pack_focusable_patch(true, 0)),
  })
  coord.patch_props(skip, {
    ..@Fabric.ViewPropsPatch::empty(),
    focusable: Some(@Fabric.pack_focusable_patch(true, -1)),
  })
  coord.patch_props(two, {
    ..@Fabric.ViewPropsPatch::empty(),
    focusable: Some(@Fabric.pack_focusable_patch(true, 2)),
  })
  coord.patch_props(one, {
    ..@Fabric.ViewPropsPatch::empty(),
    focusable: Some(@Fabric.pack_focusable_patch(true, 1)),
  })

  // tabindex=-1 is a valid pointer/programmatic focus target, but excluded from Tab stops.
  assert_true(coord.elements.is_focus_target(skip))
  assert_true(coord.elements.is_focus_target(one))
  assert_false(coord.elements.is_focus_target(1))
  assert_false(coord.elements.is_focus_target(999))
  assert_eq(coord.elements.tab_stops(), [one, two, zero])
  assert_true(coord.elements.focus_node(skip, visible=false, drv))
  assert_eq(coord.elements.focused_id, skip)
}

///|
test "HostInputEvent gestures/ContextMenu/KeyUp, flush_pending_inputs, and touch_action scroll gating" {
  assert_false(@Fabric.gesture_phase_is_end(@Fabric.GESTURE_PHASE_BEGAN))
  assert_false(@Fabric.gesture_phase_is_end(@Fabric.GESTURE_PHASE_CHANGED))
  assert_true(@Fabric.gesture_phase_is_end(@Fabric.GESTURE_PHASE_ENDED))
  assert_true(@Fabric.gesture_phase_is_end(@Fabric.GESTURE_PHASE_CANCELLED))

  let drv = InputRecordDriver::new()
  let coord = @Fabric.FabricCoordinator::new(drv)
  let inp = 20
  coord.create_node(inp, Input)
  coord.insert_node(1, inp)
  coord.elements.register_control(inp, CtrlTextField)

  // Queue non-press / gesture / KeyUp events and synchronous TextEdit, then flush.
  coord.push_input(
    @Fabric.HostInputEvent::ContextMenu(x=10.0, y=10.0, hit_id=inp),
  )
  coord.push_input(
    @Fabric.HostInputEvent::Pinch(
      x=10.0,
      y=10.0,
      hit_id=inp,
      scale=1.5,
      phase=@Fabric.GESTURE_PHASE_CHANGED,
    ),
  )
  coord.push_input(
    @Fabric.HostInputEvent::Rotation(
      x=10.0,
      y=10.0,
      hit_id=inp,
      rotation=45.0,
      phase=@Fabric.GESTURE_PHASE_ENDED,
    ),
  )
  coord.push_input(
    @Fabric.HostInputEvent::KeyUp(
      stroke=@Fabric.Keystroke::new(@Fabric.KeyModifiers::none(), @Fabric.Tab),
    ),
  )
  coord.push_input(
    @Fabric.HostInputEvent::TextEdit(
      node_id=inp,
      text="hello",
      edit_count=1,
      composing=false,
    ),
  )
  coord.flush_pending_inputs(16.0)
  let evs = coord.take_guest_events()
  let mut saw_text = false
  for ev in evs {
    match ev {
      InputTextEvent(id~, text~, edit_count~) if id == inp &&
        text == "hello" &&
        edit_count == 1 => saw_text = true
      _ => ()
    }
  }
  assert_true(saw_text)

  // ScrollAndVirtualList enforces TouchActionSpec pan axes on drag_move.
  let sc = 30
  coord.create_node(sc, Scroll)
  coord.insert_node(1, sc)
  coord.register_scroll(
    @Fabric.ScrollViewState::new(sc, content_w=400.0, content_h=800.0),
  )
  coord.set_layout_frame(sc, @Fabric.Rect::new(w=200.0, h=200.0))
  coord.patch_props(sc, {
    ..@Fabric.ViewPropsPatch::empty(),
    touch_action: Some(@Fabric.TouchActionSpec::none()),
  })
  assert_eq(
    coord.scrolls.touch_action(sc),
    Some(@Fabric.TouchActionSpec::none()),
  )
  coord.scrolls.drag_begin(sc, 100.0)
  coord.scrolls.drag_move(sc, 0.0, 50.0, 116.0)
  assert_eq(coord.scrolls.scrolls.get(sc).unwrap().y, 0.0)

  // Clearing touch_action restores vertical dragging.
  coord.patch_props(sc, {
    ..@Fabric.ViewPropsPatch::empty(),
    touch_action: Some(@Fabric.TouchActionSpec::default()),
  })
  assert_eq(coord.scrolls.touch_action(sc), None)
  coord.scrolls.drag_move(sc, 0.0, 50.0, 132.0)
  assert_true(coord.scrolls.scrolls.get(sc).unwrap().y > 0.0)
}
