///|
/// End-to-end tests pinning `user-select` and scroll CSS propagation through
/// `FabricStyle::StyleEngine` -> `visual_patch_to_view_props` -> `ViewPropsPatch::diff_from`
/// -> `FabricCoordinator::patch_props` -> `ScrollAndVirtualList` & `ToolkitDriver`.

///|
priv struct RecordingDriver {
  patches : Array[(Int32, @Fabric.ViewPropsPatch)]
  last_props : Map[Int32, @Fabric.ViewPropsPatch]
}

///|
fn RecordingDriver::new() -> RecordingDriver {
  { patches: [], last_props: Map([]), }
}

///|
fn RecordingDriver::last_user_select(
  self : RecordingDriver,
  id : Int32,
) -> @Fabric.UserSelectMode? {
  let mut found : @Fabric.UserSelectMode? = None
  for pair in self.patches {
    if pair.0 == id {
      match pair.1.user_select {
        Some(m) => found = Some(m)
        None => ()
      }
    }
  }
  found
}

///|
fn RecordingDriver::last_scroll_style(
  self : RecordingDriver,
  id : Int32,
) -> @Fabric.ScrollStyleSpec? {
  let mut found : @Fabric.ScrollStyleSpec? = None
  for pair in self.patches {
    if pair.0 == id {
      match pair.1.scroll {
        Some(s) => found = Some(s)
        None => ()
      }
    }
  }
  found
}

///|
fn RecordingDriver::count_scroll_patches(
  self : RecordingDriver,
  id : Int32,
) -> Int32 {
  let mut n = 0
  for pair in self.patches {
    if pair.0 == id && pair.1.scroll is Some(_) {
      n += 1
    }
  }
  n
}

