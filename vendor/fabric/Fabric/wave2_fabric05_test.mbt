///|
priv struct MockPlugin {
  id : String
  mut attached : Int32
  mut detached : Int32
  mut frames : Int32
  wants_next : Bool
}

///|
impl @Fabric.HostPlugin for MockPlugin with fn plugin_id(self) {
  self.id
}

///|
impl @Fabric.HostPlugin for MockPlugin with fn capabilities(_self) {
  [@Fabric.PluginCapability::GpuSurface]
}

///|
impl @Fabric.HostPlugin for MockPlugin with fn on_attach(self) {
  self.attached += 1
}

///|
impl @Fabric.HostPlugin for MockPlugin with fn on_detach(self) {
  self.detached += 1
}

///|
impl @Fabric.HostPlugin for MockPlugin with fn on_frame(self, _ctx) {
  self.frames += 1
  self.wants_next
}

///|
priv struct OffsetComposer {
  dx : Double
  dy : Double
}

///|
impl @Fabric.TransformComposer for OffsetComposer with fn compose_transform(
  self,
  _node_id,
  base,
) {
  { ..base, tx: base.tx + self.dx, ty: base.ty + self.dy, }
}

///|
test "FabricStyle: ColorOnlyThemePass skips literal-color nodes and updates themed nodes" {
  let engine = @FabricStyle.StyleEngine::new()
  let light = @FabricStyle.InheritedContext::default()
  let dark : @FabricStyle.InheritedContext = { ..light, dark: true, }

  // Literal color and pure layout classes have THEME_BIT_NONE.
  assert_eq(
    engine.theme_bits_for("flex p-4 bg-[#112233] text-[#ffffff]"),
    @FabricStyle.THEME_BIT_NONE,
  )
  // Dark-variant themed class sets THEME_BIT_DARK_VARIANT | THEME_BIT_BG | THEME_BIT_TEXT.
  let themed_cls = "bg-white dark:bg-slate-900 text-slate-900 dark:text-white"
  let bits = engine.theme_bits_for(themed_cls)
  assert_true((bits & @FabricStyle.THEME_BIT_DARK_VARIANT) != 0U)
  assert_true((bits & @FabricStyle.THEME_BIT_BG) != 0U)
  assert_true((bits & @FabricStyle.THEME_BIT_TEXT) != 0U)

  let r_lit = engine.resolve(class_str="bg-[#112233]", inherited=light)
  let r_thm = engine.resolve(class_str=themed_cls, inherited=light)
  let bindings = [
    @FabricStyle.ThemeBinding::new(
      1,
      "bg-[#112233]",
      engine.theme_bits_for("bg-[#112233]"),
      r_lit.visuals,
    ),
    @FabricStyle.ThemeBinding::new(2, themed_cls, bits, r_thm.visuals),
  ]
  let patches = engine.resolve_color_only_theme_pass(bindings[:], dark)
  assert_eq(patches.length(), 1)
  assert_eq(patches[0].node_id, 2)
  assert_true(patches[0].patch.background is Set(_))
  assert_true(patches[0].patch.text_color is Set(_))
}

///|
test "FabricStyle: RareVisualBox, static ResolvedNodeStyle sharing, and transition-layout" {
  let engine = @FabricStyle.StyleEngine::new()
  // Common node has rare == None and shares exact ResolvedNodeStyle on 2nd resolve.
  let r1 = engine.resolve(class_str="flex p-4 bg-[#112233]")
  let r2 = engine.resolve(class_str="flex p-4 bg-[#112233]")
  assert_eq(r1.visuals.rare, None)
  assert_true(physical_equal(r1, r2))

  // Node with shadow populates RareVisualBox.
  let r_shadow = engine.resolve(class_str="p-4 shadow-md")
  assert_true(r_shadow.visuals.rare is Some(_))
  assert_false(r_shadow.visuals.rare.unwrap().is_empty())

  // transition-all keeps transition_layout=false; transition-layout enables it explicitly.
  let r_all = engine.resolve(class_str="transition-all duration-200")
  assert_false(r_all.visuals.transition_layout)
  let r_lay = engine.resolve(class_str="transition-layout duration-200")
  assert_true(r_lay.visuals.transition_layout)
}

///|
test "LazyGrid: GridGeometry shares row y, aligns items_in and hit_index_at" {
  let g = @Fabric.GridGeometry::new(
    columns=3,
    col_spacing=8.0,
    row_spacing=12.0,
    cell_height=100.0,
  )
  let list = @Fabric.VirtualListState::new(1, count=10, grid=Some(g))
  // Row 0 items [0, 1, 2] share y=0.0; Row 1 items [3, 4, 5] share y=112.0.
  assert_eq(list.item_offset(0), 0.0)
  assert_eq(list.item_offset(1), 0.0)
  assert_eq(list.item_offset(2), 0.0)
  assert_eq(list.item_offset(3), 112.0)
  assert_eq(list.item_offset(4), 112.0)
  assert_eq(list.item_offset(5), 112.0)
  // 4 rows (10 items / 3 cols = 3 full rows + 1 partial): 4*100 + 3*12 = 436.
  assert_eq(list.content_len(), 436.0)
  // Window [50, 150) overlaps row 0 and row 1 -> full rows [0, 5].
  assert_eq(list.items_in(50.0, 150.0), Some((0, 5)))
  // item_rect & hit_index_at on 316px container: 3 cols of 100px + 2*8px gaps.
  let r4 = list.item_rect(4, 316.0)
  assert_eq(r4.x, 108.0)
  assert_eq(r4.y, 112.0)
  assert_eq(r4.w, 100.0)
  assert_eq(r4.h, 100.0)
  assert_eq(
    list.hit_index_at(120.0, cross_offset=115.0, cross_extent=316.0),
    Some(4),
  )
}

