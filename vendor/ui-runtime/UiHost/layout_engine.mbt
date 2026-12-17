/// - **Overlay**: c-procedural — Persistent `@Taffy.LayoutTree` incremental layout engine, sub-layout passes for `Scroll`/`Popover`, cumulative device-pixel rounding, and frame diffing.

///|
priv struct FrameAnim[Node] {
  live : HostNode[Node]
  from : @Taffy.Rect
  to : @Taffy.Rect
  mut elapsed_ms : Double
  duration_ms : Double
  easing : @UiHostCore.Easing
}

///|
priv struct NodeIdTable[V] {
  slots : Array[V?]
}

///|
fn[V] NodeIdTable::new(capacity~ : Int32 = 0) -> NodeIdTable[V] {
  { slots: Array(capacity~), }
}

///|
fn[V] NodeIdTable::get(self : NodeIdTable[V], lid : @Taffy.NodeId) -> V? {
  let idx = lid.key().to_int()
  if idx >= 0 && idx < self.slots.length() {
    self.slots[idx]
  } else {
    None
  }
}

///|
fn[V] NodeIdTable::set(
  self : NodeIdTable[V],
  lid : @Taffy.NodeId,
  val : V,
) -> Unit {
  let idx = lid.key().to_int()
  if idx < 0 {
    return
  }
  while self.slots.length() <= idx {
    self.slots.push(None)
  }
  self.slots[idx] = Some(val)
}

///|
fn[V] NodeIdTable::remove(self : NodeIdTable[V], lid : @Taffy.NodeId) -> Unit {
  let idx = lid.key().to_int()
  if idx >= 0 && idx < self.slots.length() {
    self.slots[idx] = None
  }
}

///|
fn[V] NodeIdTable::clear(self : NodeIdTable[V]) -> Unit {
  self.slots.clear()
}

///|
priv struct LayoutEngine[Node] {
  tree : @Taffy.LayoutTree
  root_id : @Taffy.NodeId
  node_by_layout : NodeIdTable[HostNode[Node]]
  node_by_id : Map[Int32, HostNode[Node]]
  mut needs_layout : Bool
  mut root_style_initialized : Bool
  /// Drop every container's layout cache on the next pass: the tree was last
  /// computed for something other than the viewport (`measure_content_size`),
  /// or the caller forces a relayout for a change Taffy was not told about.
  mut caches_poisoned : Bool
  mut children_dirty : Bool
  mut post_adjust_node_count : Int32
  mut last_vw : Double
  mut last_vh : Double
  mut last_scale : Double
  mut last_safe_insets : @UiHostCore.Insets
  mut pending_layout_anim : @UiHostCore.LayoutAnimationConfig?
  mut pending_tx_anim : @UiHostCore.AnimTransition?
  mut reduce_motion : Bool
  mut active_pan_id : Int32?
  matched_exits : Map[String, @Taffy.Rect]
  active_frame_anims : Map[Int32, FrameAnim[Node]]
  pending_layout_reports : Array[(HostNode[Node], @Taffy.Rect)]
  mut layout_pass_count : Int32
}

///|
fn[Node] LayoutEngine::new(
  host : @HostDriverCore.HostOps[Node],
) -> LayoutEngine[Node] {
  let tree = @Taffy.LayoutTree::new()
  let (vw, vh, scale) = (host.viewport_size)()
  let safe = (host.titlebar_safe_insets)()
  let root_style : @Taffy.LayoutStyle = {
    ..@Taffy.LayoutStyle::default(),
    display: Flex,
    flex_direction: Column,
    align_items: Stretch,
    width: Length(vw),
    height: Length(vh),
  }
  let root_id = tree.new_leaf(root_style)
  {
    tree,
    root_id,
    node_by_layout: NodeIdTable::new(),
    node_by_id: Map([]),
    needs_layout: true,
    root_style_initialized: false,
    caches_poisoned: true,
    children_dirty: true,
    post_adjust_node_count: 0,
    last_vw: vw,
    last_vh: vh,
    last_scale: scale,
    last_safe_insets: safe,
    pending_layout_anim: None,
    pending_tx_anim: None,
    reduce_motion: false,
    active_pan_id: None,
    matched_exits: Map([]),
    active_frame_anims: Map([]),
    pending_layout_reports: [],
    layout_pass_count: 0,
  }
}

///|
const UI_PIXEL_GRID_EPS : Double = 1.0e-4

///|
#inline
fn ui_snap_pixel_floor(v : Double, ratio : Double) -> Double {
  let scaled = v * ratio
  let nearest = scaled.round()
  if (scaled - nearest).abs() <= UI_PIXEL_GRID_EPS {
    nearest
  } else {
    scaled.floor()
  }
}

///|
#inline
fn ui_snap_pixel_ceil(v : Double, ratio : Double) -> Double {
  let scaled = v * ratio
  let nearest = scaled.round()
  if (scaled - nearest).abs() <= UI_PIXEL_GRID_EPS {
    nearest
  } else {
    scaled.ceil()
  }
}

///|
#inline
fn ui_text_pixel_span(from : Double, size : Double, ratio : Double) -> Double {
  let scaled_size = size * ratio
  let nearest_size = scaled_size.round()
  if (scaled_size - nearest_size).abs() <= UI_PIXEL_GRID_EPS {
    nearest_size / ratio
  } else {
    (ui_snap_pixel_ceil(from + size, ratio) - ui_snap_pixel_floor(from, ratio)) /
    ratio
  }
}

///|
fn[Node] resolve_node_frame_transition(
  engine : LayoutEngine[Node],
  live : HostNode[Node],
  layout_anim : @UiHostCore.LayoutAnimationConfig?,
) -> @UiHostCore.AnimTransition? {
  if engine.reduce_motion || engine.active_pan_id == Some(live.id) {
    return None
  }
  let (view_tr, view_layout) = if live.has_layout_transition_prop {
    node_view_motion_transition(live.props)
  } else {
    (None, false)
  }
  match view_tr {
    Some(Immediate) => None
    Some(tr) if view_layout => Some(tr)
    _ => {
      match live.committed_visuals {
        Some(vis) if vis.transition_layout =>
          match tailwind_visuals_transition(vis) {
            Some(Immediate) => return None
            Some(tr) => return Some(tr)
            None => ()
          }
        _ => ()
      }
      match engine.pending_tx_anim {
        Some(Immediate) => None
        Some(tr) => Some(tr)
        None =>
          match layout_anim {
            Some(cfg) if cfg.duration_ms > 0.0 => Some(cfg.to_transition())
            _ => None
          }
      }
    }
  }
}

///|
fn sanitize_frame_coord(v : Double) -> Double {
  if v.is_nan() || v.is_inf() {
    0.0
  } else {
    v
  }
}

///|
fn sanitize_frame_size(v : Double) -> Double {
  if v.is_nan() || v.is_inf() || v < 0.0 {
    0.0
  } else {
    v
  }
}

///|
fn sanitize_rect(r : @Taffy.Rect) -> @Taffy.Rect {
  @Taffy.Rect::new(
    x=sanitize_frame_coord(r.x),
    y=sanitize_frame_coord(r.y),
    w=sanitize_frame_size(r.w),
    h=sanitize_frame_size(r.h),
  )
}

///|
fn[Node] apply_node_frame(
  host : @HostDriverCore.HostOps[Node],
  live : HostNode[Node],
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  let sx = sanitize_frame_coord(x)
  let sy = sanitize_frame_coord(y)
  let sw = sanitize_frame_size(w)
  let sh = sanitize_frame_size(h)
  (host.set_frame)(live.node, sx, sy, sw, sh)
  match live.kind {
    Custom(name) =>
      match host.custom_views.get(name) {
        Some(spec) => (spec.set_frame)(live.node, sx, sy, sw, sh)
        None => ()
      }
    _ => ()
  }
  match (host.motion, live.active_keyframe_anim) {
    (Some(m), Some(anim)) if live.last_synced_keyframe == Some(anim) &&
      (sw > 0.0 || sh > 0.0) &&
      (sw != live.last_keyframe_w || sh != live.last_keyframe_h) => {
      live.last_keyframe_w = sw
      live.last_keyframe_h = sh
      (m.sync_keyframe_animation)(live.node, Some(anim))
    }
    _ => ()
  }
}

///|
fn[Node] sample_frame_anim(
  anim : FrameAnim[Node],
  scale : Double,
) -> @Taffy.Rect {
  if anim.duration_ms <= 0.0 || anim.elapsed_ms >= anim.duration_ms {
    return anim.to
  }
  let t = anim.easing.eval(anim.elapsed_ms / anim.duration_ms)
  @Taffy.Rect::new(
    x=@Taffy.round_points_to_device(
      anim.from.x + (anim.to.x - anim.from.x) * t,
      scale,
    ),
    y=@Taffy.round_points_to_device(
      anim.from.y + (anim.to.y - anim.from.y) * t,
      scale,
    ),
    w=@Taffy.round_points_to_device(
      anim.from.w + (anim.to.w - anim.from.w) * t,
      scale,
    ),
    h=@Taffy.round_points_to_device(
      anim.from.h + (anim.to.h - anim.from.h) * t,
      scale,
    ),
  )
}

///|
fn[Node] step_frame_animations(
  host : @HostDriverCore.HostOps[Node],
  engine : LayoutEngine[Node],
  dt_ms : Double,
) -> Bool {
  if host.motion is Some(_) {
    engine.active_frame_anims.clear()
    return false
  }
  if engine.active_frame_anims.is_empty() {
    return false
  }
  let scale = engine.last_scale
  let done_ids : Array[Int32] = []
  for id, anim in engine.active_frame_anims {
    if anim.live.disposed {
      done_ids.push(id)
      continue
    }
    anim.elapsed_ms += dt_ms
    if anim.duration_ms <= 0.0 || anim.elapsed_ms >= anim.duration_ms {
      apply_node_frame(
        host,
        anim.live,
        anim.to.x,
        anim.to.y,
        anim.to.w,
        anim.to.h,
      )
      done_ids.push(id)
    } else {
      let t = anim.easing.eval(anim.elapsed_ms / anim.duration_ms)
      let x = @Taffy.round_points_to_device(
        anim.from.x + (anim.to.x - anim.from.x) * t,
        scale,
      )
      let y = @Taffy.round_points_to_device(
        anim.from.y + (anim.to.y - anim.from.y) * t,
        scale,
      )
      let w = @Taffy.round_points_to_device(
        anim.from.w + (anim.to.w - anim.from.w) * t,
        scale,
      )
      let h = @Taffy.round_points_to_device(
        anim.from.h + (anim.to.h - anim.from.h) * t,
        scale,
      )
      apply_node_frame(host, anim.live, x, y, w, h)
    }
  }
  for id in done_ids {
    engine.active_frame_anims.remove(id)
  }
  !engine.active_frame_anims.is_empty()
}

///|
fn is_layout_style_prop(key : String) -> Bool {
  match key {
    "padding"
    | "spacing"
    | "grow"
    | "flex_grow"
    | "flex_shrink"
    | "fill_cross"
    | "align"
    | "justify"
    | "wrap"
    | "width"
    | "height"
    | "min_width"
    | "max_width"
    | "min_height"
    | "max_height"
    | "vertical"
    | "horizontal"
    | "sticky"
    | "grid_columns"
    | "grid_rows"
    | "row_gap"
    | "column_gap"
    | "titlebar_safe_area"
    | "anchor_width"
    | "open"
    | "chrome" => true
    _ => false
  }
}

///|
fn is_layout_content_prop(key : String) -> Bool {
  match key {
    "text"
    | "title"
    | "value"
    | "placeholder"
    | "symbol"
    | "image_source"
    | "image_fit"
    | "checked"
    | "items"
    | "text_role"
    | "font_size"
    | "font_weight"
    | "custom:__rich_runs"
    | "custom:__rich_resolved"
    | "chrome" => true
    _ => false
  }
}

///|
fn[Node] leaf_context_text(live : HostNode[Node]) -> String {
  match live.props.get("text") {
    Some(Text(s)) => s
    _ =>
      match live.props.get("title") {
        Some(Title(s)) => s
        _ =>
          match live.props.get("value") {
            Some(Value(s)) => s
            _ =>
              match live.props.get("placeholder") {
                Some(Placeholder(s)) => s
                _ =>
                  match live.props.get("symbol") {
                    Some(Symbol(s)) => s
                    _ => ""
                  }
              }
          }
      }
  }
}

///|
fn[Node] attach_layout_node(
  engine : LayoutEngine[Node],
  live : HostNode[Node],
) -> Unit {
  let lid = if live.kind.is_container() && live.kind != Popover {
    engine.tree.new_leaf(@Taffy.LayoutStyle::default())
  } else {
    engine.tree.new_leaf_with_context(
      @Taffy.LayoutStyle::default(),
      @Taffy.LeafContext::new(text=leaf_context_text(live)),
    )
  }
  engine.tree.set_tag(lid, live.id.reinterpret_as_uint())
  live.layout_id = Some(lid)
  engine.node_by_layout.set(lid, live)
  engine.node_by_id[live.id] = live
  if live.kind == Grid || live.kind == ZStack {
    engine.post_adjust_node_count += 1
  }
  if live.kind == Scroll || live.kind == Popover {
    let sub_id = engine.tree.new_leaf(@Taffy.LayoutStyle::default())
    live.sub_layout_id = Some(sub_id)
  }
  live.style_dirty = true
  live.content_dirty = true
  mark_node_layout_dirty(live)
  engine.needs_layout = true
}

///|
fn[Node] detach_layout_node(
  engine : LayoutEngine[Node],
  live : HostNode[Node],
) -> Unit {
  if !engine.active_frame_anims.is_empty() {
    engine.active_frame_anims.remove(live.id)
  }
  engine.node_by_id.remove(live.id)
  if (live.kind == Grid || live.kind == ZStack) &&
    engine.post_adjust_node_count > 0 {
    engine.post_adjust_node_count -= 1
  }
  match live.sub_layout_id {
    Some(sid) => {
      engine.tree.remove(sid)
      live.sub_layout_id = None
    }
    None => ()
  }
  match live.layout_id {
    Some(lid) => {
      engine.node_by_layout.remove(lid)
      engine.tree.remove(lid)
      live.layout_id = None
    }
    None => ()
  }
  live.last_frame = None
  live.last_parent_ox = 0.0 / 0.0
  live.last_parent_oy = 0.0 / 0.0
  live.last_self_ox = 0.0 / 0.0
  live.last_self_oy = 0.0 / 0.0
  live.last_scroll_size = None
  live.last_scroll_inner_w = -1.0
  live.last_scroll_inner_h = -1.0
  live.last_scroll_safe_insets = None
  live.last_scroll_scale = 0.0
  live.last_popover_size = None
  clear_leaf_measure_cache(live)
  live.leaf_baseline_cache = None
  engine.children_dirty = true
  engine.needs_layout = true
}

