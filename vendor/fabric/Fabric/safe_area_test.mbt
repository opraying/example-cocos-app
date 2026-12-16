///|
priv struct SafeAreaCoordinatorDriver {
  mut patched : Int32
  mut last_frame : @Fabric.Rect?
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn platform_kind(
  _self,
) {
  @Fabric.PlatformKind::IOS
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn create_node(
  _self,
  _id,
  _kind,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn mount_node(
  _self,
  _parent,
  _child,
  _before,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn unmount_node(
  _self,
  _id,
  _destroy,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn patch_node_props(
  self,
  _id,
  _patch,
) {
  self.patched += 1
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn apply_layout_and_transform(
  self,
  _id,
  frame,
  _transform,
  _opacity,
) {
  self.last_frame = Some(frame)
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn measure_text(
  _self,
  _text,
  _font_size,
  _font_weight,
  _max_width,
) {
  (64.0, 20.0)
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn viewport_metrics(
  _self,
) {
  (390.0, 844.0, 3.0)
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn set_scroll_state(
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
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn apply_nav_layer(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn present_overlay(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn configure_input_and_focus(
  _self,
  _focus_id,
  _focus_scope,
  _keymap_active_count,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn sync_ax_node(
  _self,
  _id,
  _patch,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SafeAreaCoordinatorDriver with fn request_display_frame(
  _self,
  _active,
  _now_ms,
) {
  ()
}

///|
test "FabricCoordinator + FabricStyle safe_area drives ToolkitDriver without FabricTree" {
  let engine = @FabricStyle.StyleEngine::new()
  let portrait = @FabricStyle.InheritedContext::default().with_safe_area(
    59.0, 0.0, 34.0, 0.0,
  )
  let landscape = portrait.with_safe_area(0.0, 0.0, 21.0, 59.0)
  assert_true(
    engine.should_restyle_context("px-4 py-2 pt-safe", portrait, landscape),
  )
  assert_false(
    engine.should_restyle_context("p-4 bg-white", portrait, landscape),
  )

  let resolved = engine.resolve(
    class_str="px-4 py-2 pt-safe bg-blue-600 text-white",
    inherited=portrait,
  )
  assert_eq(resolved.layout.padding.top, 67.0)
  let (vpatch, vchanged) = @FabricStyle.diff_visuals(None, resolved.visuals)
  assert_true(vchanged)
  let (props, pchanged) = @Fabric.visual_patch_to_view_props(
    None,
    resolved.visuals,
    vpatch,
  )
  assert_true(pchanged)

  let drv : SafeAreaCoordinatorDriver = { patched: 0, last_frame: None, }
  let coord = @Fabric.FabricCoordinator::new(drv)
  coord.create_node(2, @Fabric.ViewKind::View)
  coord.insert_node(1, 2)
  coord.patch_props(2, props)
  coord.set_layout_frame(
    2,
    @Fabric.Rect::new(
      x=0.0,
      y=0.0,
      w=390.0,
      h=resolved.layout.padding.top + 32.0,
    ),
  )
  let summary = coord.step_display_frame(16.0)
  assert_eq(drv.patched, 1)
  assert_eq(drv.last_frame.unwrap().h, 99.0)
  assert_eq(summary.wants_next_frame, false)
}