///|
test "HostPluginRegistry and TransformComposer zero-FFI lifecycle" {
  let reg = @Fabric.HostPluginRegistry::new()
  let p : MockPlugin = {
    id: "wgpu",
    attached: 0,
    detached: 0,
    frames: 0,
    wants_next: true,
  }
  assert_true(reg.register(p))
  assert_false(reg.register(p)) // duplicate id rejected
  assert_eq(reg.len(), 1)
  assert_eq(p.attached, 1)
  assert_true(
    reg.step_frame(@Fabric.PluginFrameContext::new(now_ms=16.0, dt_ms=16.0)),
  )
  assert_eq(p.frames, 1)

  let base = @FabricStyle.Transform2D::identity()
  assert_eq(reg.compose_node_transform(7, base), base)
  let comp : OffsetComposer = { dx: 12.0, dy: -4.0, }
  reg.set_transform_composer(Some(comp))
  let composed = reg.compose_node_transform(7, base)
  assert_eq(composed.tx, 12.0)
  assert_eq(composed.ty, -4.0)

  assert_true(reg.unregister("wgpu"))
  assert_eq(p.detached, 1)
  assert_eq(reg.len(), 0)
}

///|
priv struct IdleCountingDriver {
  mut calls : Int32
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn platform_kind(_self) {
  @Fabric.PlatformKind::MacOS
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn create_node(
  _self,
  _id,
  _kind,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn mount_node(
  _self,
  _p,
  _c,
  _b,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn unmount_node(
  _self,
  _id,
  _d,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn patch_node_props(
  self,
  _id,
  _p,
) {
  self.calls += 1
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn apply_layout_and_transform(
  self,
  _id,
  _f,
  _t,
  _o,
) {
  self.calls += 1
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn measure_text(
  _self,
  _t,
  _fs,
  _fw,
  _mw,
) {
  (40.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn viewport_metrics(
  _self,
) {
  (400.0, 600.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn set_scroll_state(
  self,
  _id,
  _ox,
  _oy,
  _z,
  _cw,
  _ch,
  _ia,
  _iv,
) {
  self.calls += 1
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn apply_nav_layer(
  self,
  _op,
) {
  self.calls += 1
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn present_overlay(
  self,
  _op,
) {
  self.calls += 1
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn configure_input_and_focus(
  _self,
  _f,
  _s,
  _k,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn sync_ax_node(
  self,
  _id,
  _p,
) {
  self.calls += 1
}

///|
impl @Fabric.ToolkitDriver for IdleCountingDriver with fn request_display_frame(
  _self,
  _active,
  _now,
) {
  ()
}

///|
test "FAB-P0-1: idle VirtualList emits 0 driver calls across subsequent idle frames" {
  let drv : IdleCountingDriver = { calls: 0, }
  let coord = @Fabric.FabricCoordinator::new(drv)
  coord.create_node(1, @Fabric.ViewKind::View)
  coord.create_node(2, @Fabric.ViewKind::List)
  coord.insert_node(1, 2)
  coord.register_scroll(
    @Fabric.ScrollViewState::new(
      2,
      viewport_w=400.0,
      viewport_h=600.0,
      content_w=400.0,
      content_h=2000.0,
      indicator=false,
    ),
  )
  coord.register_list(
    @Fabric.VirtualListState::new(2, count=40, estimated_size=50.0, gap=4.0),
  )
  for s in 0..<16 {
    let cid = 100 + s
    coord.create_node(cid, @Fabric.ViewKind::View)
    coord.insert_node(2, cid)
    coord.scrolls.add_list_slot(2, s, cid)
    coord.set_ax_node(cid, {
      ..@Fabric.AxDesired::default(),
      label: "Item \{s}",
    })
  }
  drv.calls = 0
  ignore(coord.step_display_frame(16.0))
  assert_true(drv.calls > 0)
  // Frames 2..10 are completely idle -> 0 driver calls!
  drv.calls = 0
  for f in 2..<=10 {
    ignore(coord.step_display_frame(f.to_double() * 16.0))
  }
  assert_eq(drv.calls, 0)
  // Scrolling triggers fresh window sync immediately
  coord.scrolls.scroll_to(2, 0.0, 320.0, false, 180.0)
  ignore(coord.step_display_frame(196.0))
  assert_true(drv.calls > 0)
}
