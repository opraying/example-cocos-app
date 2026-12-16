///|
/// Unit tests (`native+js`) for `MotionCurveSpec`, `MotionPresenceEffect`,
/// `ToolkitDriver` defaulted motion hooks, and `FabricCoordinator` compositor
/// motion forwarding + `retire_node` / `ViewRecyclePool` isolation guards.

///|
priv struct DefaultMotionDriver {
  unmounted : Array[(Int32, Bool)]
}

///|
fn DefaultMotionDriver::new() -> DefaultMotionDriver {
  { unmounted: [], }
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn platform_kind(_self) {
  MacOS
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn create_node(
  _self,
  _id,
  _kind,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn mount_node(
  _self,
  _parent,
  _child,
  _before,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn unmount_node(
  self,
  id,
  destroy,
) {
  self.unmounted.push((id, destroy))
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn patch_node_props(
  _self,
  _id,
  _patch,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn apply_layout_and_transform(
  _self,
  _id,
  _frame,
  _transform,
  _opacity,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn measure_text(
  _self,
  _text,
  _font_size,
  _font_weight,
  _max_width,
) {
  (32.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn viewport_metrics(
  _self,
) {
  (800.0, 600.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn set_scroll_state(
  _self,
  _id,
  _ox,
  _oy,
  _zoom,
  _cw,
  _ch,
  _ia,
  _iv,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn apply_nav_layer(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn present_overlay(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn configure_input_and_focus(
  _self,
  _focus_id,
  _focus_scope,
  _keymap_active_count,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn sync_ax_node(
  _self,
  _id,
  _patch,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for DefaultMotionDriver with fn request_display_frame(
  _self,
  _active,
  _now_ms,
) {
  ()
}

///|
priv struct CompositorMotionDriver {
  frame_calls : Array[
    (Int32, @Fabric.Rect, @Fabric.Rect, @Fabric.MotionCurveSpec),
  ]
  visual_calls : Array[(Int32, @Fabric.MotionCurveSpec)]
  enter_calls : Array[
    (Int32, @Fabric.MotionPresenceEffect, @Fabric.MotionCurveSpec),
  ]
  presentation_frames : Map[Int32, @Fabric.Rect]
  canceled : Array[Int32]
  pending_retires : Map[Int32, () -> Unit]
  unmounted : Array[(Int32, Bool)]
  recycled : Array[Int32]
  accept_retire : Bool
}

///|
fn CompositorMotionDriver::new(
  accept_retire~ : Bool = true,
) -> CompositorMotionDriver {
  {
    frame_calls: [],
    visual_calls: [],
    enter_calls: [],
    presentation_frames: Map([]),
    canceled: [],
    pending_retires: Map([]),
    unmounted: [],
    recycled: [],
    accept_retire,
  }
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn platform_kind(
  _self,
) {
  MacOS
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn create_node(
  _self,
  _id,
  _kind,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn mount_node(
  _self,
  _parent,
  _child,
  _before,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn unmount_node(
  self,
  id,
  destroy,
) {
  self.unmounted.push((id, destroy))
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn recycle_node(
  self,
  id,
  _kind,
) {
  self.recycled.push(id)
  true
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn patch_node_props(
  _self,
  _id,
  _patch,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn apply_layout_and_transform(
  _self,
  _id,
  _frame,
  _transform,
  _opacity,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn measure_text(
  _self,
  _text,
  _font_size,
  _font_weight,
  _max_width,
) {
  (32.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn viewport_metrics(
  _self,
) {
  (800.0, 600.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn set_scroll_state(
  _self,
  _id,
  _ox,
  _oy,
  _zoom,
  _cw,
  _ch,
  _ia,
  _iv,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn apply_nav_layer(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn present_overlay(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn configure_input_and_focus(
  _self,
  _focus_id,
  _focus_scope,
  _keymap_active_count,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn sync_ax_node(
  _self,
  _id,
  _patch,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn request_display_frame(
  _self,
  _active,
  _now_ms,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn supports_compositor_motion(
  _self,
) {
  true
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn animate_node_frame(
  self,
  id,
  from,
  to,
  curve,
) {
  self.frame_calls.push((id, from, to, curve))
  self.presentation_frames.set(id, from)
  true
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn animate_node_visuals(
  self,
  id,
  _from,
  _to,
  _patch,
  curve,
) {
  self.visual_calls.push((id, curve))
  true
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn animate_node_presence_enter(
  self,
  id,
  effect,
  curve,
) {
  self.enter_calls.push((id, effect, curve))
  true
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn retire_node_with_motion(
  self,
  id,
  _effect,
  _curve,
  finalize,
) {
  if !self.accept_retire {
    return false
  }
  self.pending_retires.set(id, finalize)
  true
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn node_presentation_frame(
  self,
  id,
) {
  self.presentation_frames.get(id)
}

///|
impl @Fabric.ToolkitDriver for CompositorMotionDriver with fn cancel_node_motion(
  self,
  id,
) {
  self.canceled.push(id)
  self.presentation_frames.remove(id)
}

///|
test "MotionCurveSpec constructors and is_immediate" {
  let imm = @Fabric.MotionCurveSpec::immediate()
  assert_true(imm.is_immediate())
  let zero_timing = @Fabric.MotionCurveSpec::timing(0.0)
  assert_true(zero_timing.is_immediate())
  let delayed_zero = @Fabric.MotionCurveSpec::timing(0.0, delay_ms=50.0)
  assert_false(delayed_zero.is_immediate())
  let timing = @Fabric.MotionCurveSpec::timing(
    240.0,
    timing=Linear,
    delay_ms=10.0,
  )
  assert_false(timing.is_immediate())
  let spring = @Fabric.MotionCurveSpec::spring(
    stiffness=280.0,
    damping=24.0,
    play_in_ms=220.0,
  )
  assert_false(spring.is_immediate())
  match spring {
    Spring(stiffness~, damping~, mass~, velocity~, play_in_ms~, delay_ms~) => {
      assert_eq(stiffness, 280.0)
      assert_eq(damping, 24.0)
      assert_eq(mass, 1.0)
      assert_eq(velocity, 0.0)
      assert_eq(play_in_ms, Some(220.0))
      assert_eq(delay_ms, 0.0)
    }
    _ => fail("expected Spring")
  }
}

///|
test "default ToolkitDriver motion methods return safe defaults without overrides" {
  let drv = DefaultMotionDriver::new()
  let coord = @Fabric.FabricCoordinator::new(drv)
  coord.create_node(10, View)
  coord.insert_node(1, 10)
  let r0 = @Fabric.Rect::new(x=0.0, y=0.0, w=100.0, h=40.0)
  let r1 = @Fabric.Rect::new(x=20.0, y=10.0, w=100.0, h=40.0)
  let vis = @FabricStyle.NodeVisuals::default()
  let (patch, _) = @FabricStyle.diff_visuals(Some(vis), vis)
  let curve = @Fabric.MotionCurveSpec::timing(200.0)

  assert_false(coord.supports_compositor_motion())
  assert_false(coord.animate_node_frame(10, r0, r1, curve))
  assert_false(coord.animate_node_visuals(10, vis, vis, patch, curve))
  assert_false(coord.animate_node_presence_enter(10, Fade, curve))
  assert_eq(coord.node_presentation_frame(10), None)
  coord.cancel_node_motion(10)
  assert_false(coord.is_node_retiring(10))
}

///|
test "compositor motion driver forwards frame, visuals, enter, presentation, cancel" {
  let drv = CompositorMotionDriver::new()
  let coord = @Fabric.FabricCoordinator::new(drv)
  coord.create_node(20, View)
  coord.insert_node(1, 20)
  let r0 = @Fabric.Rect::new(x=0.0, y=0.0, w=80.0, h=32.0)
  let r1 = @Fabric.Rect::new(x=40.0, y=12.0, w=120.0, h=32.0)
  let vis0 = @FabricStyle.NodeVisuals::default()
  let vis1 = @FabricStyle.NodeVisuals::default()
  let (patch, _) = @FabricStyle.diff_visuals(Some(vis0), vis1)
  let curve = @Fabric.MotionCurveSpec::spring()

  assert_true(coord.supports_compositor_motion())
  assert_true(coord.animate_node_frame(20, r0, r1, curve))
  assert_eq(drv.frame_calls.length(), 1)
  assert_eq(coord.node_presentation_frame(20), Some(r0))

  assert_true(coord.animate_node_visuals(20, vis0, vis1, patch, curve))
  assert_eq(drv.visual_calls.length(), 1)

  assert_true(coord.animate_node_presence_enter(20, Pop(scale=0.92), curve))
  assert_eq(drv.enter_calls.length(), 1)

  coord.cancel_node_motion(20)
  assert_eq(drv.canceled, [20])
  assert_eq(coord.node_presentation_frame(20), None)
}

///|
test "retire_node detaches logical state, blocks recycle_node, and finalizes idempotently" {
  let drv = CompositorMotionDriver::new(accept_retire=true)
  let coord = @Fabric.FabricCoordinator::new(drv)
  coord.create_node(30, View)
  coord.insert_node(1, 30)
  assert_true(coord.node_kinds.contains(30))
  assert_true(coord.node_parents.contains(30))

  let retired = coord.retire_node(
    30,
    Slide(dx=0.0, dy=12.0),
    @Fabric.MotionCurveSpec::timing(180.0),
  )
  assert_true(retired)
  assert_true(coord.is_node_retiring(30))
  assert_false(coord.node_kinds.contains(30))
  assert_false(coord.node_parents.contains(30))
  assert_eq(drv.unmounted.length(), 0)

  // Security guard: retiring node must NEVER be placed into ViewRecyclePool.
  assert_false(coord.recycle_node(30))
  assert_eq(drv.recycled.length(), 0)
  assert_eq(drv.unmounted.length(), 0)
  assert_true(coord.is_node_retiring(30))

  // Trigger finalize twice to assert idempotency.
  guard drv.pending_retires.get(30) is Some(fin) else {
    fail("expected pending retire finalize closure")
  }
  fin()
  fin()
  assert_false(coord.is_node_retiring(30))
  assert_eq(drv.unmounted, [(30, true)])
}

///|
test "retire_node unmounts synchronously and leaves no retiring state when unsupported" {
  let drv = DefaultMotionDriver::new()
  let coord = @Fabric.FabricCoordinator::new(drv)
  coord.create_node(40, Text)
  coord.insert_node(1, 40)

  let retired = coord.retire_node(
    40,
    Grow(scale=0.95),
    @Fabric.MotionCurveSpec::spring(),
  )
  assert_false(retired)
  assert_false(coord.is_node_retiring(40))
  assert_false(coord.node_kinds.contains(40))
  assert_false(coord.node_parents.contains(40))
  assert_eq(drv.unmounted, [(40, true)])
}