///|
fn[Node] sync_layout_children(
  engine : LayoutEngine[Node],
  parent_lid : @Taffy.NodeId,
  children : Array[HostNode[Node]],
) -> Unit {
  let next_ids : Array[@Taffy.NodeId] = Array(capacity=children.length())
  for c in children {
    match c.layout_id {
      Some(cid) => next_ids.push(cid)
      None => ()
    }
  }
  let prev_ids = engine.tree.children(parent_lid)
  let mut same = prev_ids.length() == next_ids.length()
  if same {
    for i in 0..<next_ids.length() {
      if prev_ids[i] != next_ids[i] {
        same = false
        break
      }
    }
  }
  if !same {
    engine.tree.set_children(parent_lid, next_ids)
    engine.needs_layout = true
  }
}

///|
fn map_grid_tracks(
  tracks : Array[@UiHostCore.GridTrack],
) -> Array[@Taffy.GridTrackSize] {
  let out : Array[@Taffy.GridTrackSize] = Array(capacity=tracks.length())
  for t in tracks {
    match t {
      Px(v) => out.push(@Taffy.GridTrackSize::length(v))
      Fr(v) => out.push(@Taffy.GridTrackSize::fr(v))
      Percent(v) => out.push(@Taffy.GridTrackSize::percent(v))
      Auto => out.push(@Taffy.GridTrackSize::auto())
      MinMaxPxFr(min_px, max_fr) =>
        out.push(@Taffy.GridTrackSize::minmax(Length(min_px), Fr(max_fr)))
    }
  }
  out
}

///|
/// Lower a node without a pre-resolved Fabric `class`/`chrome` style through
/// `base_patch_from_legacy_props` + `@FabricStyle.to_taffy_style` so there is
/// only ONE Taffy lowering pipeline across styled and unstyled nodes.
let default_leaf_taffy_style : @Taffy.LayoutStyle = {
  ..@Taffy.LayoutStyle::default(),
  min_width: Length(0.0),
  min_height: Length(0.0),
  flex_shrink: 0.0,
}

///|
fn[Node] fabric_base_layout(live : HostNode[Node]) -> @Taffy.LayoutStyle {
  let props = live.props
  if !live.kind.is_container() &&
    live.kind != Divider &&
    live.kind != Spacer &&
    live.kind != Popover &&
    props.length() <= 2 {
    let mut has_layout_prop = false
    for k, _ in props {
      if k != "text" &&
        k != "title" &&
        k != "value" &&
        k != "placeholder" &&
        k != "symbol" &&
        k != "testid" {
        has_layout_prop = true
        break
      }
    }
    if !has_layout_prop {
      return default_leaf_taffy_style
    }
  }
  let base = @FabricStyle.to_taffy_style(
    @Tailwind.ResolvedStyle::default(),
    base_patch?=base_patch_from_legacy_props(live.kind, props),
    default_row=default_row_for_kind(live.kind, props),
  )
  let mut display = base.display
  let mut width = base.width
  let mut height = base.height
  let mut flex_grow = base.flex_grow
  let mut align_self = base.align_self
  let mut align_content = base.align_content
  let mut grid_template_columns = base.grid_template_columns
  let mut grid_template_rows = base.grid_template_rows
  if live.kind == Popover {
    width = match props.get("anchor_width") {
      Some(AnchorWidth(v)) => Length(v)
      _ => Auto
    }
    height = Auto
  } else {
    if props.get("width") is Some(Width(v)) {
      width = Length(v)
    } else if live.kind.is_container() && props.contains("max_width") {
      width = Percent(1.0)
    }
    if props.get("height") is Some(Height(v)) {
      height = Length(v)
    }
  }
  if live.kind == Spacer &&
    !props.contains("flex_grow") &&
    !props.contains("grow") {
    flex_grow = 1.0
  }
  if live.kind == Grid {
    display = Grid
    grid_template_columns = match props.get("grid_columns") {
      Some(GridColumns(cols)) => map_grid_tracks(cols)
      _ => []
    }
    grid_template_rows = match props.get("grid_rows") {
      Some(GridRows(rows)) => map_grid_tracks(rows)
      _ => []
    }
    align_content = base.justify_content
  } else if live.kind == Divider {
    let is_vert = props.get("vertical") is Some(Vertical(true))
    if is_vert {
      if !props.contains("width") {
        width = Length(1.0)
      }
    } else if !props.contains("height") {
      height = Length(1.0)
    }
    align_self = Some(Stretch)
  }
  let min_width = if base.min_width == Auto {
    @Taffy.Dimension::Length(0.0)
  } else {
    base.min_width
  }
  let min_height = if base.min_height == Auto {
    @Taffy.Dimension::Length(0.0)
  } else {
    base.min_height
  }
  {
    ..base,
    display,
    width,
    height,
    min_width,
    min_height,
    flex_grow,
    align_self,
    align_content,
    grid_template_columns,
    grid_template_rows,
  }
}

///|
fn[Node] build_layout_style(
  live : HostNode[Node],
  parent_kind : @UiHostCore.NativeKind,
  parent_is_row : Bool,
  parent_align : @UiHostCore.Align,
  parent_pad : @Taffy.Edges,
  parent_main_definite : Bool,
  safe_insets : @UiHostCore.Insets,
) -> @Taffy.LayoutStyle {
  let base_style = match live.resolved_layout {
    Some(fabric_style) => fabric_style
    None => {
      let st = fabric_base_layout(live)
      let props = live.props
      let has_explicit_main = if parent_is_row {
        if live.kind == Popover {
          props.contains("anchor_width")
        } else {
          props.contains("width")
        }
      } else {
        live.kind != Popover && props.contains("height")
      }
      let flex_basis : @Taffy.Dimension = if st.flex_grow > 0.0 &&
        !has_explicit_main &&
        parent_main_definite &&
        parent_kind != Scroll &&
        parent_kind != Grid &&
        parent_kind != ZStack &&
        live.kind != Spacer {
        Length(0.0)
      } else {
        st.flex_basis
      }
      let flex_shrink : Double = match props.get("flex_shrink") {
        Some(FlexShrink(v)) => v
        _ =>
          if live.kind == Spacer || live.kind == Divider {
            0.0
          } else if st.flex_grow > 0.0 && parent_main_definite {
            1.0
          } else {
            0.0
          }
      }
      { ..st, flex_basis, flex_shrink, }
    }
  }
  let use_safe = live.props.get("titlebar_safe_area")
    is Some(TitlebarSafeArea(true))
  let mut need_copy = false
  let mut padding = base_style.padding
  if live.kind == Scroll || live.kind == Popover {
    padding = @Taffy.Edges::zero()
    need_copy = true
  } else if use_safe {
    padding = {
      top: base_style.padding.top + safe_insets.top,
      right: base_style.padding.right + safe_insets.right,
      bottom: base_style.padding.bottom + safe_insets.bottom,
      left: base_style.padding.left + safe_insets.left,
    }
    need_copy = true
  }
  let mut position = base_style.position
  let mut inset = base_style.inset
  if parent_kind == ZStack && base_style.position != Absolute {
    inset = match parent_align {
      Stretch =>
        {
          top: Length(parent_pad.top),
          right: Length(parent_pad.right),
          bottom: Length(parent_pad.bottom),
          left: Length(parent_pad.left),
        }
      Start | Center =>
        {
          top: Length(parent_pad.top),
          right: Auto,
          bottom: Auto,
          left: Length(parent_pad.left),
        }
      End =>
        {
          top: Auto,
          right: Length(parent_pad.right),
          bottom: Length(parent_pad.bottom),
          left: Auto,
        }
    }
    position = Absolute
    need_copy = true
  }
  if need_copy {
    { ..base_style, padding, position, inset, }
  } else {
    base_style
  }
}

///|
#inline(never)
fn resolved_layout_container_info(
  rl : @Taffy.LayoutStyle,
  use_safe : Bool,
  safe_insets : @UiHostCore.Insets,
) -> (Bool, Bool, Bool, @UiHostCore.Align, @Taffy.Edges) {
  let has_w = rl.width != Auto || rl.max_width != Auto
  let has_h = rl.height != Auto
  let is_row = rl.flex_direction == Row || rl.flex_direction == RowReverse
  let align : @UiHostCore.Align = match rl.align_items {
    FlexStart | Start => Start
    Center => Center
    FlexEnd | End => End
    _ => Stretch
  }
  let pad : @Taffy.Edges = if use_safe {
    {
      top: rl.padding.top + safe_insets.top,
      right: rl.padding.right + safe_insets.right,
      bottom: rl.padding.bottom + safe_insets.bottom,
      left: rl.padding.left + safe_insets.left,
    }
  } else {
    rl.padding
  }
  (has_w, has_h, is_row, align, pad)
}

///|
#inline(never)
fn[Node] sync_style_node(
  engine : LayoutEngine[Node],
  live : HostNode[Node],
  parent_kind : @UiHostCore.NativeKind,
  parent_is_row : Bool,
  parent_align : @UiHostCore.Align,
  parent_pad : @Taffy.Edges,
  parent_w_def : Bool,
  parent_h_def : Bool,
  parent_main_def : Bool,
  safe_insets : @UiHostCore.Insets,
  safe_changed : Bool,
  ancestor_changed : Bool,
  force_sync : Bool,
  invalidate_leaf_cache : Bool,
) -> Unit {
  if !force_sync &&
    !invalidate_leaf_cache &&
    !ancestor_changed &&
    !safe_changed &&
    !live.style_dirty &&
    !live.content_dirty &&
    !live.descendant_layout_dirty {
    return
  }
  match live.layout_id {
    Some(lid) => {
      let needs_style_update = live.style_dirty ||
        ancestor_changed ||
        (safe_changed && live.props.contains("titlebar_safe_area"))
      if needs_style_update {
        let style = build_layout_style(
          live, parent_kind, parent_is_row, parent_align, parent_pad, parent_main_def,
          safe_insets,
        )
        engine.tree.set_style(lid, style)
        live.style_dirty = false
      }
      if live.content_dirty || invalidate_leaf_cache {
        clear_leaf_measure_cache(live)
      }
      if live.content_dirty {
        if !live.kind.is_container() || live.kind == Popover {
          engine.tree.set_node_context(
            lid,
            Some(@Taffy.LeafContext::new(text=leaf_context_text(live))),
          )
        } else if live.kind is Custom(_) {
          engine.tree.mark_dirty(lid)
        }
        live.content_dirty = false
      }
      if live.kind.is_container() &&
        (
          force_sync ||
          invalidate_leaf_cache ||
          needs_style_update ||
          safe_changed ||
          live.descendant_layout_dirty
        ) {
        let use_safe = live.props.get("titlebar_safe_area")
          is Some(TitlebarSafeArea(true))
        let (rl_w, rl_h, base_is_row, my_align, my_pad, has_grow) = match
          live.resolved_layout {
          Some(rl) => {
            let (w, h, r, a, p) = resolved_layout_container_info(
              rl, use_safe, safe_insets,
            )
            (w, h, r, a, p, rl.flex_grow > 0.0)
          }
          None => {
            let cur_style = engine.tree.style(lid)
            let (w, h, r, a, p) = resolved_layout_container_info(
              cur_style, false, safe_insets,
            )
            (w, h, r, a, p, cur_style.flex_grow > 0.0)
          }
        }
        let my_is_row = if live.kind == Scroll && live.resolved_layout is None {
          live.props.get("horizontal") is Some(Horizontal(true))
        } else {
          base_is_row
        }
        let has_w = live.props.contains("width") ||
          live.props.contains("max_width") ||
          rl_w
        let has_h = live.props.contains("height") || rl_h
        let stretches_cross = parent_align == Stretch
        let my_w_def = if live.kind == Scroll {
          let horiz = match live.props.get("horizontal") {
            Some(Horizontal(true)) => true
            _ => false
          }
          !horiz && (has_w || parent_w_def)
        } else if live.kind == Popover {
          has_w
        } else if parent_is_row {
          has_w || (has_grow && parent_w_def)
        } else {
          has_w || (stretches_cross && parent_w_def)
        }
        let my_h_def = if live.kind == Scroll {
          let horiz = match live.props.get("horizontal") {
            Some(Horizontal(true)) => true
            _ => false
          }
          horiz && (has_h || parent_h_def)
        } else if live.kind == Popover {
          false
        } else if parent_is_row {
          has_h || (stretches_cross && parent_h_def)
        } else {
          has_h || (has_grow && parent_h_def)
        }
        sync_styles_tree(
          engine,
          live.children,
          live.kind,
          my_is_row,
          my_align,
          my_pad,
          my_w_def,
          my_h_def,
          safe_insets,
          safe_changed,
          needs_style_update,
          force_sync,
          invalidate_leaf_cache,
        )
      }
    }
    None => ()
  }
}

///|
fn[Node] sync_styles_tree(
  engine : LayoutEngine[Node],
  nodes : Array[HostNode[Node]],
  parent_kind : @UiHostCore.NativeKind,
  parent_is_row : Bool,
  parent_align : @UiHostCore.Align,
  parent_pad : @Taffy.Edges,
  parent_w_def : Bool,
  parent_h_def : Bool,
  safe_insets : @UiHostCore.Insets,
  safe_changed : Bool,
  ancestor_changed : Bool,
  force_sync : Bool,
  invalidate_leaf_cache : Bool,
) -> Unit {
  let parent_main_def = if parent_is_row { parent_w_def } else { parent_h_def }
  for live in nodes {
    sync_style_node(
      engine, live, parent_kind, parent_is_row, parent_align, parent_pad, parent_w_def,
      parent_h_def, parent_main_def, safe_insets, safe_changed, ancestor_changed,
      force_sync, invalidate_leaf_cache,
    )
  }
}

