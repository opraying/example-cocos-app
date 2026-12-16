///|
/// Realistic 1000-node Fabric + FabricStyle frame workload (10 sections x
/// (header + 24 rows x (row, label, sub, button))) mirroring the reconciler
/// style pass: `StyleEngine::resolve` with inherited context and sibling
/// position, `TransitionTracker::sync_target`, `diff_visuals`,
/// `visual_patch_to_view_props`, `patch_props`, `set_layout_transform` and
/// `step_display_frame`.

///|
priv struct FrameDriver {
  mut patches : Int32
  mut layouts : Int32
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn platform_kind(_self) {
  @Fabric.PlatformKind::MacOS
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn create_node(
  _self,
  _id,
  _kind,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn mount_node(_self, _p, _c, _b) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn unmount_node(_self, _id, _d) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn patch_node_props(
  self,
  _id,
  _p,
) {
  self.patches += 1
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn apply_layout_and_transform(
  self,
  _id,
  _f,
  _t,
  _o,
) {
  self.layouts += 1
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn measure_text(
  _self,
  _t,
  _fs,
  _fw,
  _mw,
) {
  (40.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn viewport_metrics(_self) {
  (1280.0, 800.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn set_scroll_state(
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
impl @Fabric.ToolkitDriver for FrameDriver with fn apply_nav_layer(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn present_overlay(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn configure_input_and_focus(
  _self,
  _f,
  _s,
  _k,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn sync_ax_node(_self, _id, _p) {
  ()
}

///|
impl @Fabric.ToolkitDriver for FrameDriver with fn request_display_frame(
  _self,
  _active,
  _now,
) {
  ()
}

///|
priv struct FrameNode {
  id : Int32
  parent : Int32
  kind : @Fabric.ViewKind
  cls : String
  pos : UInt32
  depth : Int32
}

///|
let fw_section : String = "flex flex-col gap-2 p-4 bg-white dark:bg-gray-900 rounded-lg shadow-md border border-gray-200"

///|
let fw_header : String = "text-lg font-semibold text-gray-900 tracking-tight"

///|
let fw_row : String = "flex flex-row items-center justify-between gap-3 px-4 py-2 bg-white hover:bg-gray-100 border-b border-gray-200 transition-colors duration-150"

///|
let fw_label : String = "text-sm font-medium text-gray-900 truncate"

///|
let fw_sub : String = "text-xs text-gray-500 leading-tight"

///|
let fw_button : String = "px-3 py-1.5 rounded-md bg-blue-500 hover:bg-blue-600 active:bg-blue-700 text-white text-sm font-semibold cursor-pointer transition-all duration-200 ease-out"

///|
/// ~1000-node tree: 10 sections x (header + 24 rows x (row, label, sub, button)).
fn frame_tree() -> Array[FrameNode] {
  let out : Array[FrameNode] = []
  let mut id = 2
  for s in 0..<10 {
    let sid = id
    id += 1
    out.push({
      id: sid,
      parent: 1,
      kind: View,
      cls: fw_section,
      pos: frame_pos(s, 10),
      depth: 0,
    })
    out.push({
      id,
      parent: sid,
      kind: Text,
      cls: fw_header,
      pos: frame_pos(0, 25),
      depth: 1,
    })
    id += 1
    for r in 0..<24 {
      let rid = id
      id += 1
      out.push({
        id: rid,
        parent: sid,
        kind: View,
        cls: fw_row,
        pos: frame_pos(r + 1, 25),
        depth: 1,
      })
      out.push({
        id,
        parent: rid,
        kind: Text,
        cls: fw_label,
        pos: frame_pos(0, 3),
        depth: 2,
      })
      id += 1
      out.push({
        id,
        parent: rid,
        kind: Text,
        cls: fw_sub,
        pos: frame_pos(1, 3),
        depth: 2,
      })
      id += 1
      out.push({
        id,
        parent: rid,
        kind: View,
        cls: fw_button,
        pos: frame_pos(2, 3),
        depth: 2,
      })
      id += 1
    }
  }
  out
}

///|
fn frame_pos(idx : Int32, count : Int32) -> UInt32 {
  let mut m = 0U
  if idx == 0 {
    m = m | 1U
  }
  if idx + 1 == count {
    m = m | 2U
  }
  if count == 1 {
    m = m | 4U
  }
  m | (if idx % 2 == 0 { 8U } else { 16U })
}

///|
priv struct FrameWorld {
  coord : @Fabric.FabricCoordinator[FrameDriver]
  drv : FrameDriver
  engine : @FabricStyle.StyleEngine
  tracker : @FabricStyle.TransitionTracker
  tree : Array[FrameNode]
  committed : Array[@FabricStyle.NodeVisuals?]
  inherited : Array[@FabricStyle.InheritedContext]
  base : @FabricStyle.InheritedContext
  mut checksum : UInt64
}

///|
fn FrameWorld::new(engine : @FabricStyle.StyleEngine) -> FrameWorld {
  let drv : FrameDriver = { patches: 0, layouts: 0, }
  let tree = frame_tree()
  let n = tree.length() + 2
  let base : @FabricStyle.InheritedContext = {
    ..@FabricStyle.InheritedContext::default(),
    viewport_w: 1280.0,
    viewport_h: 800.0,
    container_w: 1280.0,
  }
  {
    coord: @Fabric.FabricCoordinator::new(drv),
    drv,
    engine,
    tracker: @FabricStyle.TransitionTracker::new(),
    tree,
    committed: Array::make(n, None),
    inherited: Array::make(n, base),
    base,
    checksum: 0UL,
  }
}

///|
fn frame_mix(h : UInt64, v : UInt64) -> UInt64 {
  (h ^ v) * 1099511628211UL
}

///|
fn FrameWorld::style_node(
  self : FrameWorld,
  nd : FrameNode,
  states : UInt32,
) -> Unit {
  let inh = if nd.parent == 1 { self.base } else { self.inherited[nd.parent] }
  let r = self.engine.resolve(
    class_str=nd.cls,
    inherited=inh,
    states~,
    position=nd.pos,
  )
  self.inherited[nd.id] = r.child_inherited
  let prev = self.committed[nd.id]
  let eff = self.tracker.sync_target(nd.id, prev, r.visuals)
  let (vp, vc) = @FabricStyle.diff_visuals(prev, eff)
  if vc {
    let (props, pc) = @Fabric.visual_patch_to_view_props(prev, eff, vp)
    if pc {
      self.coord.patch_props(nd.id, props)
      self.checksum = frame_mix(
        self.checksum,
        props.background
        .map(c => c.r.to_int64().reinterpret_as_uint64())
        .unwrap_or(7UL),
      )
    }
    self.committed[nd.id] = Some(eff)
  }
  self.checksum = frame_mix(
    self.checksum,
    r.layout.padding.left.to_int64().reinterpret_as_uint64(),
  )
  self.checksum = frame_mix(
    self.checksum,
    eff.view.background.to_u32().to_uint64(),
  )
}

///|
fn FrameWorld::layout_pass(self : FrameWorld, frame : Int32) -> Unit {
  let t = @Fabric.Transform2D::identity()
  for i, nd in self.tree {
    let dy = if nd.depth == 2 && frame % 2 == 1 { 1.0 } else { 0.0 }
    let op = match self.committed[nd.id] {
      Some(v) => v.view.opacity
      None => 1.0
    }
    self.coord.set_layout_transform(
      nd.id,
      @Fabric.Rect::new(
        x=nd.depth.to_double() * 8.0,
        y=i.to_double() * 20.0 + dy,
        w=300.0,
        h=20.0,
      ),
      t,
      op,
    )
  }
}

///|
fn FrameWorld::mount(self : FrameWorld) -> Unit {
  for nd in self.tree {
    self.coord.create_node(nd.id, nd.kind)
    self.coord.insert_node(nd.parent, nd.id)
    self.style_node(nd, 0U)
  }
  self.layout_pass(0)
  ignore(self.coord.step_display_frame(0.0))
}

///|
/// One update frame: hover moves to another row, every node is restyled (the
/// reconciler style pass), transitions step, half the leaves move, commit.
fn FrameWorld::update_frame(self : FrameWorld, frame : Int32) -> Unit {
  let hovered = 4 + frame % 240 * 4
  for nd in self.tree {
    let states = if nd.id == hovered ||
      (nd.parent == hovered && nd.kind is View) {
      2U
    } else {
      0U
    }
    self.style_node(nd, states)
  }
  let ups = self.tracker.step(16.0)
  for u in ups {
    let (id, vis) = u
    let prev = self.committed[id]
    let (vp, vc) = @FabricStyle.diff_visuals(prev, vis)
    if vc {
      let (props, pc) = @Fabric.visual_patch_to_view_props(prev, vis, vp)
      if pc {
        self.coord.patch_props(id, props)
      }
      self.committed[id] = Some(vis)
    }
  }
  self.layout_pass(frame)
  ignore(self.coord.step_display_frame(frame.to_double() * 16.0))
}

///|
test "hot path: 1000-node frame workload mounts, restyles and commits deterministically" {
  let engine = @FabricStyle.StyleEngine::new()
  let a = FrameWorld::new(engine)
  a.mount()
  assert_eq(a.tree.length(), 980)
  assert_eq(a.drv.layouts, 980)
  assert_eq(a.drv.patches, 980)
  // A second world on the warm engine produces the same commit stream.
  let b = FrameWorld::new(engine)
  b.mount()
  assert_eq(b.checksum, a.checksum)
  // ... and so does a world on a cold engine.
  let c = FrameWorld::new(@FabricStyle.StyleEngine::new())
  c.mount()
  assert_eq(c.checksum, a.checksum)
  for f in 1..<=40 {
    a.update_frame(f)
    c.update_frame(f)
  }
  assert_eq(a.checksum, c.checksum)
  assert_eq(a.drv.patches, c.drv.patches)
  assert_eq(a.drv.layouts, c.drv.layouts)
  // Hover moved across rows: their backgrounds transitioned and were patched.
  assert_true(a.drv.patches > 980)
  // Only the 720 depth-2 leaves move (they alternate y every frame).
  assert_eq(a.drv.layouts, 980 + 40 * 720)
}

///|
test "bench: 1000-node mount (create/insert + Tailwind resolve + diff + view props + layout commit)" (
  b : @bench.T,
) {
  let engine = @FabricStyle.StyleEngine::new()
  b.bench(() => {
    let w = FrameWorld::new(engine)
    w.mount()
    b.keep(w.checksum)
  })
}

///|
test "bench: 1000-node update frame (restyle + transitions + diff + patch + layout + commit)" (
  b : @bench.T,
) {
  let w = FrameWorld::new(@FabricStyle.StyleEngine::new())
  w.mount()
  let frame = Ref(0)
  b.bench(() => {
    frame.val += 1
    w.update_frame(frame.val)
    b.keep(w.checksum)
  })
}

///|
test "bench: visual_patch_to_view_props initial mount x64" (b : @bench.T) {
  let engine = @FabricStyle.StyleEngine::new()
  let v = engine.resolve(
      class_str="px-3 py-1.5 rounded-md border border-gray-300 bg-blue-500 shadow-md text-white text-sm font-semibold italic leading-6 tracking-wide cursor-pointer select-none",
    ).visuals
  let (patch, _) = @FabricStyle.diff_visuals(None, v)
  b.bench(() => {
    for i = 0; i < 64; i = i + 1 {
      b.keep(@Fabric.visual_patch_to_view_props(None, v, patch))
    }
  })
}