///|
fn RecordingDriver::count_user_select_patches(
  self : RecordingDriver,
  id : Int32,
) -> Int32 {
  let mut n = 0
  for pair in self.patches {
    if pair.0 == id && pair.1.user_select is Some(_) {
      n += 1
    }
  }
  n
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn platform_kind(_self) {
  @Fabric.PlatformKind::MacOS
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn create_node(
  _self,
  _id,
  _kind,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn mount_node(
  _self,
  _p,
  _c,
  _b,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn unmount_node(
  _self,
  _id,
  _d,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn patch_node_props(
  self,
  id,
  patch,
) {
  let prev = self.last_props.get(id).unwrap_or(@Fabric.ViewPropsPatch::empty())
  let (delta, changed) = patch.diff_from(prev)
  if changed {
    self.last_props.set(id, prev.merge(delta))
    self.patches.push((id, delta))
  }
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn apply_layout_and_transform(
  _self,
  _id,
  _f,
  _t,
  _o,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn measure_text(
  _self,
  _t,
  _fs,
  _fw,
  _mw,
) {
  (40.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn viewport_metrics(_self) {
  (300.0, 300.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn set_scroll_state(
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
impl @Fabric.ToolkitDriver for RecordingDriver with fn apply_nav_layer(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn present_overlay(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn configure_input_and_focus(
  _self,
  _f,
  _s,
  _k,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn sync_ax_node(
  _self,
  _id,
  _p,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for RecordingDriver with fn request_display_frame(
  _self,
  _active,
  _now,
) {
  ()
}

///|
fn commit_classes_to_coordinator(
  engine : @FabricStyle.StyleEngine,
  coord : @Fabric.FabricCoordinator[RecordingDriver],
  id : Int32,
  prev : @FabricStyle.NodeVisuals?,
  class_str : StringView,
) -> @FabricStyle.NodeVisuals {
  let inh : @FabricStyle.InheritedContext = {
    ..@FabricStyle.InheritedContext::default(),
    viewport_w: 300.0,
    viewport_h: 300.0,
  }
  let res = engine.resolve(class_str~, inherited=inh)
  let (vpatch, vchanged) = @FabricStyle.diff_visuals(prev, res.visuals)
  if vchanged {
    let (vp, vp_changed) = @Fabric.visual_patch_to_view_props(
      prev,
      res.visuals,
      vpatch,
    )
    if vp_changed {
      coord.patch_props(id, vp)
    }
  }
  res.visuals
}

///|
test "user-select and scroll CSS omit patch when absent, deliver updates, and reset on clear" {
  let drv = RecordingDriver::new()
  let coord = @Fabric.FabricCoordinator::new(drv)
  let engine = @FabricStyle.StyleEngine::new()
  let nid = 10
  coord.create_node(nid, @Fabric.ViewKind::Scroll)
  coord.insert_node(1, nid)

  // 1. No select-* or scroll CSS -> zero user_select / scroll patches emitted
  let v0 = commit_classes_to_coordinator(
    engine,
    coord,
    nid,
    None,
    "w-[80] h-[80] overflow-auto",
  )
  assert_eq(drv.last_user_select(nid), None)
  assert_eq(drv.last_scroll_style(nid), None)
  assert_eq(drv.count_user_select_patches(nid), 0)
  assert_eq(drv.count_scroll_patches(nid), 0)

  // 2. Apply scroll CSS + select-none before registering ScrollViewState
  let v1 = commit_classes_to_coordinator(
    engine,
    coord,
    nid,
    Some(v0),
    "w-[80] h-[80] overflow-auto scroll-smooth snap-x snap-mandatory scroll-px-6 overscroll-contain overscroll-y-none select-none",
  )
  assert_eq(drv.last_user_select(nid), Some(@Fabric.UserSelectMode::None_))
  match drv.last_scroll_style(nid) {
    None => fail("expected scroll style patch")
    Some(css) => {
      assert_eq(css.behavior_css(), "smooth")
      assert_eq(css.snap_type_css(), "x mandatory")
      assert_eq(css.padding_left_css(), "24px")
      assert_eq(css.padding_right_css(), "24px")
      assert_eq(css.overscroll_css(), "contain")
      assert_eq(css.overscroll_y_css(), "none")
    }
  }

  // Register scroll after patch_props: deferred style takes effect immediately
  let sv = @Fabric.ScrollViewState::new(
    nid,
    viewport_w=100.0,
    viewport_h=100.0,
    content_w=100.0,
    content_h=500.0,
    bounces=true,
  )
  coord.register_scroll(sv)
  assert_false(sv.bounces)
  assert_true(sv.prefers_smooth_scroll())
  // Vertical drag past top clamps at 0.0 (no rubber-band overscroll when overscroll-y-none)
  coord.scrolls.drag_begin(nid, 0.0)
  coord.scrolls.drag_move(nid, 0.0, -40.0, 16.0)
  assert_eq(sv.y, 0.0)
  coord.scrolls.drag_end(nid, 32.0)

  // 3. Cycle through select-text, select-auto, select-all
  let v2 = commit_classes_to_coordinator(
    engine,
    coord,
    nid,
    Some(v1),
    "w-[80] h-[80] overflow-auto scroll-smooth select-text",
  )
  assert_eq(drv.last_user_select(nid), Some(@Fabric.UserSelectMode::Text))
  let v3 = commit_classes_to_coordinator(
    engine,
    coord,
    nid,
    Some(v2),
    "w-[80] h-[80] overflow-auto scroll-smooth select-auto",
  )
  assert_eq(drv.last_user_select(nid), Some(@Fabric.UserSelectMode::Auto))
  let v4 = commit_classes_to_coordinator(
    engine,
    coord,
    nid,
    Some(v3),
    "w-[80] h-[80] overflow-auto scroll-smooth select-all",
  )
  assert_eq(drv.last_user_select(nid), Some(@Fabric.UserSelectMode::All))

  // 4. Clearing classes emits explicit reset patches and restores ScrollViewState.bounces
  let scroll_before = drv.count_scroll_patches(nid)
  let select_before = drv.count_user_select_patches(nid)
  let v5 = commit_classes_to_coordinator(
    engine,
    coord,
    nid,
    Some(v4),
    "w-[80] h-[80] overflow-auto",
  )
  assert_true(drv.count_scroll_patches(nid) > scroll_before)
  assert_true(drv.count_user_select_patches(nid) > select_before)
  assert_eq(drv.last_user_select(nid), Some(@Fabric.UserSelectMode::Default))
  match drv.last_scroll_style(nid) {
    None => fail("expected scroll reset patch")
    Some(css) => {
      assert_false(css.is_specified())
      assert_eq(css.behavior_css(), "")
    }
  }
  assert_true(sv.bounces)
  assert_false(sv.prefers_smooth_scroll())
  // Rubber-band bounce works again after reset
  coord.scrolls.drag_begin(nid, 100.0)
  coord.scrolls.drag_move(nid, 0.0, -40.0, 116.0)
  assert_true(sv.y < 0.0)
  coord.scrolls.drag_end(nid, 132.0)

  // 5. Subsequent unrelated class change emits no redundant user_select / scroll patches
  let scroll_after = drv.count_scroll_patches(nid)
  let select_after = drv.count_user_select_patches(nid)
  ignore(
    commit_classes_to_coordinator(
      engine,
      coord,
      nid,
      Some(v5),
      "w-[80] h-[80] overflow-auto p-2",
    ),
  )
  assert_eq(drv.count_scroll_patches(nid), scroll_after)
  assert_eq(drv.count_user_select_patches(nid), select_after)
}