///|
fn clamp_axis(val : Double, min_v : Double?, max_v : Double?) -> Double {
  let mut out = val
  match max_v {
    Some(hi) => if out > hi { out = hi }
    None => ()
  }
  match min_v {
    Some(lo) => if out < lo { out = lo }
    None => ()
  }
  if out < 0.0 {
    0.0
  } else {
    out
  }
}

///|
fn[Node] clear_leaf_measure_cache(live : HostNode[Node]) -> Unit {
  live.lm0_ew = 0.0 / 0.0
  live.lm0_eh = 0.0 / 0.0
  live.lm1_ew = 0.0 / 0.0
  live.lm1_eh = 0.0 / 0.0
  if !live.leaf_measure_cache.is_empty() {
    live.leaf_measure_cache.clear()
  }
  live.leaf_baseline_cache = None
}

///|
#inline
fn[Node] leaf_measure_cache_get(
  live : HostNode[Node],
  ew : Double,
  eh : Double,
) -> (Double, Double)? {
  if live.lm0_ew == ew && live.lm0_eh == eh {
    return Some((live.lm0_w, live.lm0_h))
  }
  if live.lm1_ew == ew && live.lm1_eh == eh {
    return Some((live.lm1_w, live.lm1_h))
  }
  if live.leaf_measure_cache.is_empty() {
    return None
  }
  for e in live.leaf_measure_cache {
    if e.0 == ew && e.1 == eh {
      return Some((e.2, e.3))
    }
  }
  None
}

///|
fn[Node] leaf_measure_cache_put(
  live : HostNode[Node],
  ew : Double,
  eh : Double,
  measured : (Double, Double),
) -> Unit {
  if live.lm0_ew == ew && live.lm0_eh == eh {
    live.lm0_w = measured.0
    live.lm0_h = measured.1
    return
  }
  if live.lm1_ew == ew && live.lm1_eh == eh {
    live.lm1_w = measured.0
    live.lm1_h = measured.1
    return
  }
  if live.lm0_ew.is_nan() {
    live.lm0_ew = ew
    live.lm0_eh = eh
    live.lm0_w = measured.0
    live.lm0_h = measured.1
    return
  }
  if ew == -1.0 && eh == -1.0 {
    let ev_ew = live.lm0_ew
    let ev_eh = live.lm0_eh
    let ev_w = live.lm0_w
    let ev_h = live.lm0_h
    live.lm0_ew = ew
    live.lm0_eh = eh
    live.lm0_w = measured.0
    live.lm0_h = measured.1
    if live.lm1_ew.is_nan() {
      live.lm1_ew = ev_ew
      live.lm1_eh = ev_eh
      live.lm1_w = ev_w
      live.lm1_h = ev_h
      return
    }
    if live.leaf_measure_cache.length() >= 16 {
      ignore(live.leaf_measure_cache.remove(0))
    }
    live.leaf_measure_cache.push((ev_ew, ev_eh, ev_w, ev_h))
    return
  }
  if live.lm1_ew.is_nan() {
    live.lm1_ew = ew
    live.lm1_eh = eh
    live.lm1_w = measured.0
    live.lm1_h = measured.1
    return
  }
  let ev_ew = live.lm1_ew
  let ev_eh = live.lm1_eh
  let ev_w = live.lm1_w
  let ev_h = live.lm1_h
  live.lm1_ew = ew
  live.lm1_eh = eh
  live.lm1_w = measured.0
  live.lm1_h = measured.1
  if live.leaf_measure_cache.length() >= 16 {
    ignore(live.leaf_measure_cache.remove(0))
  }
  live.leaf_measure_cache.push((ev_ew, ev_eh, ev_w, ev_h))
}

///|
#inline(never)
fn[Node] measure_live_node(
  host : @HostDriverCore.HostOps[Node],
  live : HostNode[Node],
  parent_w : Double?,
  parent_h : Double?,
  min_w : Double?,
  max_w : Double?,
  min_h : Double?,
  max_h : Double?,
  pad_w : Double,
  pad_h : Double,
  known_or_styled_w : Double?,
  known_or_styled_h : Double?,
  bypass_cache~ : Bool = false,
) -> @Taffy.LayoutOutput {
  match live.kind {
    Spacer => {
      let w = match known_or_styled_w {
        Some(v) => v
        None => 0.0
      }
      let h = match known_or_styled_h {
        Some(v) => v
        None => 0.0
      }
      @Taffy.LayoutOutput::new(
        width=clamp_axis(w, min_w, max_w),
        height=clamp_axis(h, min_h, max_h),
      )
    }
    Divider => {
      let w = match known_or_styled_w {
        Some(v) => v
        None => 1.0
      }
      let h = match known_or_styled_h {
        Some(v) => v
        None => 1.0
      }
      @Taffy.LayoutOutput::new(
        width=clamp_axis(w, min_w, max_w),
        height=clamp_axis(h, min_h, max_h),
      )
    }
    Scroll => {
      let w = match known_or_styled_w {
        Some(v) => v
        None =>
          match parent_w {
            Some(v) => v
            None =>
              match max_w {
                Some(mw) => mw
                None => pad_w
              }
          }
      }
      let h = match known_or_styled_h {
        Some(v) => v
        None =>
          match parent_h {
            Some(v) => v
            None =>
              match max_h {
                Some(mh) => mh
                None => pad_h
              }
          }
      }
      @Taffy.LayoutOutput::new(
        width=clamp_axis(w, min_w, max_w),
        height=clamp_axis(h, min_h, max_h),
      )
    }
    RefreshControl => {
      let is_refreshing = match live.props.get("checked") {
        Some(Checked(true)) => true
        _ => false
      }
      let w = match known_or_styled_w {
        Some(v) => v
        None =>
          match parent_w {
            Some(v) => v
            None => 0.0
          }
      }
      let h = match known_or_styled_h {
        Some(v) => v
        None => if is_refreshing { 36.0 } else { 0.0 }
      }
      @Taffy.LayoutOutput::new(
        width=clamp_axis(w, min_w, max_w),
        height=clamp_axis(h, min_h, max_h),
      )
    }
    Custom(name) => {
      let (mw, mh) = match (known_or_styled_w, known_or_styled_h) {
        (Some(w), Some(h)) => (w, h)
        _ =>
          match host.custom_views.get(name) {
            Some(spec) if live.children.is_empty() => {
              let ew = match parent_w {
                Some(v) => v.max(0.0)
                None => -1.0
              }
              let eh = match parent_h {
                Some(v) => v.max(0.0)
                None => -1.0
              }
              let found = if bypass_cache {
                None
              } else {
                leaf_measure_cache_get(live, ew, eh)
              }
              match found {
                Some(cached) => cached
                None => {
                  let measured = (spec.measure_leaf)(
                    live.node,
                    parent_w,
                    parent_h,
                  )
                  if !bypass_cache {
                    leaf_measure_cache_put(live, ew, eh, measured)
                  }
                  measured
                }
              }
            }
            _ => (pad_w, pad_h)
          }
      }
      let w = match known_or_styled_w {
        Some(v) => v
        None => mw
      }
      let h = match known_or_styled_h {
        Some(v) => v
        None => mh
      }
      @Taffy.LayoutOutput::new(
        width=clamp_axis(w, min_w, max_w),
        height=clamp_axis(h, min_h, max_h),
      )
    }
    VStack
    | HStack
    | ZStack
    | Grid
    | RowButton
    | Link
    | Form
    | Landmark(_)
    | Root => {
      let w = match known_or_styled_w {
        Some(v) => v
        None => pad_w
      }
      let h = match known_or_styled_h {
        Some(v) => v
        None => pad_h
      }
      @Taffy.LayoutOutput::new(
        width=clamp_axis(w, min_w, max_w),
        height=clamp_axis(h, min_h, max_h),
      )
    }
    _ => {
      let (mw, mh) = match (known_or_styled_w, known_or_styled_h) {
        (Some(w), Some(h)) => (w, h)
        _ => {
          let raw_avail_w : Double? = match known_or_styled_w {
            Some(v) => Some(v)
            None => parent_w
          }
          let eff_avail_w : Double? = match (raw_avail_w, max_w) {
            (Some(a), Some(m)) => Some(if a < m { a } else { m })
            (Some(a), None) => Some(a)
            (None, Some(m)) => Some(m)
            (None, None) => None
          }
          let raw_avail_h : Double? = match known_or_styled_h {
            Some(v) => Some(v)
            None => parent_h
          }
          let eff_avail_h : Double? = match (raw_avail_h, max_h) {
            (Some(a), Some(m)) => Some(if a < m { a } else { m })
            (Some(a), None) => Some(a)
            (None, Some(m)) => Some(m)
            (None, None) => None
          }
          let ew = match eff_avail_w {
            Some(v) => v.max(0.0)
            None => -1.0
          }
          let eh = match eff_avail_h {
            Some(v) => v.max(0.0)
            None => -1.0
          }
          let mut found = if bypass_cache {
            None
          } else {
            leaf_measure_cache_get(live, ew, eh)
          }
          // Text leaves: Taffy probes each leaf with several available sizes
          // per pass (content sizing, then the row's resolved cross size,
          // then the final placement), so an exact (w, h) key misses on every
          // probe. Text that fits the probe box measures the same as
          // unconstrained (no wrap, no clamp), so measure max-content once per
          // content epoch (cached under (-1, -1)) and answer every probe that
          // can hold it; narrower probes still measure with their constraint.
          if !bypass_cache &&
            found is None &&
            live.kind is (Label | Paragraph | Heading(_)) {
            let (iw, ih) = match leaf_measure_cache_get(live, -1.0, -1.0) {
              Some(m) => m
              None => {
                let m = (host.measure_leaf)(live.node, None, None)
                leaf_measure_cache_put(live, -1.0, -1.0, m)
                m
              }
            }
            if (ew < 0.0 || ew >= iw) && (eh < 0.0 || eh >= ih) {
              found = Some((iw, ih))
            }
          }
          match found {
            Some(cached) => cached
            None => {
              let measured = (host.measure_leaf)(
                live.node,
                eff_avail_w,
                eff_avail_h,
              )
              if !bypass_cache {
                leaf_measure_cache_put(live, ew, eh, measured)
              }
              measured
            }
          }
        }
      }
      let w = match known_or_styled_w {
        Some(v) => v
        None => mw
      }
      let h = match known_or_styled_h {
        Some(v) => v
        None => mh
      }
      let baseline = if bypass_cache {
        (host.leaf_baseline)(live.node)
      } else {
        match live.leaf_baseline_cache {
          Some(b) => b
          None => {
            let b = (host.leaf_baseline)(live.node)
            live.leaf_baseline_cache = Some(b)
            b
          }
        }
      }
      @Taffy.LayoutOutput::new(
        width=clamp_axis(w, min_w, max_w),
        height=clamp_axis(h, min_h, max_h),
      ).with_first_baseline(baseline)
    }
  }
}

///|
fn[Node] make_measure_fn(
  host : @HostDriverCore.HostOps[Node],
  engine : LayoutEngine[Node],
) -> (
  @Taffy.LayoutInput,
  @Taffy.NodeId,
  @Taffy.LeafContext?,
  @Taffy.LayoutStyle,
) -> @Taffy.LayoutOutput {
  fn(
    input : @Taffy.LayoutInput,
    lid : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    let parent_w = @Taffy.flex_available_definite(input.available.width)
    let parent_h = @Taffy.flex_available_definite(input.available.height)
    let styled_w = @Taffy.flex_resolve_dimension(style.width, parent_w)
    let styled_h = @Taffy.flex_resolve_dimension(style.height, parent_h)
    let min_w = @Taffy.flex_resolve_dimension(style.min_width, parent_w)
    let max_w = @Taffy.flex_resolve_dimension(style.max_width, parent_w)
    let min_h = @Taffy.flex_resolve_dimension(style.min_height, parent_h)
    let max_h = @Taffy.flex_resolve_dimension(style.max_height, parent_h)
    let pad_w = style.padding.horizontal()
    let pad_h = style.padding.vertical()
    let known_or_styled_w : Double? = match input.known_width {
      Some(v) => Some(v)
      None => styled_w
    }
    let known_or_styled_h : Double? = match input.known_height {
      Some(v) => Some(v)
      None => styled_h
    }
    match engine.node_by_layout.get(lid) {
      None => {
        let w = match known_or_styled_w {
          Some(v) => v
          None => pad_w
        }
        let h = match known_or_styled_h {
          Some(v) => v
          None => pad_h
        }
        @Taffy.LayoutOutput::new(
          width=clamp_axis(w, min_w, max_w),
          height=clamp_axis(h, min_h, max_h),
        )
      }
      Some(live) =>
        measure_live_node(
          host, live, parent_w, parent_h, min_w, max_w, min_h, max_h, pad_w, pad_h,
          known_or_styled_w, known_or_styled_h,
        )
    }
  }
}

///|
#inline(never)
fn[Node] post_adjust_grid_child(
  engine : LayoutEngine[Node],
  child : HostNode[Node],
  measure_fn : (
    @Taffy.LayoutInput,
    @Taffy.NodeId,
    @Taffy.LeafContext?,
    @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput,
) -> Unit {
  match child.layout_id {
    Some(cid) =>
      if child.kind.is_container() &&
        child.kind != Scroll &&
        child.kind != Popover &&
        !child.children.is_empty() {
        let cell = engine.tree.unrounded_layout(cid)
        engine.tree.cache_clear(cid)
        ignore(
          engine.tree.compute_child_layout(
            cid,
            @Taffy.LayoutInput::perform_layout_known(
              @Taffy.SizeSpace::definite(width=cell.width, height=cell.height),
              Some(cell.width),
              Some(cell.height),
            ),
            measure_fn,
          ),
        )
        let laid = engine.tree.unrounded_layout(cid)
        engine.tree.set_unrounded_layout(cid, { ..laid, x: cell.x, y: cell.y, })
      }
    None => ()
  }
}

///|
#inline(never)
fn[Node] post_adjust_node(
  engine : LayoutEngine[Node],
  live : HostNode[Node],
  measure_fn : (
    @Taffy.LayoutInput,
    @Taffy.NodeId,
    @Taffy.LeafContext?,
    @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput,
  force~ : Bool = false,
) -> Unit {
  match live.layout_id {
    Some(lid) => {
      if !force && !engine.tree.stale(lid) && !live.descendant_layout_dirty {
        return
      }
      if live.kind == Grid {
        // Re-layout container children inside Grid cells using the real host measurer.
        for child in live.children {
          post_adjust_grid_child(engine, child, measure_fn)
        }
      } else if live.kind == ZStack {
        match live.props.get("align") {
          Some(Align(Center)) => {
            let zbox = engine.tree.unrounded_layout(lid)
            let pad = engine.tree.style(lid).padding
            let inner_w = (zbox.width - pad.horizontal()).max(0.0)
            let inner_h = (zbox.height - pad.vertical()).max(0.0)
            for child in live.children {
              match child.layout_id {
                Some(cid) => {
                  let cb = engine.tree.unrounded_layout(cid)
                  engine.tree.set_unrounded_layout(cid, {
                    ..cb,
                    x: pad.left + (inner_w - cb.width) / 2.0,
                    y: pad.top + (inner_h - cb.height) / 2.0,
                  })
                }
                None => ()
              }
            }
          }
          _ => ()
        }
      }
      if live.kind != Scroll && live.kind != Popover {
        post_adjust_tree(engine, live.children, measure_fn, force~)
      }
    }
    None => ()
  }
}

///|
fn[Node] post_adjust_tree(
  engine : LayoutEngine[Node],
  nodes : Array[HostNode[Node]],
  measure_fn : (
    @Taffy.LayoutInput,
    @Taffy.NodeId,
    @Taffy.LeafContext?,
    @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput,
  force~ : Bool = false,
) -> Unit {
  if engine.post_adjust_node_count <= 0 {
    return
  }
  for live in nodes {
    post_adjust_node(engine, live, measure_fn, force~)
  }
}

///|
fn[Node] parent_unrounded_origin(
  engine : LayoutEngine[Node],
  lid : @Taffy.NodeId,
) -> (Double, Double) {
  let mut ox = 0.0
  let mut oy = 0.0
  let mut at = engine.tree.parent(lid)
  while at is Some(cur) {
    let b = engine.tree.unrounded_layout(cur)
    ox += b.x
    oy += b.y
    at = engine.tree.parent(cur)
  }
  (ox, oy)
}

///|
/// Return the root-space screen origin `(ax, ay)` of `live`'s parent, accounting
/// for both layout frames and any ancestor `Scroll` viewport offsets.
fn[Node] parent_screen_origin(live : HostNode[Node]) -> (Double, Double) {
  let mut ax = 0.0
  let mut ay = 0.0
  let mut at = live.parent
  while at is Some(p) {
    if p.id == 0 {
      break
    }
    if p.kind == Scroll {
      ax -= p.scroll_offset_x
      ay -= p.scroll_offset_y
    }
    match p.last_frame {
      Some(f) => {
        ax += f.x
        ay += f.y
      }
      None => ()
    }
    at = p.parent
  }
  (ax, ay)
}

///|
fn[Node] parent_abs_origin(live : HostNode[Node]) -> (Double, Double) {
  let mut ax = 0.0
  let mut ay = 0.0
  let mut at = live.parent
  while at is Some(p) {
    if p.id == 0 {
      break
    }
    match p.last_frame {
      Some(f) => {
        ax += f.x
        ay += f.y
      }
      None => ()
    }
    at = p.parent
  }
  (ax, ay)
}

///|
fn[Node] apply_rounded_frames_direct(
  host : @HostDriverCore.HostOps[Node],
  engine : LayoutEngine[Node],
  nodes : Array[HostNode[Node]],
  parent_unrounded_x : Double,
  parent_unrounded_y : Double,
  parent_abs_x : Double,
  parent_abs_y : Double,
  vw : Double,
  vh : Double,
  scale : Double,
  safe_insets : @UiHostCore.Insets,
  layout_anim : @UiHostCore.LayoutAnimationConfig?,
  measure_fn : (
    @Taffy.LayoutInput,
    @Taffy.NodeId,
    @Taffy.LeafContext?,
    @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput,
  force_emit : Bool,
) -> Unit {
  for live in nodes {
    match live.layout_id {
      Some(lid) => {
        let origin_same = !live.last_parent_ox.is_nan() &&
          @Taffy.same_snap(
            live.last_parent_ox,
            live.last_parent_oy,
            parent_unrounded_x,
            parent_unrounded_y,
            scale,
          )
        let needs_report = (live.has_events || live.layout_listener is Some(_)) &&
          live.last_reported_layout is None
        let sub_stale = match live.sub_layout_id {
          Some(sid) => engine.tree.dirty(sid) || engine.tree.stale(sid)
          None => false
        }
        // G-01 fast path: skip clean subtrees whose Taffy state, origin snap,
        // sub-layout root, and descendant dirty bits are all unchanged.
        if !force_emit &&
          origin_same &&
          live.last_frame is Some(_) &&
          !needs_report &&
          !sub_stale &&
          !engine.tree.stale(lid) &&
          !live.descendant_layout_dirty {
          continue
        }
        let had_desc_dirty = live.descendant_layout_dirty
        live.descendant_layout_dirty = false
        let raw = engine.tree.unrounded_layout(lid)
        let is_text_leaf = engine.tree.child_count(lid) == 0 &&
          engine.tree.get_node_context(lid) is Some(_)
        let (bx, by, bw, bh) = if !(scale > 0.0) {
          (raw.x, raw.y, raw.width, raw.height)
        } else if is_text_leaf {
          let abs_rx = parent_unrounded_x + raw.x
          let abs_ry = parent_unrounded_y + raw.y
          (
            ui_snap_pixel_floor(raw.x, scale) / scale,
            ui_snap_pixel_floor(raw.y, scale) / scale,
            ui_text_pixel_span(abs_rx, raw.width, scale),
            ui_text_pixel_span(abs_ry, raw.height, scale),
          )
        } else {
          let abs_rx = parent_unrounded_x + raw.x
          let abs_ry = parent_unrounded_y + raw.y
          (
            @Taffy.span(parent_unrounded_x, abs_rx, scale),
            @Taffy.span(parent_unrounded_y, abs_ry, scale),
            @Taffy.span(abs_rx, abs_rx + raw.width, scale),
            @Taffy.span(abs_ry, abs_ry + raw.height, scale),
          )
        }
        live.last_parent_ox = parent_unrounded_x
        live.last_parent_oy = parent_unrounded_y
        let prev_saved_frame = live.last_frame
        let frame_changed = match prev_saved_frame {
          Some(pf) => pf.x != bx || pf.y != by || pf.w != bw || pf.h != bh
          None => true
        }
        let mut cached_next_frame : @Taffy.Rect? = None
        let natural_same = match live.natural_frame {
          Some(nf) => nf.x == bx && nf.y == by && nf.w == bw && nf.h == bh
          None => false
        }
        if !natural_same {
          if !frame_changed {
            live.natural_frame = prev_saved_frame
          } else {
            let nf = @Taffy.Rect::new(x=bx, y=by, w=bw, h=bh)
            cached_next_frame = Some(nf)
            live.natural_frame = cached_next_frame
          }
        }
        if live.has_events || live.layout_listener is Some(_) {
          let report_same = match live.last_reported_layout {
            Some(lr) => lr.x == bx && lr.y == by && lr.w == bw && lr.h == bh
            None => false
          }
          if !report_same {
            let rf = match cached_next_frame {
              Some(f) => f
              None => {
                let f = @Taffy.Rect::new(x=bx, y=by, w=bw, h=bh)
                cached_next_frame = Some(f)
                f
              }
            }
            live.last_reported_layout = Some(rf)
            engine.pending_layout_reports.push((live, rf))
          }
        }
        if frame_changed {
          let next_frame = match cached_next_frame {
            Some(f) => f
            None => {
              let f = @Taffy.Rect::new(x=bx, y=by, w=bw, h=bh)
              cached_next_frame = Some(f)
              f
            }
          }
          let is_first_frame = prev_saved_frame is None
          let mut prev_frame = if !engine.active_frame_anims.is_empty() {
            match engine.active_frame_anims.get(live.id) {
              Some(existing) => Some(sample_frame_anim(existing, scale))
              None => prev_saved_frame
            }
          } else {
            prev_saved_frame
          }
          let mut matched_tr : @UiHostCore.AnimTransition? = None
          if is_first_frame &&
            !engine.reduce_motion &&
            !engine.matched_exits.is_empty() {
            match node_matched_geometry_spec(live.props) {
              Some((gid, mtr_opt)) =>
                match engine.matched_exits.get(gid) {
                  Some(root_rect) => {
                    engine.matched_exits.remove(gid)
                    let (scr_x, scr_y) = parent_screen_origin(live)
                    prev_frame = Some(
                      @Taffy.Rect::new(
                        x=root_rect.x - scr_x,
                        y=root_rect.y - scr_y,
                        w=root_rect.w,
                        h=root_rect.h,
                      ),
                    )
                    let fallback_tr = resolve_node_frame_transition(
                      engine, live, layout_anim,
                    ).unwrap_or(
                      @UiHostCore.anim_timing(duration_ms=200.0, easing=EaseOut),
                    )
                    matched_tr = Some(mtr_opt.unwrap_or(fallback_tr))
                  }
                  None => ()
                }
              None => ()
            }
          }
          live.last_frame = Some(next_frame)
          let is_tiny_delta = match prev_frame {
            Some(from) =>
              if matched_tr is Some(_) {
                from.x == bx && from.y == by && from.w == bw && from.h == bh
              } else {
                (bx - from.x).abs() <= 4.0 &&
                (by - from.y).abs() <= 4.0 &&
                bw == from.w &&
                bh == from.h
              }
            None => true
          }
          let has_any_tx_source = live.has_layout_transition_prop ||
            layout_anim is Some(_) ||
            engine.pending_tx_anim is Some(_) ||
            (match live.committed_visuals {
              Some(vis) => vis.transition_layout
              None => false
            })
          let eff_tr = match matched_tr {
            Some(tr) => Some(tr)
            None =>
              if has_any_tx_source {
                resolve_node_frame_transition(engine, live, layout_anim)
              } else {
                None
              }
          }
          match (host.motion, eff_tr, prev_frame) {
            (Some(m), Some(tr), Some(from)) if !is_tiny_delta => {
              if !engine.active_frame_anims.is_empty() {
                engine.active_frame_anims.remove(live.id)
              }
              apply_node_frame(host, live, bx, by, bw, bh)
              (m.animate_frame)(
                live.node,
                sanitize_rect(from),
                sanitize_rect(next_frame),
                tr,
              )
            }
            (None, Some(tr), Some(from)) if !is_tiny_delta =>
              match tr.to_layout_config() {
                Some(cfg) if cfg.duration_ms > 0.0 =>
                  engine.active_frame_anims[live.id] = {
                    live,
                    from,
                    to: next_frame,
                    elapsed_ms: 0.0,
                    duration_ms: cfg.duration_ms,
                    easing: cfg.easing,
                  }
                _ => {
                  if !engine.active_frame_anims.is_empty() {
                    engine.active_frame_anims.remove(live.id)
                  }
                  apply_node_frame(host, live, bx, by, bw, bh)
                }
              }
            _ => {
              if !engine.active_frame_anims.is_empty() {
                engine.active_frame_anims.remove(live.id)
              }
              apply_node_frame(host, live, bx, by, bw, bh)
              if is_first_frame && matched_tr is None && !engine.reduce_motion {
                match (host.motion, node_presence_enter_spec(live.props)) {
                  (Some(m), Some((fx, ptr_opt))) => {
                    let enter_tr = ptr_opt.unwrap_or(
                      (if has_any_tx_source {
                        resolve_node_frame_transition(engine, live, layout_anim)
                      } else {
                        None
                      }).unwrap_or(
                        @UiHostCore.anim_timing(
                          duration_ms=200.0,
                          easing=EaseOut,
                        ),
                      ),
                    )
                    (m.animate_presence_enter)(live.node, fx, enter_tr)
                  }
                  _ => ()
                }
              }
            }
          }
        }
        engine.tree.emitted(lid)
        let child_unrounded_x = parent_unrounded_x + raw.x
        let child_unrounded_y = parent_unrounded_y + raw.y
        let self_origin_shifted = live.last_self_ox.is_nan() ||
          !@Taffy.same_snap(
            live.last_self_ox,
            live.last_self_oy,
            child_unrounded_x,
            child_unrounded_y,
            scale,
          )
        live.last_self_ox = child_unrounded_x
        live.last_self_oy = child_unrounded_y
        let abs_x = parent_abs_x + bx
        let abs_y = parent_abs_y + by
        let child_force_emit = force_emit || self_origin_shifted
        let is_display_none = match live.resolved_layout {
          Some(rl) => rl.display == DisplayNone
          None => false
        }
        if !is_display_none {
          if live.kind == Scroll {
            let scroll_needs = child_force_emit ||
              frame_changed ||
              sub_stale ||
              had_desc_dirty ||
              live.last_scroll_size is None
            if scroll_needs {
              layout_scroll_subpass(
                host,
                engine,
                live,
                bw,
                bh,
                abs_x,
                abs_y,
                vw,
                vh,
                scale,
                safe_insets,
                layout_anim,
                measure_fn,
                force_emit=child_force_emit || frame_changed,
                origin_shifted=child_force_emit,
                sub_stale~,
                had_desc_dirty~,
              )
            }
          } else if live.kind == Popover {
            let pop_needs = child_force_emit ||
              frame_changed ||
              sub_stale ||
              had_desc_dirty ||
              live.last_popover_size is None
            if pop_needs {
              layout_popover_subpass(
                host,
                engine,
                live,
                @Taffy.Rect::new(x=abs_x, y=abs_y, w=bw, h=bh),
                vw,
                vh,
                scale,
                safe_insets,
                layout_anim,
                measure_fn,
                force_emit=child_force_emit || frame_changed,
              )
            }
          } else if live.kind.is_container() && !live.children.is_empty() {
            apply_rounded_frames_direct(
              host,
              engine,
              live.children,
              child_unrounded_x,
              child_unrounded_y,
              abs_x,
              abs_y,
              vw,
              vh,
              scale,
              safe_insets,
              layout_anim,
              measure_fn,
              child_force_emit,
            )
          }
        }
      }
      None => ()
    }
  }
}

///|
/// Pin direct `Sticky(true)` section-header children of a `Scroll` container to the
/// viewport start edge (with smooth push-off when the next sticky header approaches)
/// and raise pinned headers to the top of the scroll container's z-order.
fn[Node] apply_scroll_sticky_headers(
  host : @HostDriverCore.HostOps[Node],
  scroll_live : HostNode[Node],
  scale : Double,
) -> Unit {
  if scroll_live.kind != Scroll ||
    scroll_live.disposed ||
    scroll_live.sticky_child_count <= 0 {
    return
  }
  let horizontal = match scroll_live.props.get("horizontal") {
    Some(Horizontal(true)) => true
    _ => false
  }
  let sticky_items : Array[(HostNode[Node], @Taffy.Rect)] = []
  for child in scroll_live.children {
    match (child.props.get("sticky"), child.natural_frame) {
      (Some(Sticky(true)), Some(nat)) => sticky_items.push((child, nat))
      _ => ()
    }
  }
  if sticky_items.is_empty() {
    return
  }
  let scroll_pos = if horizontal {
    scroll_live.scroll_offset_x.max(0.0)
  } else {
    scroll_live.scroll_offset_y.max(0.0)
  }
  let count = sticky_items.length()
  for i in 0..<count {
    let (child, nat) = sticky_items[i]
    let (nat_start, nat_size) = if horizontal {
      (nat.x, nat.w)
    } else {
      (nat.y, nat.h)
    }
    let next_nat_pos : Double? = if i + 1 < count {
      let next_nat = sticky_items[i + 1].1
      Some(if horizontal { next_nat.x } else { next_nat.y })
    } else {
      None
    }
    let desired = if scroll_pos > nat_start {
      let clamped = match next_nat_pos {
        Some(n) => scroll_pos.min(n - nat_size)
        None => scroll_pos
      }
      @Taffy.round_points_to_device(clamped.max(nat_start), scale)
    } else {
      nat_start
    }
    let next_rect = if horizontal {
      @Taffy.Rect::new(x=desired, y=nat.y, w=nat.w, h=nat.h)
    } else {
      @Taffy.Rect::new(x=nat.x, y=desired, w=nat.w, h=nat.h)
    }
    if child.last_frame != Some(next_rect) {
      child.last_frame = Some(next_rect)
      apply_node_frame(
        host,
        child,
        next_rect.x,
        next_rect.y,
        next_rect.w,
        next_rect.h,
      )
    }
    if desired > nat_start {
      if !child.sticky_pinned || scroll_live.z_order_dirty {
        (host.bring_to_front)(scroll_live.node, child.node)
        if scroll_live.has_custom_z_order {
          let ord = scroll_live.native_child_order
          let mut idx = -1
          for k in 0..<ord.length() {
            if ord[k] == child.id {
              idx = k
              break
            }
          }
          if idx >= 0 && idx < ord.length() - 1 {
            ignore(ord.remove(idx))
            ord.push(child.id)
          }
        }
        child.sticky_pinned = true
      }
    } else {
      child.sticky_pinned = false
    }
  }
}

///|
fn[Node] subtree_has_open_popover(live : HostNode[Node]) -> Bool {
  for child in live.children {
    if child.disposed {
      continue
    }
    if child.kind == Popover {
      if child.props.get("open") is Some(Open(true)) {
        return true
      }
      continue
    }
    if !child.children.is_empty() && subtree_has_open_popover(child) {
      return true
    }
  }
  false
}

///|
fn[Node] layout_scroll_subpass(
  host : @HostDriverCore.HostOps[Node],
  engine : LayoutEngine[Node],
  live : HostNode[Node],
  inner_w : Double,
  inner_h : Double,
  abs_x : Double,
  abs_y : Double,
  vw : Double,
  vh : Double,
  scale : Double,
  safe_insets : @UiHostCore.Insets,
  layout_anim : @UiHostCore.LayoutAnimationConfig?,
  measure_fn : (
    @Taffy.LayoutInput,
    @Taffy.NodeId,
    @Taffy.LeafContext?,
    @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput,
  force_emit~ : Bool = false,
  origin_shifted~ : Bool = false,
  sub_stale~ : Bool = true,
  had_desc_dirty~ : Bool = true,
) -> Unit {
  match live.sub_layout_id {
    None => ()
    Some(sub_lid) => {
      let horizontal = match live.props.get("horizontal") {
        Some(Horizontal(true)) => true
        _ =>
          match live.resolved_layout {
            Some(rl) =>
              rl.flex_direction == Row || rl.flex_direction == RowReverse
            None => false
          }
      }
      let use_safe = live.props.get("titlebar_safe_area")
        is Some(TitlebarSafeArea(true))
      let dep_axis_same = if horizontal {
        inner_h == live.last_scroll_inner_h
      } else {
        inner_w == live.last_scroll_inner_w
      }
      let safe_ok = !use_safe ||
        live.last_scroll_safe_insets == Some(safe_insets)
      if dep_axis_same &&
        scale == live.last_scroll_scale &&
        !origin_shifted &&
        !sub_stale &&
        !had_desc_dirty &&
        live.last_scroll_size is Some(_) &&
        safe_ok &&
        !subtree_has_open_popover(live) {
        live.last_scroll_inner_w = inner_w
        live.last_scroll_inner_h = inner_h
        if live.sticky_child_count > 0 {
          apply_scroll_sticky_headers(host, live, scale)
        }
        let sub_raw = engine.tree.unrounded_layout(sub_lid)
        let sub_box = @Taffy.round_box_cumulative(sub_raw, 0.0, 0.0, scale)
        let doc_w = sanitize_frame_size(
          if horizontal {
            inner_w.max(sub_box.width)
          } else {
            sub_box.width
          },
        )
        let doc_h = sanitize_frame_size(inner_h.max(sub_box.height))
        if live.last_scroll_size != Some((doc_w, doc_h)) {
          live.last_scroll_size = Some((doc_w, doc_h))
          (host.set_scroll_content_size)(live.node, doc_w, doc_h)
        }
        return
      }
      let rl = match live.resolved_layout {
        Some(s) => s
        None => fabric_base_layout(live)
      }
      let pad : @Taffy.Edges = if use_safe {
        {
          top: rl.padding.top + safe_insets.top,
          right: rl.padding.right + safe_insets.right,
          bottom: rl.padding.bottom + safe_insets.bottom,
          left: rl.padding.left + safe_insets.left,
        }
      } else {
        rl.padding
      }
      let doc_style : @Taffy.LayoutStyle = {
        ..rl,
        display: if rl.display == DisplayNone {
          Flex
        } else {
          rl.display
        },
        flex_direction: if horizontal {
          if rl.flex_direction == RowReverse {
            RowReverse
          } else {
            Row
          }
        } else if rl.flex_direction == ColumnReverse {
          ColumnReverse
        } else {
          Column
        },
        width: if horizontal {
          Auto
        } else {
          Length(inner_w)
        },
        height: if horizontal {
          Length(inner_h)
        } else {
          Auto
        },
        padding: pad,
        margin: @Taffy.Edges::zero(),
        position: Relative,
      }
      engine.tree.set_style(sub_lid, doc_style)
      let avail : @Taffy.SizeSpace = if horizontal {
        { width: MaxContent, height: Definite(inner_h), }
      } else {
        { width: Definite(inner_w), height: MaxContent, }
      }
      ignore(
        engine.tree.compute_layout_with_measure(sub_lid, avail, measure_fn),
      )
      post_adjust_tree(engine, live.children, measure_fn, force=force_emit)
      apply_rounded_frames_direct(
        host,
        engine,
        live.children,
        0.0,
        0.0,
        abs_x,
        abs_y,
        vw,
        vh,
        scale,
        safe_insets,
        layout_anim,
        measure_fn,
        force_emit,
      )
      engine.tree.emitted(sub_lid)
      apply_scroll_sticky_headers(host, live, scale)
      let sub_raw = engine.tree.unrounded_layout(sub_lid)
      let sub_box = @Taffy.round_box_cumulative(sub_raw, 0.0, 0.0, scale)
      let doc_w = sanitize_frame_size(
        if horizontal {
          inner_w.max(sub_box.width)
        } else {
          sub_box.width
        },
      )
      let doc_h = sanitize_frame_size(inner_h.max(sub_box.height))
      live.last_scroll_inner_w = inner_w
      live.last_scroll_inner_h = inner_h
      live.last_scroll_scale = scale
      live.last_scroll_safe_insets = if use_safe {
        Some(safe_insets)
      } else {
        None
      }
      if live.last_scroll_size != Some((doc_w, doc_h)) {
        live.last_scroll_size = Some((doc_w, doc_h))
        (host.set_scroll_content_size)(live.node, doc_w, doc_h)
      }
    }
  }
}

///|
fn[Node] layout_popover_subpass(
  host : @HostDriverCore.HostOps[Node],
  engine : LayoutEngine[Node],
  live : HostNode[Node],
  anchor_rect : @Taffy.Rect,
  vw : Double,
  vh : Double,
  scale : Double,
  safe_insets : @UiHostCore.Insets,
  layout_anim : @UiHostCore.LayoutAnimationConfig?,
  measure_fn : (
    @Taffy.LayoutInput,
    @Taffy.NodeId,
    @Taffy.LeafContext?,
    @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput,
  force_emit~ : Bool = false,
) -> Unit {
  let is_open = match live.props.get("open") {
    Some(Open(true)) => true
    _ => false
  }
  if !is_open {
    live.last_popover_size = None
    return
  }
  match live.sub_layout_id {
    None => ()
    Some(sub_lid) => {
      let explicit_w : Double? = match live.props.get("width") {
        Some(Width(w)) => Some(w)
        _ =>
          match live.resolved_layout {
            Some(rl) =>
              match rl.width {
                Length(w) => Some(w)
                _ => None
              }
            None => None
          }
      }
      let explicit_h : Double? = match live.props.get("height") {
        Some(Height(h)) => Some(h)
        _ =>
          match live.resolved_layout {
            Some(rl) =>
              match rl.height {
                Length(h) => Some(h)
                _ => None
              }
            None => None
          }
      }
      let rl = match live.resolved_layout {
        Some(s) => s
        None => fabric_base_layout(live)
      }
      let use_safe = live.props.get("titlebar_safe_area")
        is Some(TitlebarSafeArea(true))
      let pad : @Taffy.Edges = if use_safe {
        {
          top: rl.padding.top + safe_insets.top,
          right: rl.padding.right + safe_insets.right,
          bottom: rl.padding.bottom + safe_insets.bottom,
          left: rl.padding.left + safe_insets.left,
        }
      } else {
        rl.padding
      }
      let pop_style : @Taffy.LayoutStyle = {
        ..rl,
        display: if rl.display == DisplayNone {
          Flex
        } else {
          rl.display
        },
        width: match explicit_w {
          Some(w) => Length(w)
          None => Auto
        },
        height: match explicit_h {
          Some(h) => Length(h)
          None => Auto
        },
        padding: pad,
        margin: @Taffy.Edges::zero(),
        position: Relative,
      }
      engine.tree.set_style(sub_lid, pop_style)
      let avail : @Taffy.SizeSpace = {
        width: match explicit_w {
          Some(w) => Definite(w)
          None => MaxContent
        },
        height: MaxContent,
      }
      ignore(
        engine.tree.compute_layout_with_measure(sub_lid, avail, measure_fn),
      )
      post_adjust_tree(engine, live.children, measure_fn, force=force_emit)
      let nat_box = engine.tree.unrounded_layout(sub_lid)
      let natural_w = match explicit_w {
        Some(w) => w
        None => nat_box.width
      }
      let natural_h = match explicit_h {
        Some(h) => h
        None => nat_box.height
      }
      let viewport_rect = @Taffy.Rect::new(x=0.0, y=0.0, w=vw, h=vh)
      let cfg : @TaffyVirtual.OverlayConfig = {
        ..@TaffyVirtual.OverlayConfig::default(),
        placement: OverlayBottom,
        align: OverlayAlignStart,
        offset: 4.0,
        margin: 8.0,
      }
      let placed = @TaffyVirtual.overlay_place_fitted(
        anchor_rect,
        natural_w~,
        natural_h~,
        viewport_rect,
        cfg,
        rtl=false,
      )
      let placed_w = sanitize_frame_size(
        @Taffy.round_points_to_device(
          natural_w.min(placed.available_w).max(0.0),
          scale,
        ),
      )
      let placed_h = sanitize_frame_size(
        @Taffy.round_points_to_device(
          natural_h.min(placed.available_h).max(0.0),
          scale,
        ),
      )
      if placed_w < natural_w || placed_h < natural_h {
        engine.tree.set_style(sub_lid, {
          ..pop_style,
          width: Length(placed_w),
          height: Length(placed_h),
        })
        ignore(
          engine.tree.compute_layout_with_measure(
            sub_lid,
            @Taffy.SizeSpace::definite(width=placed_w, height=placed_h),
            measure_fn,
          ),
        )
        post_adjust_tree(engine, live.children, measure_fn, force=true)
      }
      apply_rounded_frames_direct(
        host,
        engine,
        live.children,
        0.0,
        0.0,
        placed.origin_x,
        placed.origin_y,
        vw,
        vh,
        scale,
        safe_insets,
        layout_anim,
        measure_fn,
        force_emit,
      )
      engine.tree.emitted(sub_lid)
      if live.last_popover_size != Some((placed_w, placed_h)) {
        live.last_popover_size = Some((placed_w, placed_h))
        (host.set_popover_frame)(live.node, placed_w, placed_h)
      }
    }
  }
}

///|
fn[Node] run_layout_pass(
  host : @HostDriverCore.HostOps[Node],
  engine : LayoutEngine[Node],
  root_live : HostNode[Node],
  force~ : Bool = false,
) -> Bool {
  let (vw, vh, scale) = (host.viewport_size)()
  let safe_insets = (host.titlebar_safe_insets)()
  let viewport_changed = vw != engine.last_vw ||
    vh != engine.last_vh ||
    scale != engine.last_scale
  let safe_changed = safe_insets != engine.last_safe_insets
  let scale_changed = scale != engine.last_scale
  if !force &&
    !engine.needs_layout &&
    !viewport_changed &&
    !safe_changed &&
    engine.tree.dirty_boundary_count() == 0 {
    return false
  }
  let was_root_init = engine.root_style_initialized
  let full_pass = force ||
    viewport_changed ||
    safe_changed ||
    scale_changed ||
    engine.caches_poisoned ||
    !was_root_init
  let force_sync_styles = force ||
    safe_changed ||
    scale_changed ||
    !was_root_init
  let force_emit = force || safe_changed || scale_changed || !was_root_init
  engine.layout_pass_count += 1
  engine.last_vw = vw
  engine.last_vh = vh
  engine.last_scale = scale
  engine.last_safe_insets = safe_insets
  engine.needs_layout = false
  let layout_anim = engine.pending_layout_anim
  engine.pending_layout_anim = None
  if full_pass {
    let root_style : @Taffy.LayoutStyle = {
      ..@Taffy.LayoutStyle::default(),
      display: Flex,
      flex_direction: Column,
      align_items: Stretch,
      width: Length(vw),
      height: Length(vh),
    }
    engine.tree.set_style(engine.root_id, root_style)
    engine.tree.cache_clear(engine.root_id)
    engine.root_style_initialized = true
    if force || safe_changed || scale_changed || engine.caches_poisoned {
      let clear_leaves = scale_changed || engine.caches_poisoned
      engine.caches_poisoned = false
      for slot in engine.node_by_layout.slots {
        match slot {
          Some(live) =>
            if live.kind.is_container() {
              match live.layout_id {
                Some(lid) => engine.tree.cache_clear(lid)
                None => ()
              }
              match live.sub_layout_id {
                Some(sid) => engine.tree.cache_clear(sid)
                None => ()
              }
            } else if clear_leaves {
              clear_leaf_measure_cache(live)
              match live.layout_id {
                Some(lid) => engine.tree.cache_clear(lid)
                None => ()
              }
            }
          None => ()
        }
      }
    }
  }
  sync_styles_tree(
    engine,
    root_live.children,
    Root,
    false,
    Stretch,
    @Taffy.Edges::zero(),
    true,
    true,
    safe_insets,
    safe_changed,
    false,
    force_sync_styles,
    scale_changed,
  )
  let measure_fn = make_measure_fn(host, engine)
  // B-P0-01-UIHOST: drain dirty relayout boundaries via `taffy@0.3.11` and emit
  // updated rounded frames for boundary-absorbed subtrees without touching root.
  if !full_pass &&
    engine.tree.dirty_boundary_count() > 0 &&
    !engine.tree.dirty(engine.root_id) {
    let relaid_tags = engine.tree.relayout_boundaries(measure_fn)
    if !engine.tree.dirty(engine.root_id) {
      for tag in relaid_tags {
        let nid = tag.reinterpret_as_int()
        match engine.node_by_id.get(nid) {
          Some(b_live) if !b_live.disposed =>
            match b_live.layout_id {
              Some(b_lid) => {
                post_adjust_node(engine, b_live, measure_fn, force=false)
                let (px, py) = parent_unrounded_origin(engine, b_lid)
                let (ax, ay) = parent_abs_origin(b_live)
                b_live.descendant_layout_dirty = true
                apply_rounded_frames_direct(
                  host,
                  engine,
                  [b_live],
                  px,
                  py,
                  ax,
                  ay,
                  vw,
                  vh,
                  scale,
                  safe_insets,
                  layout_anim,
                  measure_fn,
                  false,
                )
              }
              None => ()
            }
          _ => ()
        }
      }
      if root_live.descendant_layout_dirty {
        root_live.descendant_layout_dirty = false
        apply_rounded_frames_direct(
          host,
          engine,
          root_live.children,
          0.0,
          0.0,
          0.0,
          0.0,
          vw,
          vh,
          scale,
          safe_insets,
          layout_anim,
          measure_fn,
          false,
        )
      }
      engine.pending_tx_anim = None
      engine.matched_exits.clear()
      return !engine.active_frame_anims.is_empty()
    }
  }
  if full_pass || engine.tree.dirty(engine.root_id) {
    ignore(
      engine.tree.compute_layout_with_measure(
        engine.root_id,
        @Taffy.SizeSpace::definite(width=vw, height=vh),
        measure_fn,
      ),
    )
    post_adjust_tree(engine, root_live.children, measure_fn, force=force_emit)
  }
  root_live.descendant_layout_dirty = false
  apply_rounded_frames_direct(
    host,
    engine,
    root_live.children,
    0.0,
    0.0,
    0.0,
    0.0,
    vw,
    vh,
    scale,
    safe_insets,
    layout_anim,
    measure_fn,
    force_emit,
  )
  engine.tree.emitted(engine.root_id)
  engine.pending_tx_anim = None
  engine.matched_exits.clear()
  !engine.active_frame_anims.is_empty()
}

///|
fn[Node] measure_content_size(
  host : @HostDriverCore.HostOps[Node],
  engine : LayoutEngine[Node],
  live_children : Array[HostNode[Node]],
  max_width : Double,
  max_height : Double?,
) -> (Double, Double) {
  let safe_insets = (host.titlebar_safe_insets)()
  let safe_changed = safe_insets != engine.last_safe_insets
  let root_style : @Taffy.LayoutStyle = {
    ..@Taffy.LayoutStyle::default(),
    display: Flex,
    flex_direction: Column,
    align_items: Stretch,
    width: Auto,
    max_width: Length(max_width),
    height: Auto,
    max_height: match max_height {
      Some(mh) => Length(mh)
      None => Auto
    },
  }
  engine.tree.set_style(engine.root_id, root_style)
  engine.tree.cache_clear(engine.root_id)
  for slot in engine.node_by_layout.slots {
    match slot {
      Some(live) =>
        if live.kind.is_container() {
          match live.layout_id {
            Some(lid) => engine.tree.cache_clear(lid)
            None => ()
          }
          match live.sub_layout_id {
            Some(sid) => engine.tree.cache_clear(sid)
            None => ()
          }
        }
      None => ()
    }
  }
  sync_styles_tree(
    engine,
    live_children,
    Root,
    false,
    Stretch,
    @Taffy.Edges::zero(),
    true,
    false,
    safe_insets,
    safe_changed,
    true,
    true,
    false,
  )
  let measure_fn = make_measure_fn(host, engine)
  let avail : @Taffy.SizeSpace = {
    width: MaxContent,
    height: match max_height {
      Some(mh) => Definite(mh)
      None => MaxContent
    },
  }
  let box_ = engine.tree.compute_layout_with_measure(
    engine.root_id,
    avail,
    measure_fn,
  )
  post_adjust_tree(engine, live_children, measure_fn, force=true)
  for slot in engine.node_by_layout.slots {
    match slot {
      Some(live) => live.style_dirty = true
      None => ()
    }
  }
  engine.needs_layout = true
  engine.caches_poisoned = true
  (box_.width.ceil(), box_.height.ceil())
}

///|
/// Resolve a node's layout style read-only for `measure_tree_readonly` (honoring
/// un-flushed Tailwind `class` / `chrome` overrides without mutating `HostNode`).
fn[Node] readonly_layout_style_for(
  style_state : StyleState[Node],
  live : HostNode[Node],
  parent_kind : @UiHostCore.NativeKind,
  parent_is_row : Bool,
  parent_align : @UiHostCore.Align,
  parent_pad : @Taffy.Edges,
  parent_main_definite : Bool,
  safe_insets : @UiHostCore.Insets,
  vw : Double,
  vh : Double,
) -> (@Taffy.LayoutStyle, @Taffy.LayoutStyle?) {
  let effective_resolved : @Taffy.LayoutStyle? = if (
      live.resolved_layout is None ||
      live.node_style_dirty ||
      live.last_style_epoch != style_state.style_epoch
    ) &&
    (!live.class_name.is_empty() || live.chrome_override is Some(_)) {
    let base_inh : @FabricStyle.InheritedContext = {
      ..@FabricStyle.InheritedContext::default(),
      text_color: @TailwindTokens.RgbaColor::transparent(),
      dark: style_state.dark,
      window_active: style_state.window_active,
      reduce_motion: style_state.reduce_motion,
      rtl: style_state.rtl,
      viewport_w: vw,
      viewport_h: vh,
      container_w: vw,
      safe_area: style_state.safe_area,
    }
    let data_attrs : Map[String, String]? = if live.data_state.is_empty() {
      None
    } else {
      Some(Map([("state", live.data_state)]))
    }
    let use_legacy = live.legacy_style_prop_count > 0
    let base_patch = if use_legacy {
      base_patch_from_legacy_props(live.kind, live.props)
    } else {
      None
    }
    let default_align_center = !use_legacy &&
      (live.kind == RowButton || live.kind == Link)
    let resolved = style_state.engine.resolve(
      class_str=live.class_name,
      base_patch?,
      inherited=base_inh,
      states=node_state_mask(live, style_state.window_active, false),
      position=live.last_pos_mask,
      data_attrs?,
      default_chrome=default_chrome_for_kind(live.kind, live.props),
      chrome_override?=live.chrome_override,
      default_row=default_row_for_kind(live.kind, live.props),
      default_align_center~,
    )
    Some(resolved.layout)
  } else {
    live.resolved_layout
  }
  let base_style = match effective_resolved {
    Some(fabric_style) => fabric_style
    None =>
      build_layout_style(
        live, parent_kind, parent_is_row, parent_align, parent_pad, parent_main_definite,
        safe_insets,
      )
  }
  match effective_resolved {
    Some(_) => {
      let use_safe = live.props.get("titlebar_safe_area")
        is Some(TitlebarSafeArea(true))
      let mut need_copy = false
      let mut padding = base_style.padding
      if live.kind == Scroll || live.kind == Popover {
        padding = @Taffy.Edges::zero()
        need_copy = true
      } else if use_safe {
        padding = {
          top: base_style.padding.top + safe_insets.top,
          right: base_style.padding.right + safe_insets.right,
          bottom: base_style.padding.bottom + safe_insets.bottom,
          left: base_style.padding.left + safe_insets.left,
        }
        need_copy = true
      }
      let mut position = base_style.position
      let mut inset = base_style.inset
      if parent_kind == ZStack && base_style.position != Absolute {
        inset = match parent_align {
          Stretch =>
            {
              top: Length(parent_pad.top),
              right: Length(parent_pad.right),
              bottom: Length(parent_pad.bottom),
              left: Length(parent_pad.left),
            }
          Start | Center =>
            {
              top: Length(parent_pad.top),
              right: Auto,
              bottom: Auto,
              left: Length(parent_pad.left),
            }
          End =>
            {
              top: Auto,
              right: Length(parent_pad.right),
              bottom: Length(parent_pad.bottom),
              left: Auto,
            }
        }
        position = Absolute
        need_copy = true
      }
      let final_style = if need_copy {
        { ..base_style, padding, position, inset, }
      } else {
        base_style
      }
      (final_style, effective_resolved)
    }
    None => (base_style, None)
  }
}

///|
/// Side-effect-free measurement of the retained tree under `(width, height)`
/// constraints using a throwaway `@Taffy.LayoutTree`. Does not mutate
/// `LayoutEngine`, `HostNode` caches, or invoke `host.set_frame` / `host.commit`.
fn[Node] measure_tree_readonly(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
  root_children : Array[HostNode[Node]],
  width : Double,
  height : Double,
) -> (Double, Double) {
  let safe_insets = (host.titlebar_safe_insets)()
  let (vp_w, vp_h, _scale) = (host.viewport_size)()
  let scratch = @Taffy.LayoutTree::new()
  let by_lid : NodeIdTable[HostNode[Node]] = NodeIdTable::new()
  let has_w = !width.is_nan() && !width.is_inf() && width > 0.0
  let has_h = !height.is_nan() && !height.is_inf() && height > 0.0
  let eff_vw = if has_w { width } else { vp_w }
  let eff_vh = if has_h { height } else { vp_h }
  let root_style : @Taffy.LayoutStyle = {
    ..@Taffy.LayoutStyle::default(),
    display: Flex,
    flex_direction: Column,
    align_items: Stretch,
    width: Auto,
    max_width: if has_w {
      Length(width)
    } else {
      Auto
    },
    height: Auto,
    max_height: if has_h {
      Length(height)
    } else {
      Auto
    },
  }
  let root_id = scratch.new_leaf(root_style)
  fn build_subtree(
    nodes : Array[HostNode[Node]],
    parent_kind : @UiHostCore.NativeKind,
    parent_is_row : Bool,
    parent_align : @UiHostCore.Align,
    parent_pad : @Taffy.Edges,
    parent_w_def : Bool,
    parent_h_def : Bool,
  ) -> Array[@Taffy.NodeId] {
    let parent_main_def = if parent_is_row {
      parent_w_def
    } else {
      parent_h_def
    }
    let out : Array[@Taffy.NodeId] = Array(capacity=nodes.length())
    for live in nodes {
      if live.disposed {
        continue
      }
      let (style, resolved_opt) = readonly_layout_style_for(
        style_state, live, parent_kind, parent_is_row, parent_align, parent_pad,
        parent_main_def, safe_insets, eff_vw, eff_vh,
      )
      let lid = if !live.kind.is_container() || live.kind == Popover {
        scratch.new_leaf_with_context(
          style,
          @Taffy.LeafContext::new(text=leaf_context_text(live)),
        )
      } else {
        scratch.new_leaf(style)
      }
      by_lid.set(lid, live)
      if live.kind.is_container() &&
        live.kind != Scroll &&
        live.kind != Popover &&
        !live.children.is_empty() {
        let use_safe = live.props.get("titlebar_safe_area")
          is Some(TitlebarSafeArea(true))
        let (rl_w, rl_h, base_is_row, my_align, my_pad) = match resolved_opt {
          Some(rl) => resolved_layout_container_info(rl, use_safe, safe_insets)
          None => resolved_layout_container_info(style, false, safe_insets)
        }
        let my_is_row = if live.kind == Scroll && resolved_opt is None {
          live.props.get("horizontal") is Some(Horizontal(true))
        } else {
          base_is_row
        }
        let node_has_w = live.props.contains("width") ||
          live.props.contains("max_width") ||
          rl_w
        let node_has_h = live.props.contains("height") || rl_h
        let has_grow = style.flex_grow > 0.0
        let stretches_cross = parent_align == Stretch
        let my_w_def = if parent_is_row {
          node_has_w || (has_grow && parent_w_def)
        } else {
          node_has_w || (stretches_cross && parent_w_def)
        }
        let my_h_def = if parent_is_row {
          node_has_h || (stretches_cross && parent_h_def)
        } else {
          node_has_h || (has_grow && parent_h_def)
        }
        let cids = build_subtree(
          live.children,
          live.kind,
          my_is_row,
          my_align,
          my_pad,
          my_w_def,
          my_h_def,
        )
        scratch.set_children(lid, cids)
      }
      out.push(lid)
    }
    out
  }
  let top_ids = build_subtree(
    root_children,
    Root,
    false,
    Stretch,
    @Taffy.Edges::zero(),
    has_w,
    has_h,
  )
  scratch.set_children(root_id, top_ids)
  let measure_fn = fn(
    input : @Taffy.LayoutInput,
    lid : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    let parent_w = @Taffy.flex_available_definite(input.available.width)
    let parent_h = @Taffy.flex_available_definite(input.available.height)
    let styled_w = @Taffy.flex_resolve_dimension(style.width, parent_w)
    let styled_h = @Taffy.flex_resolve_dimension(style.height, parent_h)
    let min_w = @Taffy.flex_resolve_dimension(style.min_width, parent_w)
    let max_w = @Taffy.flex_resolve_dimension(style.max_width, parent_w)
    let min_h = @Taffy.flex_resolve_dimension(style.min_height, parent_h)
    let max_h = @Taffy.flex_resolve_dimension(style.max_height, parent_h)
    let pad_w = style.padding.horizontal()
    let pad_h = style.padding.vertical()
    let known_or_styled_w : Double? = match input.known_width {
      Some(v) => Some(v)
      None => styled_w
    }
    let known_or_styled_h : Double? = match input.known_height {
      Some(v) => Some(v)
      None => styled_h
    }
    match by_lid.get(lid) {
      None =>
        @Taffy.LayoutOutput::new(
          width=clamp_axis(known_or_styled_w.unwrap_or(pad_w), min_w, max_w),
          height=clamp_axis(known_or_styled_h.unwrap_or(pad_h), min_h, max_h),
        )
      Some(live) =>
        measure_live_node(
          host, live, parent_w, parent_h, min_w, max_w, min_h, max_h, pad_w, pad_h,
          known_or_styled_w, known_or_styled_h,
        )
    }
  }
  let avail : @Taffy.SizeSpace = {
    width: if has_w {
      Definite(width)
    } else {
      MaxContent
    },
    height: if has_h {
      Definite(height)
    } else {
      MaxContent
    },
  }
  let box_ = scratch.compute_layout_with_measure(root_id, avail, measure_fn)
  (
    sanitize_frame_size(box_.width.ceil()),
    sanitize_frame_size(box_.height.ceil()),
  )
}

///|
/// Snapshot the current computed `last_frame` rects of all live mounted nodes
/// in `self` (excluding disposed nodes and closed `Popover` subtrees).
pub fn[Node] UiHostSession::snapshot_layout_rects(
  self : UiHostSession[Node],
) -> Map[Int32, @Taffy.Rect] {
  let out : Map[Int32, @Taffy.Rect] = Map([])
  if self.disposed.val {
    return out
  }
  fn walk(nodes : Array[HostNode[Node]]) -> Unit {
    for live in nodes {
      if live.disposed {
        continue
      }
      match live.last_frame {
        Some(r) => out[live.id] = r
        None => ()
      }
      let recurse = match live.kind {
        Popover => live.props.get("open") is Some(Open(true))
        _ => true
      }
      if recurse && !live.children.is_empty() {
        walk(live.children)
      }
    }
  }
  walk(self.root_live.children)
  out
}

///|
/// Run a side-effect-free fresh full layout recomputation on a throwaway
/// `@Taffy.LayoutTree` (bypassing incremental layout caches and `leaf_measure_cache`)
/// for the current `UiHostSession` tree and return node-id -> `@Taffy.Rect`.
pub fn[Node] UiHostSession::compute_fresh_layout_rects(
  self : UiHostSession[Node],
) -> Map[Int32, @Taffy.Rect] {
  if self.disposed.val {
    return Map([])
  }
  match self.layout_driver {
    Some(d) => (d.compute_fresh_rects)(self.root_live.children)
    None => self.snapshot_layout_rects()
  }
}

///|
fn[Node] compute_fresh_layout_rects_impl(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
  root_children : Array[HostNode[Node]],
) -> Map[Int32, @Taffy.Rect] {
  let (vw, vh, scale) = (host.viewport_size)()
  let safe_insets = (host.titlebar_safe_insets)()
  let scratch = @Taffy.LayoutTree::new()
  let by_lid : NodeIdTable[HostNode[Node]] = NodeIdTable::new()
  let lid_by_id : Map[Int32, @Taffy.NodeId] = Map([])
  let rects : Map[Int32, @Taffy.Rect] = Map([])
  let root_style : @Taffy.LayoutStyle = {
    ..@Taffy.LayoutStyle::default(),
    display: Flex,
    flex_direction: Column,
    align_items: Stretch,
    width: Length(vw),
    height: Length(vh),
  }
  let root_id = scratch.new_leaf(root_style)
  fn make_fresh_lid(
    live : HostNode[Node],
    style : @Taffy.LayoutStyle,
  ) -> @Taffy.NodeId {
    let lid = if live.kind.is_container() && live.kind != Popover {
      scratch.new_leaf(style)
    } else {
      scratch.new_leaf_with_context(
        style,
        @Taffy.LeafContext::new(text=leaf_context_text(live)),
      )
    }
    by_lid.set(lid, live)
    lid_by_id[live.id] = lid
    lid
  }
  fn build_subtree(
    nodes : Array[HostNode[Node]],
    parent_kind : @UiHostCore.NativeKind,
    parent_is_row : Bool,
    parent_align : @UiHostCore.Align,
    parent_pad : @Taffy.Edges,
    parent_w_def : Bool,
    parent_h_def : Bool,
  ) -> Array[@Taffy.NodeId] {
    let parent_main_def = if parent_is_row {
      parent_w_def
    } else {
      parent_h_def
    }
    let out : Array[@Taffy.NodeId] = Array(capacity=nodes.length())
    for live in nodes {
      if live.disposed {
        continue
      }
      let (style, resolved_opt) = readonly_layout_style_for(
        style_state, live, parent_kind, parent_is_row, parent_align, parent_pad,
        parent_main_def, safe_insets, vw, vh,
      )
      let lid = make_fresh_lid(live, style)
      if live.kind.is_container() &&
        live.kind != Scroll &&
        live.kind != Popover &&
        !live.children.is_empty() {
        let use_safe = live.props.get("titlebar_safe_area")
          is Some(TitlebarSafeArea(true))
        let (rl_w, rl_h, base_is_row, my_align, my_pad) = match resolved_opt {
          Some(rl) => resolved_layout_container_info(rl, use_safe, safe_insets)
          None => resolved_layout_container_info(style, false, safe_insets)
        }
        let my_is_row = if live.kind == Scroll && resolved_opt is None {
          live.props.get("horizontal") is Some(Horizontal(true))
        } else {
          base_is_row
        }
        let node_has_w = live.props.contains("width") ||
          live.props.contains("max_width") ||
          rl_w
        let node_has_h = live.props.contains("height") || rl_h
        let has_grow = style.flex_grow > 0.0
        let stretches_cross = parent_align == Stretch
        let my_w_def = if parent_is_row {
          node_has_w || (has_grow && parent_w_def)
        } else {
          node_has_w || (stretches_cross && parent_w_def)
        }
        let my_h_def = if parent_is_row {
          node_has_h || (stretches_cross && parent_h_def)
        } else {
          node_has_h || (has_grow && parent_h_def)
        }
        let cids = build_subtree(
          live.children,
          live.kind,
          my_is_row,
          my_align,
          my_pad,
          my_w_def,
          my_h_def,
        )
        scratch.set_children(lid, cids)
      }
      out.push(lid)
    }
    out
  }
  let top_ids = build_subtree(
    root_children,
    Root,
    false,
    Stretch,
    @Taffy.Edges::zero(),
    true,
    true,
  )
  scratch.set_children(root_id, top_ids)
  let measure_fn = fn(
    input : @Taffy.LayoutInput,
    lid : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    let parent_w = @Taffy.flex_available_definite(input.available.width)
    let parent_h = @Taffy.flex_available_definite(input.available.height)
    let styled_w = @Taffy.flex_resolve_dimension(style.width, parent_w)
    let styled_h = @Taffy.flex_resolve_dimension(style.height, parent_h)
    let min_w = @Taffy.flex_resolve_dimension(style.min_width, parent_w)
    let max_w = @Taffy.flex_resolve_dimension(style.max_width, parent_w)
    let min_h = @Taffy.flex_resolve_dimension(style.min_height, parent_h)
    let max_h = @Taffy.flex_resolve_dimension(style.max_height, parent_h)
    let pad_w = style.padding.horizontal()
    let pad_h = style.padding.vertical()
    let known_or_styled_w : Double? = match input.known_width {
      Some(v) => Some(v)
      None => styled_w
    }
    let known_or_styled_h : Double? = match input.known_height {
      Some(v) => Some(v)
      None => styled_h
    }
    match by_lid.get(lid) {
      None =>
        @Taffy.LayoutOutput::new(
          width=clamp_axis(known_or_styled_w.unwrap_or(pad_w), min_w, max_w),
          height=clamp_axis(known_or_styled_h.unwrap_or(pad_h), min_h, max_h),
        )
      Some(live) =>
        measure_live_node(
          host,
          live,
          parent_w,
          parent_h,
          min_w,
          max_w,
          min_h,
          max_h,
          pad_w,
          pad_h,
          known_or_styled_w,
          known_or_styled_h,
          bypass_cache=true,
        )
    }
  }
  fn post_adjust_fresh(nodes : Array[HostNode[Node]]) -> Unit {
    for live in nodes {
      if live.disposed {
        continue
      }
      match lid_by_id.get(live.id) {
        Some(lid) => {
          if live.kind == Grid {
            for child in live.children {
              if child.disposed {
                continue
              }
              match lid_by_id.get(child.id) {
                Some(cid) =>
                  if child.kind.is_container() &&
                    child.kind != Scroll &&
                    child.kind != Popover &&
                    !child.children.is_empty() {
                    let cell = scratch.unrounded_layout(cid)
                    scratch.cache_clear(cid)
                    ignore(
                      scratch.compute_child_layout(
                        cid,
                        @Taffy.LayoutInput::perform_layout_known(
                          @Taffy.SizeSpace::definite(
                            width=cell.width,
                            height=cell.height,
                          ),
                          Some(cell.width),
                          Some(cell.height),
                        ),
                        measure_fn,
                      ),
                    )
                    let laid = scratch.unrounded_layout(cid)
                    scratch.set_unrounded_layout(cid, {
                      ..laid,
                      x: cell.x,
                      y: cell.y,
                    })
                  }
                None => ()
              }
            }
          } else if live.kind == ZStack {
            match live.props.get("align") {
              Some(Align(Center)) => {
                let zbox = scratch.unrounded_layout(lid)
                let pad = scratch.style(lid).padding
                let inner_w = (zbox.width - pad.horizontal()).max(0.0)
                let inner_h = (zbox.height - pad.vertical()).max(0.0)
                for child in live.children {
                  if child.disposed {
                    continue
                  }
                  match lid_by_id.get(child.id) {
                    Some(cid) => {
                      let cb = scratch.unrounded_layout(cid)
                      scratch.set_unrounded_layout(cid, {
                        ..cb,
                        x: pad.left + (inner_w - cb.width) / 2.0,
                        y: pad.top + (inner_h - cb.height) / 2.0,
                      })
                    }
                    None => ()
                  }
                }
              }
              _ => ()
            }
          }
          if live.kind != Scroll && live.kind != Popover {
            post_adjust_fresh(live.children)
          }
        }
        None => ()
      }
    }
  }
  fn collect_rounded_rects(
    nodes : Array[HostNode[Node]],
    parent_unrounded_x : Double,
    parent_unrounded_y : Double,
    parent_abs_x : Double,
    parent_abs_y : Double,
  ) -> Unit {
    for live in nodes {
      if live.disposed {
        continue
      }
      match lid_by_id.get(live.id) {
        Some(lid) => {
          let raw = scratch.unrounded_layout(lid)
          let is_text_leaf = scratch.child_count(lid) == 0 &&
            scratch.get_node_context(lid) is Some(_)
          let box_ = @Taffy.round_box_cumulative_with(
            raw,
            parent_unrounded_x,
            parent_unrounded_y,
            scale,
            is_text=is_text_leaf,
          )
          let frame = @Taffy.Rect::new(
            x=box_.x,
            y=box_.y,
            w=box_.width,
            h=box_.height,
          )
          rects[live.id] = frame
          let child_ux = parent_unrounded_x + raw.x
          let child_uy = parent_unrounded_y + raw.y
          let abs_x = parent_abs_x + box_.x
          let abs_y = parent_abs_y + box_.y
          if live.kind == Scroll {
            if !live.children.is_empty() {
              let horizontal = match live.props.get("horizontal") {
                Some(Horizontal(true)) => true
                _ =>
                  match live.resolved_layout {
                    Some(rl) =>
                      rl.flex_direction == Row ||
                      rl.flex_direction == RowReverse
                    None => false
                  }
              }
              let rl = match live.resolved_layout {
                Some(s) => s
                None => fabric_base_layout(live)
              }
              let use_safe = live.props.get("titlebar_safe_area")
                is Some(TitlebarSafeArea(true))
              let pad : @Taffy.Edges = if use_safe {
                {
                  top: rl.padding.top + safe_insets.top,
                  right: rl.padding.right + safe_insets.right,
                  bottom: rl.padding.bottom + safe_insets.bottom,
                  left: rl.padding.left + safe_insets.left,
                }
              } else {
                rl.padding
              }
              let (_, _, _, my_align, _) = resolved_layout_container_info(
                rl, use_safe, safe_insets,
              )
              let doc_style : @Taffy.LayoutStyle = {
                ..rl,
                display: if rl.display == DisplayNone {
                  Flex
                } else {
                  rl.display
                },
                flex_direction: if horizontal {
                  if rl.flex_direction == RowReverse {
                    RowReverse
                  } else {
                    Row
                  }
                } else if rl.flex_direction == ColumnReverse {
                  ColumnReverse
                } else {
                  Column
                },
                width: if horizontal {
                  Auto
                } else {
                  Length(box_.width)
                },
                height: if horizontal {
                  Length(box_.height)
                } else {
                  Auto
                },
                padding: pad,
                margin: @Taffy.Edges::zero(),
                position: Relative,
              }
              let sub_lid = scratch.new_leaf(doc_style)
              let sub_cids = build_subtree(
                live.children,
                Scroll,
                horizontal,
                my_align,
                pad,
                !horizontal,
                horizontal,
              )
              scratch.set_children(sub_lid, sub_cids)
              let avail : @Taffy.SizeSpace = if horizontal {
                { width: MaxContent, height: Definite(box_.height), }
              } else {
                { width: Definite(box_.width), height: MaxContent, }
              }
              ignore(
                scratch.compute_layout_with_measure(sub_lid, avail, measure_fn),
              )
              post_adjust_fresh(live.children)
              collect_rounded_rects(live.children, 0.0, 0.0, abs_x, abs_y)
              if live.sticky_child_count > 0 {
                let sticky_items : Array[(HostNode[Node], @Taffy.Rect)] = []
                for child in live.children {
                  match (child.props.get("sticky"), rects.get(child.id)) {
                    (Some(Sticky(true)), Some(nat)) =>
                      sticky_items.push((child, nat))
                    _ => ()
                  }
                }
                let scroll_pos = if horizontal {
                  live.scroll_offset_x.max(0.0)
                } else {
                  live.scroll_offset_y.max(0.0)
                }
                let cnt = sticky_items.length()
                for i in 0..<cnt {
                  let (child, nat) = sticky_items[i]
                  let (nat_start, nat_size) = if horizontal {
                    (nat.x, nat.w)
                  } else {
                    (nat.y, nat.h)
                  }
                  let next_nat_pos : Double? = if i + 1 < cnt {
                    let next_nat = sticky_items[i + 1].1
                    Some(if horizontal { next_nat.x } else { next_nat.y })
                  } else {
                    None
                  }
                  if scroll_pos > nat_start {
                    let clamped = match next_nat_pos {
                      Some(n) => scroll_pos.min(n - nat_size)
                      None => scroll_pos
                    }
                    let desired = @Taffy.round_points_to_device(
                      clamped.max(nat_start),
                      scale,
                    )
                    rects[child.id] = if horizontal {
                      @Taffy.Rect::new(x=desired, y=nat.y, w=nat.w, h=nat.h)
                    } else {
                      @Taffy.Rect::new(x=nat.x, y=desired, w=nat.w, h=nat.h)
                    }
                  }
                }
              }
            }
          } else if live.kind == Popover {
            let is_open = live.props.get("open") is Some(Open(true))
            if is_open && !live.children.is_empty() {
              let explicit_w : Double? = match live.props.get("width") {
                Some(Width(w)) => Some(w)
                _ =>
                  match live.resolved_layout {
                    Some(rl) =>
                      match rl.width {
                        Length(w) => Some(w)
                        _ => None
                      }
                    None => None
                  }
              }
              let explicit_h : Double? = match live.props.get("height") {
                Some(Height(h)) => Some(h)
                _ =>
                  match live.resolved_layout {
                    Some(rl) =>
                      match rl.height {
                        Length(h) => Some(h)
                        _ => None
                      }
                    None => None
                  }
              }
              let rl = match live.resolved_layout {
                Some(s) => s
                None => fabric_base_layout(live)
              }
              let use_safe = live.props.get("titlebar_safe_area")
                is Some(TitlebarSafeArea(true))
              let pad : @Taffy.Edges = if use_safe {
                {
                  top: rl.padding.top + safe_insets.top,
                  right: rl.padding.right + safe_insets.right,
                  bottom: rl.padding.bottom + safe_insets.bottom,
                  left: rl.padding.left + safe_insets.left,
                }
              } else {
                rl.padding
              }
              let pop_style : @Taffy.LayoutStyle = {
                ..rl,
                display: if rl.display == DisplayNone {
                  Flex
                } else {
                  rl.display
                },
                width: match explicit_w {
                  Some(w) => Length(w)
                  None => Auto
                },
                height: match explicit_h {
                  Some(h) => Length(h)
                  None => Auto
                },
                padding: pad,
                margin: @Taffy.Edges::zero(),
                position: Relative,
              }
              let sub_lid = scratch.new_leaf(pop_style)
              let sub_cids = build_subtree(
                live.children,
                Popover,
                false,
                Stretch,
                pad,
                explicit_w is Some(_),
                explicit_h is Some(_),
              )
              scratch.set_children(sub_lid, sub_cids)
              let avail : @Taffy.SizeSpace = {
                width: match explicit_w {
                  Some(w) => Definite(w)
                  None => MaxContent
                },
                height: MaxContent,
              }
              ignore(
                scratch.compute_layout_with_measure(sub_lid, avail, measure_fn),
              )
              post_adjust_fresh(live.children)
              let nat_box = scratch.unrounded_layout(sub_lid)
              let natural_w = explicit_w.unwrap_or(nat_box.width)
              let natural_h = explicit_h.unwrap_or(nat_box.height)
              let cfg : @TaffyVirtual.OverlayConfig = {
                ..@TaffyVirtual.OverlayConfig::default(),
                placement: OverlayBottom,
                align: OverlayAlignStart,
                offset: 4.0,
                margin: 8.0,
              }
              let placed = @TaffyVirtual.overlay_place_fitted(
                @Taffy.Rect::new(x=abs_x, y=abs_y, w=box_.width, h=box_.height),
                natural_w~,
                natural_h~,
                @Taffy.Rect::new(x=0.0, y=0.0, w=vw, h=vh),
                cfg,
                rtl=false,
              )
              let placed_w = sanitize_frame_size(
                @Taffy.round_points_to_device(
                  natural_w.min(placed.available_w).max(0.0),
                  scale,
                ),
              )
              let placed_h = sanitize_frame_size(
                @Taffy.round_points_to_device(
                  natural_h.min(placed.available_h).max(0.0),
                  scale,
                ),
              )
              if placed_w < natural_w || placed_h < natural_h {
                scratch.set_style(sub_lid, {
                  ..pop_style,
                  width: Length(placed_w),
                  height: Length(placed_h),
                })
                ignore(
                  scratch.compute_layout_with_measure(
                    sub_lid,
                    @Taffy.SizeSpace::definite(width=placed_w, height=placed_h),
                    measure_fn,
                  ),
                )
                post_adjust_fresh(live.children)
              }
              collect_rounded_rects(
                live.children,
                0.0,
                0.0,
                placed.origin_x,
                placed.origin_y,
              )
            }
          } else if live.kind.is_container() && !live.children.is_empty() {
            collect_rounded_rects(
              live.children,
              child_ux,
              child_uy,
              abs_x,
              abs_y,
            )
          }
        }
        None => ()
      }
    }
  }
  ignore(
    scratch.compute_layout_with_measure(
      root_id,
      @Taffy.SizeSpace::definite(width=vw, height=vh),
      measure_fn,
    ),
  )
  post_adjust_fresh(root_children)
  collect_rounded_rects(root_children, 0.0, 0.0, 0.0, 0.0)
  rects
}

///|
/// Layout-engine abstraction injected into `mount_root_with_driver`.
/// Hosts using browser/host-native layout (e.g., `UiNativeDom` via
/// `mount_root_host_layout`) pass `None`, allowing dead-code elimination to
/// omit `LayoutEngine` and the `@Taffy` layout solvers entirely.
priv struct LayoutDriver[Node] {
  has_active_anims : () -> Bool
  step_frame_anims : (Double) -> Bool
  mark_needs_layout : () -> Unit
  mark_children_dirty : () -> Unit
  mark_prop_dirty : (HostNode[Node], String) -> Unit
  attach_node : (HostNode[Node]) -> Unit
  detach_node : (HostNode[Node]) -> Unit
  apply_sticky_headers : (HostNode[Node]) -> Unit
  run_relayout : (HostNode[Node]) -> Bool
  sync_and_layout : (HostNode[Node]) -> Bool
  drain_layout_reports : () -> Array[(HostNode[Node], @Taffy.Rect)]
  set_pending_anim : (@UiHostCore.LayoutAnimationConfig) -> Unit
  set_pending_tx_anim : (@UiHostCore.AnimTransition?) -> Unit
  set_motion_context : (Bool, Int32?) -> Unit
  record_matched_exits : (
    @HostDriverCore.HostMotionOps[Node],
    HostNode[Node],
    Double,
    Double,
  ) -> Unit
  measure_content : (Array[HostNode[Node]], Double, Double?) -> (Double, Double)
  measure_readonly : (Array[HostNode[Node]], Double, Double) -> (Double, Double)
  compute_fresh_rects : (Array[HostNode[Node]]) -> Map[Int32, @Taffy.Rect]
  layout_pass_count : () -> Int32
  dispose : () -> Unit
}

///|
fn[Node] sync_all_layout_children(
  eng : LayoutEngine[Node],
  root_live : HostNode[Node],
) -> Unit {
  if root_live.layout_children_dirty || !eng.root_style_initialized {
    root_live.layout_children_dirty = false
    sync_layout_children(eng, eng.root_id, root_live.children)
  }
  fn walk(nodes : Array[HostNode[Node]]) {
    for live in nodes {
      if !live.layout_children_dirty && !live.descendant_layout_dirty {
        continue
      }
      if live.kind.is_container() {
        if live.layout_children_dirty {
          live.layout_children_dirty = false
          let parent_lid = if live.kind == Scroll || live.kind == Popover {
            live.sub_layout_id
          } else {
            live.layout_id
          }
          match parent_lid {
            Some(pid) => sync_layout_children(eng, pid, live.children)
            None => ()
          }
        }
        if live.descendant_layout_dirty {
          walk(live.children)
        }
      }
    }
  }
  if root_live.descendant_layout_dirty {
    walk(root_live.children)
  }
}

///|
fn[Node] record_engine_matched_exits(
  m : @HostDriverCore.HostMotionOps[Node],
  eng : LayoutEngine[Node],
  cur : HostNode[Node],
  parent_abs_x : Double,
  parent_abs_y : Double,
) -> Unit {
  if !cur.host_view_alive || cur.disposed {
    return
  }
  let local_rect = match (m.presentation_frame)(cur.node) {
    Some(rect) => Some(rect)
    None => cur.last_frame
  }
  match (node_matched_geometry_spec(cur.props), local_rect) {
    (Some((gid, _)), Some(lr)) =>
      eng.matched_exits[gid] = @Taffy.Rect::new(
        x=lr.x + parent_abs_x,
        y=lr.y + parent_abs_y,
        w=lr.w,
        h=lr.h,
      )
    _ => ()
  }
  if !cur.children.is_empty() {
    let (next_abs_x, next_abs_y) = match local_rect {
      Some(lr) => (parent_abs_x + lr.x, parent_abs_y + lr.y)
      None => (parent_abs_x, parent_abs_y)
    }
    let (scroll_x, scroll_y) = if cur.kind == Scroll {
      (next_abs_x - cur.scroll_offset_x, next_abs_y - cur.scroll_offset_y)
    } else {
      (next_abs_x, next_abs_y)
    }
    for child in cur.children {
      record_engine_matched_exits(m, eng, child, scroll_x, scroll_y)
    }
  }
}

///|
fn[Node] make_taffy_layout_driver(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
) -> LayoutDriver[Node] {
  let eng = LayoutEngine::new(host)
  {
    has_active_anims: fn() { !eng.active_frame_anims.is_empty() },
    step_frame_anims: fn(dt_ms) { step_frame_animations(host, eng, dt_ms) },
    mark_needs_layout: fn() { eng.needs_layout = true },
    mark_children_dirty: fn() { eng.children_dirty = true },
    mark_prop_dirty: fn(live, k) {
      if is_layout_style_prop(k) {
        live.style_dirty = true
        mark_node_layout_dirty(live)
        eng.needs_layout = true
      }
      if is_layout_content_prop(k) || live.kind is Custom(_) {
        live.content_dirty = true
        mark_node_layout_dirty(live)
        eng.needs_layout = true
      }
    },
    attach_node: fn(live) { attach_layout_node(eng, live) },
    detach_node: fn(live) { detach_layout_node(eng, live) },
    apply_sticky_headers: fn(live) {
      apply_scroll_sticky_headers(host, live, eng.last_scale)
    },
    run_relayout: fn(root_live) {
      run_layout_pass(host, eng, root_live, force=true)
    },
    sync_and_layout: fn(root_live) {
      if eng.children_dirty {
        eng.children_dirty = false
        sync_all_layout_children(eng, root_live)
      }
      run_layout_pass(host, eng, root_live)
    },
    drain_layout_reports: fn() {
      if eng.pending_layout_reports.is_empty() {
        []
      } else {
        let reports = eng.pending_layout_reports.copy()
        eng.pending_layout_reports.clear()
        reports
      }
    },
    set_pending_anim: fn(cfg) { eng.pending_layout_anim = Some(cfg) },
    set_pending_tx_anim: fn(tr) { eng.pending_tx_anim = tr },
    set_motion_context: fn(rm, pan_id) {
      eng.reduce_motion = rm
      eng.active_pan_id = pan_id
    },
    record_matched_exits: fn(m, cur, ax, ay) {
      record_engine_matched_exits(m, eng, cur, ax, ay)
    },
    measure_content: fn(children, max_width, max_height) {
      measure_content_size(host, eng, children, max_width, max_height)
    },
    measure_readonly: fn(children, width, height) {
      measure_tree_readonly(host, style_state, children, width, height)
    },
    compute_fresh_rects: fn(children) {
      compute_fresh_layout_rects_impl(host, style_state, children)
    },
    layout_pass_count: fn() { eng.layout_pass_count },
    dispose: fn() {
      eng.active_frame_anims.clear()
      eng.node_by_layout.clear()
      eng.node_by_id.clear()
      eng.tree.remove(eng.root_id)
    },
  }
}
