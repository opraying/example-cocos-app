/// - **Overlay**: c-procedural — Fabric dual-mode style cascade, Tailwind v4 layout/visual resolution, transition tracking, and visual patch emission for `UiHost`.

///|
fn clamp_safe_area_insets(
  insets : @UiHostCore.Insets,
) -> (Double, Double, Double, Double) {
  (
    if insets.top > 0.0 {
      insets.top
    } else {
      0.0
    },
    if insets.right > 0.0 {
      insets.right
    } else {
      0.0
    },
    if insets.bottom > 0.0 {
      insets.bottom
    } else {
      0.0
    },
    if insets.left > 0.0 {
      insets.left
    } else {
      0.0
    },
  )
}

///|
fn node_view_motion_transition(
  props : Map[String, @UiHostCore.HostProp],
) -> (@UiHostCore.AnimTransition?, Bool) {
  let tr = match props.get("custom:__motion_transition") {
    Some(CustomProp(_, Str(raw))) => @UiHostCore.AnimTransition::decode(raw)
    _ => None
  }
  let layout = match props.get("custom:__motion_layout") {
    Some(CustomProp(_, Bool(b))) => b
    _ => tr is Some(_)
  }
  (tr, layout)
}

///|
fn node_presence_enter_spec(
  props : Map[String, @UiHostCore.HostProp],
) -> (@UiHostCore.PresenceEffect, @UiHostCore.AnimTransition?)? {
  match props.get("custom:__presence_enter") {
    Some(CustomProp(_, Str(raw))) =>
      match @UiHostCore.PresenceEffect::decode(raw) {
        Some(None) | None => None
        Some(fx) => {
          let tr = match props.get("custom:__presence_transition") {
            Some(CustomProp(_, Str(tr_raw))) =>
              @UiHostCore.AnimTransition::decode(tr_raw)
            _ => None
          }
          Some((fx, tr))
        }
      }
    _ => None
  }
}

///|
fn node_presence_exit_spec(
  props : Map[String, @UiHostCore.HostProp],
) -> (@UiHostCore.PresenceEffect, @UiHostCore.AnimTransition?)? {
  match props.get("custom:__presence_exit") {
    Some(CustomProp(_, Str(raw))) =>
      match @UiHostCore.PresenceEffect::decode(raw) {
        Some(None) | None => None
        Some(fx) => {
          let tr = match props.get("custom:__presence_transition") {
            Some(CustomProp(_, Str(tr_raw))) =>
              @UiHostCore.AnimTransition::decode(tr_raw)
            _ => None
          }
          Some((fx, tr))
        }
      }
    _ => None
  }
}

///|
fn node_matched_geometry_spec(
  props : Map[String, @UiHostCore.HostProp],
) -> (String, @UiHostCore.AnimTransition?)? {
  match props.get("custom:__matched_geometry") {
    Some(CustomProp(_, Str(gid))) if !gid.is_empty() => {
      let tr = match props.get("custom:__matched_transition") {
        Some(CustomProp(_, Str(tr_raw))) =>
          @UiHostCore.AnimTransition::decode(tr_raw)
        _ => None
      }
      Some((gid, tr))
    }
    _ => None
  }
}

///|
fn tailwind_visuals_transition(
  vis : @FabricStyle.NodeVisuals,
) -> @UiHostCore.AnimTransition? {
  match vis.transition_property {
    Some("none") => return Some(Immediate)
    _ => ()
  }
  guard vis.transition is Some(spec) else { return None }
  let delay_ms = if spec.delay_ms > 0.0 { spec.delay_ms } else { 0.0 }
  match spec.spring {
    Some((k, c, m)) =>
      if spec.duration_ms > 0.0 {
        Some(
          Timing(
            duration_ms=spec.duration_ms,
            easing=Spring(stiffness=k, damping=c, mass=m),
            delay_ms~,
          ),
        )
      } else {
        Some(Spring(stiffness=k, damping=c, mass=m, velocity=0.0))
      }
    None => {
      let dur = if spec.duration_ms > 0.0 { spec.duration_ms } else { 150.0 }
      let easing : @UiHostCore.Easing = match
        @FabricStyle.TimingFn::parse(vis.transition_timing) {
        Linear => Linear
        Bezier(x1, y1, x2, y2) => CubicBezier(x1, y1, x2, y2)
        Default => EaseOut
      }
      Some(Timing(duration_ms=dur, easing~, delay_ms~))
    }
  }
}

///|
fn resolve_effective_visual_transition(
  props : Map[String, @UiHostCore.HostProp],
  vis : @FabricStyle.NodeVisuals,
  tx_anim : @UiHostCore.AnimTransition?,
  reduce_motion : Bool,
  pan_tracking : Bool,
) -> @UiHostCore.AnimTransition? {
  if reduce_motion || pan_tracking {
    return None
  }
  let (view_tr, _) = node_view_motion_transition(props)
  match view_tr {
    Some(Immediate) => None
    Some(tr) => Some(tr)
    None =>
      match tailwind_visuals_transition(vis) {
        Some(Immediate) => None
        Some(tr) => Some(tr)
        None =>
          match tx_anim {
            Some(Immediate) | None => None
            Some(tr) => Some(tr)
          }
      }
  }
}

///|
priv struct AnimatedChannelOverrides {
  mut opacity : Double?
  mut translate_x : Double?
  mut translate_y : Double?
  mut scale_x : Double?
  mut scale_y : Double?
}

///|
fn AnimatedChannelOverrides::empty() -> AnimatedChannelOverrides {
  {
    opacity: None,
    translate_x: None,
    translate_y: None,
    scale_x: None,
    scale_y: None,
  }
}

///|
fn AnimatedChannelOverrides::is_empty(self : AnimatedChannelOverrides) -> Bool {
  self.opacity is None &&
  self.translate_x is None &&
  self.translate_y is None &&
  self.scale_x is None &&
  self.scale_y is None
}

///|
fn apply_animated_overrides(
  vis : @FabricStyle.NodeVisuals,
  ov : AnimatedChannelOverrides,
) -> @FabricStyle.NodeVisuals {
  let has_op = ov.opacity is Some(_)
  let has_tr = ov.translate_x is Some(_) ||
    ov.translate_y is Some(_) ||
    ov.scale_x is Some(_) ||
    ov.scale_y is Some(_)
  if !has_op && !has_tr {
    return vis
  }
  let next_opacity = ov.opacity.unwrap_or(vis.view.opacity)
  let next_tr : @FabricStyle.Transform2D = if has_tr {
    let base = vis.view.transform
    {
      tx: ov.translate_x.unwrap_or(base.tx),
      ty: ov.translate_y.unwrap_or(base.ty),
      sx: ov.scale_x.unwrap_or(base.sx),
      sy: ov.scale_y.unwrap_or(base.sy),
      rotate_deg: base.rotate_deg,
    }
  } else {
    vis.view.transform
  }
  let next_ops = if has_tr { [] } else { vis.view.transform_ops }
  let next_view : @FabricStyle.ViewVisuals = {
    ..vis.view,
    opacity: next_opacity,
    transform: next_tr,
    transform_ops: next_ops,
  }
  let next_rare = match (has_tr, vis.rare) {
    (true, Some(r)) => Some({ ..r, transform: next_tr, })
    _ => vis.rare
  }
  { ..vis, view: next_view, rare: next_rare, }
}

///|
fn node_uses_host_measure(kind : @UiHostCore.NativeKind) -> Bool {
  match kind {
    Root
    | VStack
    | HStack
    | ZStack
    | Grid
    | Scroll
    | RowButton
    | Link
    | Form
    | Landmark(_)
    | Spacer
    | Divider
    | RefreshControl => false
    _ => true
  }
}

///|
fn[Node] node_z_index(live : HostNode[Node]) -> Int32 {
  match live.resolved_layout {
    Some(rl) => rl.z_index
    None => 0
  }
}

///|
fn[Node] node_creates_stacking_context(live : HostNode[Node]) -> Bool {
  match live.kind {
    Root | Scroll => return true
    _ => ()
  }
  if node_z_index(live) != 0 {
    return true
  }
  match live.committed_visuals {
    Some(vis) => {
      let v = vis.view
      if v.opacity < 1.0 ||
        v.clips ||
        v.backdrop_filter is Some(_) ||
        v.filter is Some(_) ||
        !v.transform_ops.is_empty() {
        return true
      }
      let tr = v.transform
      tr.tx != 0.0 ||
      tr.ty != 0.0 ||
      tr.sx != 1.0 ||
      tr.sy != 1.0 ||
      tr.rotate_deg != 0.0
    }
    None =>
      match live.props.get("opacity") {
        Some(Opacity(op)) => op < 1.0
        _ => false
      }
  }
}

///|
fn[Node] effective_z_index(live : HostNode[Node]) -> Int32 {
  let own = node_z_index(live)
  if own != 0 {
    own
  } else if node_creates_stacking_context(live) {
    0
  } else {
    live.propagated_z_index
  }
}

///|
fn[Node] compute_propagated_z_index(node : HostNode[Node]) -> Int32 {
  if node_creates_stacking_context(node) {
    return 0
  }
  let mut has_pos = false
  let mut max_pos = 0
  let mut has_neg = false
  let mut min_neg = 0
  for c in node.children {
    if c.disposed {
      continue
    }
    let ez = effective_z_index(c)
    if ez > 0 {
      if !has_pos || ez > max_pos {
        max_pos = ez
        has_pos = true
      }
    } else if ez < 0 {
      if !has_neg || ez < min_neg {
        min_neg = ez
        has_neg = true
      }
    }
  }
  if has_pos {
    max_pos
  } else if has_neg {
    min_neg
  } else {
    0
  }
}

///|
fn[Node] propagate_z_index_upward(
  style_state : StyleState[Node],
  start_parent : HostNode[Node],
) -> Unit {
  let mut cur : HostNode[Node]? = Some(start_parent)
  while cur is Some(node) {
    if node.disposed {
      break
    }
    let prev_eff = effective_z_index(node)
    let next_prop = compute_propagated_z_index(node)
    node.propagated_z_index = next_prop
    let next_eff = effective_z_index(node)
    if prev_eff == next_eff {
      break
    }
    match node.parent {
      Some(p) => {
        mark_z_order_dirty(style_state, p)
        cur = Some(p)
      }
      None => break
    }
  }
}

///|
fn[Node] sync_node_z_after_change(
  style_state : StyleState[Node],
  live : HostNode[Node],
  prev_eff : Int32,
  prev_sc : Bool,
) -> Unit {
  if node_creates_stacking_context(live) != prev_sc {
    live.propagated_z_index = compute_propagated_z_index(live)
  }
  let next_eff = effective_z_index(live)
  if prev_eff != next_eff || next_eff != 0 {
    match live.parent {
      Some(p) => {
        if prev_eff != next_eff || !p.has_custom_z_order {
          mark_z_order_dirty(style_state, p)
        }
        if prev_eff != next_eff {
          propagate_z_index_upward(style_state, p)
        }
      }
      None => ()
    }
  }
}

///|
const VP_DEP_NONE : Int32 = 0

///|
const VP_DEP_STD_BREAKPOINTS : Int32 = 1

///|
const VP_DEP_ARBITRARY_OR_UNIT : Int32 = 2

///|
const VP_DEP_MASK : Int32 = 3

///|
const CLASS_FLAG_POS_VARIANT : Int32 = 4

///|
const CLASS_FLAGS_CACHE_MAX : Int32 = 4096

///|
fn std_breakpoint_bucket(vw : Double) -> Int32 {
  if vw < 640.0 {
    0
  } else if vw < 768.0 {
    1
  } else if vw < 1024.0 {
    2
  } else if vw < 1280.0 {
    3
  } else if vw < 1536.0 {
    4
  } else {
    5
  }
}

///|
fn utility_has_viewport_unit(util : StringView) -> Bool {
  if util.has_suffix("-screen") ||
    util.has_suffix("-dvw") ||
    util.has_suffix("-svw") ||
    util.has_suffix("-lvw") ||
    util.has_suffix("-dvh") ||
    util.has_suffix("-svh") ||
    util.has_suffix("-lvh") ||
    util.has_suffix("-vw") ||
    util.has_suffix("-vh") ||
    util.has_suffix("-vmin") ||
    util.has_suffix("-vmax") {
    return true
  }
  if util.contains("[") {
    return util.contains("vw") ||
      util.contains("vh") ||
      util.contains("vmin") ||
      util.contains("vmax")
  }
  false
}

///|
fn classify_token_flags(tok : StringView) -> Int32 {
  let len = tok.length()
  if len == 0 {
    return VP_DEP_NONE
  }
  let mut dep = VP_DEP_NONE
  let mut pos_flag = 0
  let mut seg_start = 0
  let mut bracket_depth = 0
  for i in 0..<len {
    let ch = tok.code_unit_at(i)
    if ch == '['.to_int().to_uint16() {
      bracket_depth += 1
    } else if ch == ']'.to_int().to_uint16() {
      if bracket_depth > 0 {
        bracket_depth -= 1
      }
    } else if ch == ':'.to_int().to_uint16() && bracket_depth == 0 {
      let seg = tok.clamped_view(start=seg_start, end=i)
      if seg.has_prefix("min-[") ||
        seg.has_prefix("max-[") ||
        seg.has_prefix("@") {
        dep = VP_DEP_ARBITRARY_OR_UNIT
      } else {
        match seg {
          "sm"
          | "md"
          | "lg"
          | "xl"
          | "2xl"
          | "max-sm"
          | "max-md"
          | "max-lg"
          | "max-xl"
          | "max-2xl" =>
            if VP_DEP_STD_BREAKPOINTS > dep {
              dep = VP_DEP_STD_BREAKPOINTS
            }
          "first" | "last" | "only" | "odd" | "even" =>
            pos_flag = CLASS_FLAG_POS_VARIANT
          _ => ()
        }
      }
      seg_start = i + 1
    }
  }
  let util = tok.clamped_view(start=seg_start, end=len)
  if dep != VP_DEP_ARBITRARY_OR_UNIT && utility_has_viewport_unit(util) {
    dep = VP_DEP_ARBITRARY_OR_UNIT
  }
  dep | pos_flag
}

///|
fn classify_class_flags(class_str : String) -> Int32 {
  let len = class_str.length()
  if len == 0 {
    return VP_DEP_NONE
  }
  let mut dep = VP_DEP_NONE
  let mut pos_flag = 0
  let mut i = 0
  while i < len {
    while i < len {
      let ch = class_str.code_unit_at(i)
      if ch == ' '.to_int().to_uint16() ||
        ch == '\t'.to_int().to_uint16() ||
        ch == '\n'.to_int().to_uint16() ||
        ch == '\r'.to_int().to_uint16() {
        i += 1
      } else {
        break
      }
    }
    if i >= len {
      break
    }
    let start = i
    while i < len {
      let ch = class_str.code_unit_at(i)
      if ch == ' '.to_int().to_uint16() ||
        ch == '\t'.to_int().to_uint16() ||
        ch == '\n'.to_int().to_uint16() ||
        ch == '\r'.to_int().to_uint16() {
        break
      }
      i += 1
    }
    let tok = class_str.clamped_view(start~, end=i)
    let tf = classify_token_flags(tok)
    let td = tf & VP_DEP_MASK
    if td > dep {
      dep = td
    }
    if (tf & CLASS_FLAG_POS_VARIANT) != 0 {
      pos_flag = CLASS_FLAG_POS_VARIANT
    }
    if dep == VP_DEP_ARBITRARY_OR_UNIT && pos_flag != 0 {
      return VP_DEP_ARBITRARY_OR_UNIT | CLASS_FLAG_POS_VARIANT
    }
  }
  dep | pos_flag
}

///|
fn[Node] cached_class_flags(
  style_state : StyleState[Node],
  class_str : String,
) -> Int32 {
  if class_str.is_empty() {
    return 0
  }
  match style_state.class_flags_cache.get(class_str) {
    Some(flags) => flags
    None => {
      if style_state.class_flags_cache.length() >= CLASS_FLAGS_CACHE_MAX {
        style_state.class_flags_cache.clear()
      }
      let flags = classify_class_flags(class_str)
      style_state.class_flags_cache[class_str] = flags
      flags
    }
  }
}

///|
fn[Node] update_node_vp_dep(
  style_state : StyleState[Node],
  live : HostNode[Node],
  next_dep : Int32,
) -> Unit {
  let prev = live.vp_dep
  if prev == next_dep {
    return
  }
  if prev == VP_DEP_STD_BREAKPOINTS && style_state.vp_breakpoint_node_count > 0 {
    style_state.vp_breakpoint_node_count -= 1
  } else if prev == VP_DEP_ARBITRARY_OR_UNIT &&
    style_state.vp_unit_node_count > 0 {
    style_state.vp_unit_node_count -= 1
  }
  if next_dep == VP_DEP_STD_BREAKPOINTS {
    style_state.vp_breakpoint_node_count += 1
  } else if next_dep == VP_DEP_ARBITRARY_OR_UNIT {
    style_state.vp_unit_node_count += 1
  }
  live.vp_dep = next_dep
}

///|
priv struct StyleState[Node] {
  engine : @FabricStyle.StyleEngine
  scoped_engines : Map[String, (@FabricStyle.StyleEngine, Bool?)]
  transitions : @FabricStyle.TransitionTracker
  animated_overrides : Map[Int32, AnimatedChannelOverrides]
  class_flags_cache : Map[String, Int32]
  pending_visual_applies : Array[
    (HostNode[Node], @FabricStyle.NodeVisuals, @FabricStyle.VisualPatch),
  ]
  pending_motion_visuals : Array[
    (
      HostNode[Node],
      @FabricStyle.NodeVisuals,
      @FabricStyle.NodeVisuals,
      @FabricStyle.VisualPatch,
      @UiHostCore.AnimTransition,
    ),
  ]
  pending_motion_keyframes : Array[(HostNode[Node], String?)]
  z_dirty_parents : Array[HostNode[Node]]
  mut dark : Bool
  mut window_active : Bool
  mut reduce_motion : Bool
  mut rtl : Bool
  mut safe_area : (Double, Double, Double, Double)
  mut last_vw : Double
  mut last_vh : Double
  mut last_vp_bucket : Int32
  mut vp_breakpoint_node_count : Int32
  mut vp_unit_node_count : Int32
  mut dirty : Bool
  mut full_dirty : Bool
  mut style_epoch : UInt64
  mut defer_visuals_until_post_layout : Bool
  mut focus_within_tracked_count : Int32
  mut patches_applied : Int32
  mut pending_tx_anim : @UiHostCore.AnimTransition?
  mut active_pan_id : Int32?
  mut suppress_transitions : Bool
}

///|
fn[Node] StyleState::new(
  design? : @TailwindTokens.DesignSystemSpec,
  dark~ : Bool = false,
  window_active~ : Bool = true,
  reduce_motion~ : Bool = false,
  rtl~ : Bool = false,
  safe_area~ : (Double, Double, Double, Double) = (0.0, 0.0, 0.0, 0.0),
) -> StyleState[Node] {
  {
    engine: @FabricStyle.StyleEngine::new(design?),
    scoped_engines: Map([]),
    transitions: @FabricStyle.TransitionTracker::new(),
    animated_overrides: Map([]),
    class_flags_cache: Map([]),
    pending_visual_applies: [],
    pending_motion_visuals: [],
    pending_motion_keyframes: [],
    z_dirty_parents: [],
    dark,
    window_active,
    reduce_motion,
    rtl,
    safe_area,
    last_vw: -1.0,
    last_vh: -1.0,
    last_vp_bucket: -1,
    vp_breakpoint_node_count: 0,
    vp_unit_node_count: 0,
    dirty: false,
    full_dirty: true,
    style_epoch: 1UL,
    defer_visuals_until_post_layout: false,
    focus_within_tracked_count: 0,
    patches_applied: 0,
    pending_tx_anim: None,
    active_pan_id: None,
    suppress_transitions: false,
  }
}

///|
fn[Node] mark_full_style_dirty(style_state : StyleState[Node]) -> Unit {
  style_state.full_dirty = true
  style_state.dirty = true
  style_state.style_epoch += 1UL
}

///|
fn[Node] mark_z_order_dirty(
  style_state : StyleState[Node],
  parent : HostNode[Node],
) -> Unit {
  if !parent.z_order_dirty {
    parent.z_order_dirty = true
    style_state.z_dirty_parents.push(parent)
  }
}

///|
fn[Node] update_node_tracked_states(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
  ensure_listener : (HostNode[Node]) -> Unit,
  live : HostNode[Node],
  next_tracked : UInt32,
) -> Unit {
  if live.tracked_states != next_tracked {
    let had_fw = (live.tracked_states & @Tailwind.TW_STATE_FOCUS_WITHIN) != 0U
    let has_fw = (next_tracked & @Tailwind.TW_STATE_FOCUS_WITHIN) != 0U
    if !had_fw && has_fw {
      style_state.focus_within_tracked_count += 1
    } else if had_fw && !has_fw && style_state.focus_within_tracked_count > 0 {
      style_state.focus_within_tracked_count -= 1
    }
    live.tracked_states = next_tracked
    (host.set_tracked_states)(live.node, next_tracked)
    ensure_listener(live)
  }
}

///|
fn[Node] finalize_pending_visuals(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
) -> Unit {
  if !style_state.pending_visual_applies.is_empty() {
    let pending = style_state.pending_visual_applies.copy()
    style_state.pending_visual_applies.clear()
    for item in pending {
      let (live, vis, patch) = item
      if !live.disposed {
        (host.apply_visuals)(live.node, vis, patch)
      }
    }
  }
  if !style_state.pending_motion_visuals.is_empty() {
    let pending_m = style_state.pending_motion_visuals.copy()
    style_state.pending_motion_visuals.clear()
    match host.motion {
      Some(m) =>
        for item in pending_m {
          let (live, prev_vis, next_vis, patch, tr) = item
          if !live.disposed {
            (m.animate_visuals)(live.node, prev_vis, next_vis, patch, tr)
          }
        }
      None => ()
    }
  }
  if !style_state.pending_motion_keyframes.is_empty() {
    let pending_kf = style_state.pending_motion_keyframes.copy()
    style_state.pending_motion_keyframes.clear()
    match host.motion {
      Some(m) =>
        for item in pending_kf {
          let (live, anim_opt) = item
          if !live.disposed {
            match anim_opt {
              None => {
                live.last_synced_keyframe = None
                live.last_keyframe_w = 0.0
                live.last_keyframe_h = 0.0
                (m.sync_keyframe_animation)(live.node, None)
              }
              Some(_) => {
                live.last_synced_keyframe = anim_opt
                match live.last_frame {
                  Some(lf) => {
                    live.last_keyframe_w = lf.w
                    live.last_keyframe_h = lf.h
                  }
                  None => ()
                }
                (m.sync_keyframe_animation)(live.node, anim_opt)
              }
            }
          }
        }
      None => ()
    }
  }
}

///|
fn[Node] sync_z_order_parents(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
) -> Unit {
  if style_state.z_dirty_parents.is_empty() {
    return
  }
  let dirty_list = style_state.z_dirty_parents.copy()
  style_state.z_dirty_parents.clear()
  for parent in dirty_list {
    if parent.disposed || !parent.z_order_dirty {
      continue
    }
    parent.z_order_dirty = false
    let n = parent.children.length()
    if n <= 1 {
      if n == 1 {
        let single_z = effective_z_index(parent.children[0])
        if single_z != 0 {
          parent.has_custom_z_order = true
          parent.native_child_order.clear()
          parent.native_child_order.push(parent.children[0].id)
        } else {
          parent.has_custom_z_order = false
          parent.native_child_order.clear()
        }
      } else {
        parent.has_custom_z_order = false
        parent.native_child_order.clear()
      }
      continue
    }
    let mut any_nonzero = false
    for c in parent.children {
      if effective_z_index(c) != 0 {
        any_nonzero = true
        break
      }
    }
    if !any_nonzero && !parent.has_custom_z_order {
      continue
    }
    if !parent.has_custom_z_order {
      parent.native_child_order.clear()
      for c in parent.children {
        parent.native_child_order.push(c.id)
      }
      parent.has_custom_z_order = true
    }
    // Stable insertion sort ascending by effective_z_index (preserves DOM order for ties).
    let desired : Array[HostNode[Node]] = Array(capacity=n)
    for c in parent.children {
      desired.push(c)
    }
    for i in 1..<n {
      let cur = desired[i]
      let cur_z = effective_z_index(cur)
      let mut j = i
      while j > 0 && effective_z_index(desired[j - 1]) > cur_z {
        desired[j] = desired[j - 1]
        j -= 1
      }
      desired[j] = cur
    }
    // Find longest already-matching prefix between native_child_order and desired.
    let same_len = parent.native_child_order.length() == n
    let mut prefix = 0
    if same_len {
      while prefix < n &&
            parent.native_child_order[prefix] == desired[prefix].id {
        prefix += 1
      }
    }
    if prefix < n {
      let start_idx = if same_len { prefix + 1 } else { 1 }
      for j in start_idx..<n {
        (host.bring_to_front)(parent.node, desired[j].node)
      }
      parent.native_child_order.clear()
      for c in desired {
        parent.native_child_order.push(c.id)
      }
    }
    if !any_nonzero {
      parent.has_custom_z_order = false
      parent.native_child_order.clear()
    }
  }
}

///|
fn default_chrome_for_kind(
  _kind : @UiHostCore.NativeKind,
  _props : Map[String, @UiHostCore.HostProp],
) -> @FabricStyle.ChromeMode {
  Styled
}

///|
fn default_row_for_kind(
  kind : @UiHostCore.NativeKind,
  props : Map[String, @UiHostCore.HostProp],
) -> Bool {
  match kind {
    HStack => true
    RowButton | Link =>
      !(props.get("custom:__box_col") is Some(CustomProp(_, Str("1"))))
    Scroll =>
      match props.get("horizontal") {
        Some(Horizontal(true)) => true
        _ => false
      }
    _ => false
  }
}

///|
fn map_font_weight_num(w : @UiHostCore.FontWeight) -> Int32 {
  match w {
    Regular => 400
    Medium => 500
    Semibold => 600
    Bold => 700
  }
}

///|
fn map_align_to_tw(a : @UiHostCore.Align) -> @TailwindTokens.AlignItems {
  match a {
    Start => FlexStart
    Center => Center
    End => FlexEnd
    Stretch => Stretch
  }
}

///|
fn map_justify_to_tw(j : @UiHostCore.Justify) -> @TailwindTokens.JustifyContent {
  match j {
    Start => FlexStart
    Center => Center
    End => FlexEnd
    SpaceBetween => SpaceBetween
    SpaceAround => SpaceAround
    SpaceEvenly => SpaceEvenly
  }
}

///|
fn map_wrap_to_tw(w : @UiHostCore.WrapMode) -> @TailwindTokens.FlexWrap {
  match w {
    NoWrap => NoWrap
    Wrap => Wrap
  }
}

///|
fn base_patch_from_legacy_props(
  kind : @UiHostCore.NativeKind,
  props : Map[String, @UiHostCore.HostProp],
) -> @FabricStyle.StylePatch? {
  if props.is_empty() {
    if kind == RowButton || kind == Link {
      return Some({
        ..@FabricStyle.StylePatch::empty(),
        align_items: Override(Center),
      })
    }
    return None
  }
  let mut has_any = false
  let mut width : @FabricStyle.PropOverride[@TailwindTokens.CssLength] = Unchanged
  let mut height : @FabricStyle.PropOverride[@TailwindTokens.CssLength] = Unchanged
  let mut min_width : @FabricStyle.PropOverride[@TailwindTokens.CssLength] = Unchanged
  let mut max_width : @FabricStyle.PropOverride[@TailwindTokens.CssLength] = Unchanged
  let mut min_height : @FabricStyle.PropOverride[@TailwindTokens.CssLength] = Unchanged
  let mut max_height : @FabricStyle.PropOverride[@TailwindTokens.CssLength] = Unchanged
  let mut padding : @FabricStyle.PropOverride[@Taffy.Edges] = Unchanged
  let mut gap_row : @FabricStyle.PropOverride[Double] = Unchanged
  let mut gap_col : @FabricStyle.PropOverride[Double] = Unchanged
  let mut has_row_gap = false
  let mut has_col_gap = false
  let mut flex_grow : @FabricStyle.PropOverride[Double] = Unchanged
  let mut has_flex_grow = false
  let mut flex_shrink : @FabricStyle.PropOverride[Double] = Unchanged
  let mut align_items : @FabricStyle.PropOverride[@TailwindTokens.AlignItems] = Unchanged
  let mut has_align = false
  let mut fill_cross_opt : Bool? = None
  let mut is_box_col = false
  let mut justify_content : @FabricStyle.PropOverride[
    @TailwindTokens.JustifyContent,
  ] = Unchanged
  let mut flex_wrap : @FabricStyle.PropOverride[@TailwindTokens.FlexWrap] = Unchanged
  let mut corner_radius : @FabricStyle.PropOverride[Double] = Unchanged
  let mut opacity : @FabricStyle.PropOverride[Double] = Unchanged
  let mut font_size : @FabricStyle.PropOverride[Double] = Unchanged
  let mut font_weight : @FabricStyle.PropOverride[Int32] = Unchanged
  let mut has_tr = false
  let mut tx = 0.0
  let mut ty = 0.0
  let mut sx = 1.0
  let mut sy = 1.0
  for k, prop in props {
    match k {
      "width" =>
        if prop is Width(v) && v > 0.0 {
          width = Override(Points(v))
          has_any = true
        }
      "height" =>
        if prop is Height(v) && v > 0.0 {
          height = Override(Points(v))
          has_any = true
        }
      "min_width" =>
        if prop is MinWidth(v) && v > 0.0 {
          min_width = Override(Points(v))
          has_any = true
        }
      "max_width" =>
        if prop is MaxWidth(v) && v > 0.0 {
          max_width = Override(Points(v))
          has_any = true
        }
      "min_height" =>
        if prop is MinHeight(v) && v > 0.0 {
          min_height = Override(Points(v))
          has_any = true
        }
      "max_height" =>
        if prop is MaxHeight(v) && v > 0.0 {
          max_height = Override(Points(v))
          has_any = true
        }
      "padding" =>
        if prop is Padding(ins) {
          padding = Override({
            top: ins.top,
            right: ins.right,
            bottom: ins.bottom,
            left: ins.left,
          })
          has_any = true
        }
      "spacing" =>
        if prop is Spacing(v) {
          if !has_row_gap {
            gap_row = Override(v)
          }
          if !has_col_gap {
            gap_col = Override(v)
          }
          has_any = true
        }
      "row_gap" =>
        if prop is RowGap(v) {
          gap_row = Override(v)
          has_row_gap = true
          has_any = true
        }
      "column_gap" =>
        if prop is ColumnGap(v) {
          gap_col = Override(v)
          has_col_gap = true
          has_any = true
        }
      "flex_grow" =>
        if prop is FlexGrow(v) {
          flex_grow = Override(v)
          has_flex_grow = true
          has_any = true
        }
      "grow" =>
        if !has_flex_grow && prop is Grow(true) {
          flex_grow = Override(1.0)
          has_any = true
        }
      "flex_shrink" =>
        if prop is FlexShrink(v) {
          flex_shrink = Override(v)
          has_any = true
        }
      "align" =>
        if prop is Align(a) {
          align_items = Override(map_align_to_tw(a))
          has_align = true
          has_any = true
        }
      "fill_cross" => if prop is FillCross(fc) { fill_cross_opt = Some(fc) }
      "custom:__box_col" =>
        if prop is CustomProp(_, Str("1")) {
          is_box_col = true
        }
      "justify" =>
        if prop is Justify(j) {
          justify_content = Override(map_justify_to_tw(j))
          has_any = true
        }
      "wrap" =>
        if prop is Wrap(w) {
          flex_wrap = Override(map_wrap_to_tw(w))
          has_any = true
        }
      "corner_radius" =>
        if prop is CornerRadius(r) && r > 0.0 {
          corner_radius = Override(r)
          has_any = true
        }
      "opacity" =>
        if prop is Opacity(op) {
          opacity = Override(op)
          has_any = true
        }
      "font_size" =>
        if prop is FontSize(sz) && sz > 0.0 {
          font_size = Override(sz)
          has_any = true
        }
      "font_weight" =>
        if prop is FontWeight(w) {
          font_weight = Override(map_font_weight_num(w))
          has_any = true
        }
      "translate_x" =>
        if prop is TranslateX(v) {
          tx = v
          has_tr = true
        }
      "translate_y" =>
        if prop is TranslateY(v) {
          ty = v
          has_tr = true
        }
      "scale_x" =>
        if prop is ScaleX(v) {
          sx = v
          has_tr = true
        }
      "scale_y" =>
        if prop is ScaleY(v) {
          sy = v
          has_tr = true
        }
      _ => ()
    }
  }
  if !has_align {
    if (kind == RowButton || kind == Link) && !is_box_col {
      align_items = match fill_cross_opt {
        Some(true) => Override(Stretch)
        _ => Override(Center)
      }
      has_any = true
    } else if (
        kind == VStack || kind == HStack || kind == Form || kind is Landmark(_)
      ) &&
      fill_cross_opt == Some(false) {
      align_items = Override(FlexStart)
      has_any = true
    }
  }
  let mut transform : @FabricStyle.PropOverride[@FabricStyle.Transform2D] = Unchanged
  if has_tr {
    transform = Override({ tx, ty, sx, sy, rotate_deg: 0.0, })
    has_any = true
  }
  if !has_any {
    return None
  }
  Some({
    ..@FabricStyle.StylePatch::empty(),
    width,
    height,
    min_width,
    max_width,
    min_height,
    max_height,
    padding,
    gap_row,
    gap_col,
    flex_grow,
    flex_shrink,
    align_items,
    justify_content,
    flex_wrap,
    corner_radius,
    opacity,
    font_size,
    font_weight,
    transform,
  })
}

///|
fn[Node] collect_focus_within_from_active(
  active_focused : HostNode[Node]?,
  out : Map[Int32, Bool],
) -> Unit {
  let mut cur = active_focused
  while cur is Some(live) {
    if !live.disposed {
      out[live.id] = true
    }
    cur = live.parent
  }
}

///|
fn[Node] node_state_mask(
  live : HostNode[Node],
  window_active : Bool,
  focus_within : Bool,
) -> UInt32 {
  let mut mask : UInt32 = 0U
  if live.hovered {
    mask = mask | @Tailwind.TW_STATE_HOVERED
  }
  if live.pressed {
    mask = mask | @Tailwind.TW_STATE_PRESSED
  }
  if live.focused {
    mask = mask | @Tailwind.TW_STATE_FOCUSED
  }
  if live.focus_visible {
    mask = mask | @Tailwind.TW_STATE_FOCUS_VISIBLE
  }
  if live.focused || focus_within {
    mask = mask | @Tailwind.TW_STATE_FOCUS_WITHIN
  }
  match live.props.get("disabled") {
    Some(Disabled(true)) => mask = mask | @Tailwind.TW_STATE_DISABLED
    _ => ()
  }
  match live.props.get("checked") {
    Some(Checked(true)) => mask = mask | @Tailwind.TW_STATE_CHECKED
    _ => ()
  }
  match live.props.get("selected") {
    Some(Selected(s)) if !s.is_empty() =>
      mask = mask | @Tailwind.TW_STATE_SELECTED
    _ =>
      match live.props.get("surface") {
        Some(Surface(SelectedRow)) => mask = mask | @Tailwind.TW_STATE_SELECTED
        _ => ()
      }
  }
  match live.data_state {
    "checked" => mask = mask | @Tailwind.TW_STATE_CHECKED
    "selected" | "active" => mask = mask | @Tailwind.TW_STATE_SELECTED
    "disabled" => mask = mask | @Tailwind.TW_STATE_DISABLED
    "open" =>
      mask = mask | @Tailwind.TW_STATE_OPEN | @Tailwind.TW_STATE_EXPANDED
    "indeterminate" => mask = mask | @Tailwind.TW_STATE_INDETERMINATE
    "invalid" => mask = mask | @Tailwind.TW_STATE_INVALID
    _ => ()
  }
  if !window_active {
    mask = mask | @FabricStyle.STATE_WINDOW_INACTIVE
  }
  mask
}

///|
fn is_style_trigger_prop(key : String) -> Bool {
  match key {
    "class"
    | "chrome"
    | "disabled"
    | "checked"
    | "selected"
    | "surface"
    | "variant"
    | "padding"
    | "spacing"
    | "row_gap"
    | "column_gap"
    | "width"
    | "height"
    | "min_width"
    | "max_width"
    | "min_height"
    | "max_height"
    | "grow"
    | "flex_grow"
    | "flex_shrink"
    | "align"
    | "justify"
    | "wrap"
    | "corner_radius"
    | "font_size"
    | "font_weight" => true
    _ => false
  }
}

///|
fn inherited_has_text_overrides(
  inherited : @FabricStyle.InheritedContext,
) -> Bool {
  inherited.text_color.a() > 0 ||
  inherited.font_size > 0.0 ||
  inherited.font_weight > 0 ||
  inherited.italic ||
  inherited.font_family is Some(_) ||
  inherited.line_height > 0.0 ||
  inherited.line_height_ratio > 0.0 ||
  inherited.letter_spacing != 0.0 ||
  inherited.text_align != 0 ||
  inherited.text_transform != 0
}

///|
fn taffy_geometry_equal(
  a : @Taffy.LayoutStyle?,
  b : @Taffy.LayoutStyle?,
) -> Bool {
  match (a, b) {
    (None, None) => true
    (Some(sa), Some(sb)) => @FabricStyle.layout_geometry_equal(sa, sb)
    _ => false
  }
}

///|
fn should_apply_host_layout(
  engine_layout : Bool,
  kind : @UiHostCore.NativeKind,
) -> Bool {
  if !engine_layout {
    return true
  }
  match kind {
    Label | Paragraph | Heading(_) | TextField | Custom(_) => true
    _ => false
  }
}

///|
fn[Node] resolve_single_styled_node(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
  node_engine : @FabricStyle.StyleEngine,
  node_scope : String?,
  mark_needs_layout : (() -> Unit)?,
  ensure_listener : (HostNode[Node]) -> Unit,
  live : HostNode[Node],
  node_inherited : @FabricStyle.InheritedContext,
  pos_mask : UInt32,
  focus_within : Bool,
) -> (Bool, @FabricStyle.InheritedContext) {
  let mut layout_changed = false
  live.last_node_inherited = Some(node_inherited)
  live.last_pos_mask = pos_mask
  live.last_scope = node_scope
  let self_styled = !live.class_name.is_empty() ||
    live.chrome_override is Some(_)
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
  let resolved = node_engine.resolve(
    class_str=live.class_name,
    base_patch?,
    inherited=node_inherited,
    states=node_state_mask(live, style_state.window_active, focus_within),
    position=pos_mask,
    data_attrs?,
    default_chrome=default_chrome_for_kind(live.kind, live.props),
    chrome_override?=live.chrome_override,
    default_row=default_row_for_kind(live.kind, live.props),
    default_align_center~,
  )
  live.last_child_inherited = Some(resolved.child_inherited)
  update_node_tracked_states(
    host,
    style_state,
    ensure_listener,
    live,
    resolved.tracked_states,
  )
  let prev_visuals = live.committed_visuals
  // Tailwind `hidden` lowers to `LayoutDisplay::DisplayNone` (layout only), while
  // native hosts hide views via `NodeVisuals.view.hidden`; mirror it so
  // `display: none` subtrees do not keep painting at their stale frames.
  let hidden_synced_visuals : @FabricStyle.NodeVisuals = if resolved.layout.display ==
    @Taffy.LayoutDisplay::DisplayNone &&
    !resolved.visuals.view.hidden {
    { ..resolved.visuals, view: { ..resolved.visuals.view, hidden: true, }, }
  } else {
    resolved.visuals
  }
  // Apply active per-session AnimValue / direct visual channel overrides ON TOP
  // of Tailwind classes so `run_style_pass` never clobbers animated channels.
  let resolved_visuals = match style_state.animated_overrides.get(live.id) {
    Some(ov) => apply_animated_overrides(hidden_synced_visuals, ov)
    None => hidden_synced_visuals
  }
  let pan_tracking = style_state.active_pan_id == Some(live.id)
  let (effective_visuals, vpatch, vchanged, delegated_tr) = match host.motion {
    Some(_) => {
      style_state.transitions.remove_node(live.id)
      let target_vis = resolved_visuals
      let (vp, vc) = @FabricStyle.diff_visuals(prev_visuals, target_vis)
      let tr = match prev_visuals {
        Some(_) if vc && !style_state.suppress_transitions =>
          resolve_effective_visual_transition(
            live.props,
            target_vis,
            style_state.pending_tx_anim,
            style_state.reduce_motion,
            pan_tracking,
          )
        _ => None
      }
      (target_vis, vp, vc, tr)
    }
    None => {
      let target_vis = match prev_visuals {
        Some(_) if !style_state.suppress_transitions =>
          match
            resolve_effective_visual_transition(
              live.props,
              resolved_visuals,
              style_state.pending_tx_anim,
              style_state.reduce_motion,
              pan_tracking,
            ) {
            Some(tr) if resolved_visuals.transition is None =>
              match tr {
                Immediate => resolved_visuals
                Timing(duration_ms~, delay_ms~, easing~) => {
                  let spec : @TailwindTokens.TransitionSpec = match easing {
                    Spring(stiffness~, damping~, mass~) =>
                      {
                        duration_ms,
                        delay_ms,
                        spring: Some((stiffness, damping, mass)),
                      }
                    _ => { duration_ms, delay_ms, spring: None, }
                  }
                  {
                    ..resolved_visuals,
                    transition: Some(spec),
                    transition_property: Some("all"),
                  }
                }
                Spring(stiffness~, damping~, mass~, ..) => {
                  let spec : @TailwindTokens.TransitionSpec = {
                    duration_ms: 0.0,
                    delay_ms: 0.0,
                    spring: Some((stiffness, damping, mass)),
                  }
                  {
                    ..resolved_visuals,
                    transition: Some(spec),
                    transition_property: Some("all"),
                  }
                }
              }
            _ => resolved_visuals
          }
        _ => resolved_visuals
      }
      let eff = style_state.transitions.sync_target(
        live.id,
        prev_visuals,
        target_vis,
        reduce_motion=style_state.reduce_motion ||
          pan_tracking ||
          style_state.suppress_transitions,
      )
      let eff_final = match style_state.animated_overrides.get(live.id) {
        Some(ov) => apply_animated_overrides(eff, ov)
        None => eff
      }
      let (vp, vc) = @FabricStyle.diff_visuals(prev_visuals, eff_final)
      (eff_final, vp, vc, None)
    }
  }
  let visual_only = if !vchanged {
    true
  } else {
    match prev_visuals {
      Some(_) => vpatch.is_visual_only_from(prev_visuals)
      None => !node_uses_host_measure(live.kind)
    }
  }
  let prev_eff_z = effective_z_index(live)
  let prev_sc = node_creates_stacking_context(live)
  if vchanged {
    live.committed_visuals = Some(effective_visuals)
    style_state.patches_applied += 1
    let defer_apply = style_state.defer_visuals_until_post_layout &&
      (visual_only || !node_uses_host_measure(live.kind))
    if defer_apply {
      style_state.pending_visual_applies.push((live, effective_visuals, vpatch))
    } else {
      (host.apply_visuals)(live.node, effective_visuals, vpatch)
    }
    match (host.motion, prev_visuals, delegated_tr) {
      (Some(_m), Some(prev_vis), Some(tr)) =>
        style_state.pending_motion_visuals.push(
          (live, prev_vis, effective_visuals, vpatch, tr),
        )
      _ => ()
    }
  }
  if host.motion is Some(_) {
    let desired_kf : String? = if style_state.reduce_motion {
      None
    } else {
      effective_visuals.animation
    }
    if live.active_keyframe_anim != desired_kf {
      live.active_keyframe_anim = desired_kf
      if desired_kf is None {
        live.last_synced_keyframe = None
        live.last_keyframe_w = 0.0
        live.last_keyframe_h = 0.0
      }
      style_state.pending_motion_keyframes.push((live, desired_kf))
    }
  }
  let next_layout : @Taffy.LayoutStyle? = if self_styled {
    Some(resolved.layout)
  } else {
    None
  }
  let geom_changed = if live.resolved_layout != next_layout {
    let gc = !taffy_geometry_equal(live.resolved_layout, next_layout)
    live.resolved_layout = next_layout
    if (gc || !host.engine_layout) &&
      should_apply_host_layout(host.engine_layout, live.kind) {
      (host.apply_layout)(live.node, next_layout)
    }
    gc
  } else {
    false
  }
  sync_node_z_after_change(style_state, live, prev_eff_z, prev_sc)
  if geom_changed || !visual_only {
    live.style_dirty = true
    if !visual_only {
      live.content_dirty = true
    }
    mark_node_layout_dirty(live)
    layout_changed = true
    match mark_needs_layout {
      Some(f) => f()
      None => ()
    }
  }
  match live.props.get("custom:__rich_runs") {
    Some(CustomProp(_, Str(raw))) if !raw.is_empty() => {
      let decoded = @UiHostCore.decode_rich_runs(raw)
      let out : Array[@UiHostCore.ResolvedRichRun] = []
      let cur_states = node_state_mask(
        live,
        style_state.window_active,
        focus_within,
      )
      for r in decoded {
        let run_res = node_engine.resolve(
          class_str=r.class,
          inherited=resolved.child_inherited,
          states=cur_states,
          position=0U,
          default_chrome=Styled,
          default_row=false,
        )
        let fg = if run_res.visuals.text.color_explicit {
          run_res.visuals.text.color
        } else {
          @TailwindTokens.RgbaColor::transparent()
        }
        let bg = run_res.visuals.view.background
        let deco = if run_res.visuals.text.text_decoration != 0 {
          run_res.visuals.text.text_decoration
        } else {
          resolved.visuals.text.text_decoration
        }
        out.push({
          text: r.text,
          font_size: run_res.visuals.text.font_size,
          font_weight: run_res.visuals.text.font_weight,
          italic: run_res.visuals.text.italic,
          font_family: run_res.visuals.text.font_family.unwrap_or(""),
          fg_r: fg.r(),
          fg_g: fg.g(),
          fg_b: fg.b(),
          fg_a: fg.a(),
          bg_r: bg.r(),
          bg_g: bg.g(),
          bg_b: bg.b(),
          bg_a: bg.a(),
          decoration: deco,
          letter_spacing: run_res.visuals.text.letter_spacing,
          text_transform: run_res.visuals.text.text_transform,
        })
      }
      let encoded = @UiHostCore.encode_resolved_rich_runs(out)
      if encoded != live.last_rich_resolved {
        live.last_rich_resolved = encoded
        (host.set_prop)(live.node, CustomProp("__rich_resolved", Str(encoded)))
        live.content_dirty = true
        live.style_dirty = true
        mark_node_layout_dirty(live)
        layout_changed = true
        match mark_needs_layout {
          Some(f) => f()
          None => ()
        }
      }
    }
    _ =>
      if !live.last_rich_resolved.is_empty() {
        live.last_rich_resolved = ""
        (host.set_prop)(live.node, CustomProp("__rich_resolved", Str("")))
        live.content_dirty = true
        live.style_dirty = true
        mark_node_layout_dirty(live)
        layout_changed = true
        match mark_needs_layout {
          Some(f) => f()
          None => ()
        }
      }
  }
  (layout_changed, resolved.child_inherited)
}

///|
fn[Node] resolve_style_subtree(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
  active_engine : @FabricStyle.StyleEngine,
  active_scope : String?,
  mark_needs_layout : (() -> Unit)?,
  ensure_listener : (HostNode[Node]) -> Unit,
  nodes : Array[HostNode[Node]],
  inherited : @FabricStyle.InheritedContext,
  ancestor_styled : Bool,
  focus_within_ids : Map[Int32, Bool],
  force_subtree : Bool,
  parent_pos_dirty : Bool,
) -> Bool {
  let mut layout_changed = false
  let count = nodes.length()
  let has_inherited_text = ancestor_styled &&
    inherited_has_text_overrides(inherited)
  for idx in 0..<count {
    let live = nodes[idx]
    if live.disposed {
      continue
    }
    let epoch_stale = live.last_style_epoch != style_state.style_epoch
    // G-01 fast path: skip completely untouched subtrees in O(1).
    if !force_subtree &&
      !epoch_stale &&
      (!parent_pos_dirty || !live.has_pos_variant) &&
      !live.node_style_dirty &&
      !live.descendant_style_dirty {
      continue
    }
    let mut pos_mask : UInt32 = 0U
    if idx == 0 {
      pos_mask = pos_mask | @Tailwind.TW_POS_FIRST
    }
    if idx + 1 == count {
      pos_mask = pos_mask | @Tailwind.TW_POS_LAST
    }
    if count == 1 {
      pos_mask = pos_mask | @Tailwind.TW_POS_ONLY
    }
    if idx % 2 == 0 {
      pos_mask = pos_mask | @Tailwind.TW_POS_ODD
    } else {
      pos_mask = pos_mask | @Tailwind.TW_POS_EVEN
    }
    let pos_changed = parent_pos_dirty &&
      live.has_pos_variant &&
      live.last_pos_mask != pos_mask
    let (node_engine, node_inherited, node_scope) = match live.theme_scope {
      Some(scope) =>
        match style_state.scoped_engines.get(scope) {
          Some((scoped_eng, dark_opt)) => {
            let eff_inh = match dark_opt {
              Some(d) => { ..inherited, dark: d, }
              None => inherited
            }
            (scoped_eng, eff_inh, Some(scope))
          }
          None => (active_engine, inherited, active_scope)
        }
      None => (active_engine, inherited, active_scope)
    }
    // Descendant-only dirty fast path: skip resolving `live` itself and walk
    // straight into its children with cached inherited context.
    if !force_subtree && !epoch_stale && !live.node_style_dirty && !pos_changed {
      let child_pos_dirty = live.children_pos_dirty
      live.descendant_style_dirty = false
      live.children_pos_dirty = false
      if !live.children.is_empty() {
        let next_inh = live.last_child_inherited.unwrap_or(node_inherited)
        let next_anc_styled = live.last_child_inherited is Some(_) ||
          ancestor_styled
        if resolve_style_subtree(
            host,
            style_state,
            node_engine,
            node_scope,
            mark_needs_layout,
            ensure_listener,
            live.children,
            next_inh,
            next_anc_styled,
            focus_within_ids,
            false,
            child_pos_dirty,
          ) {
          layout_changed = true
        }
      }
      continue
    }
    let prev_child_inherited = live.last_child_inherited
    let prev_passthrough_inherited = live.last_passthrough_inherited
    let prev_scope = live.last_scope
    let prev_ancestor_styled = live.last_ancestor_styled
    let child_pos_dirty = live.children_pos_dirty
    live.node_style_dirty = false
    live.descendant_style_dirty = false
    live.children_pos_dirty = false
    live.last_ancestor_styled = ancestor_styled
    live.last_style_epoch = style_state.style_epoch
    let has_rich = live.props.get("custom:__rich_runs")
      is Some(CustomProp(_, Str(raw_rich))) &&
      !raw_rich.is_empty()
    let self_styled = !live.class_name.is_empty() ||
      live.chrome_override is Some(_) ||
      has_rich ||
      !live.last_rich_resolved.is_empty()
    let apply_inherited_label = !self_styled &&
      has_inherited_text &&
      (live.kind == Label || live.kind == Paragraph || live.kind is Heading(_))
    if !self_styled && !apply_inherited_label {
      live.last_node_inherited = None
      live.last_child_inherited = None
      live.last_passthrough_inherited = Some(node_inherited)
      live.last_pos_mask = pos_mask
      live.last_scope = node_scope
      let prev_eff_z = effective_z_index(live)
      let prev_sc = node_creates_stacking_context(live)
      let mut reset_affects_layout = false
      if live.committed_visuals is Some(prev_vis) {
        style_state.transitions.remove_node(live.id)
        let base_reset : @FabricStyle.NodeVisuals = {
          ..@FabricStyle.NodeVisuals::default(),
          chrome_mode: default_chrome_for_kind(live.kind, live.props),
        }
        let reset_vis = match style_state.animated_overrides.get(live.id) {
          Some(ov) => apply_animated_overrides(base_reset, ov)
          None => base_reset
        }
        let (vpatch, vchanged) = @FabricStyle.diff_visuals(
          Some(prev_vis),
          reset_vis,
        )
        if vchanged {
          reset_affects_layout = !vpatch.is_visual_only_from(Some(prev_vis))
          style_state.patches_applied += 1
          let defer_apply = style_state.defer_visuals_until_post_layout &&
            (!reset_affects_layout || !node_uses_host_measure(live.kind))
          if defer_apply {
            style_state.pending_visual_applies.push((live, reset_vis, vpatch))
          } else {
            (host.apply_visuals)(live.node, reset_vis, vpatch)
          }
        }
        live.committed_visuals = None
      }
      if live.resolved_layout is Some(_) {
        live.resolved_layout = None
        if should_apply_host_layout(host.engine_layout, live.kind) {
          (host.apply_layout)(live.node, None)
        }
        if !host.engine_layout {
          for k, prop in live.props {
            if k != "class" && k != "chrome" && is_layout_style_prop(k) {
              (host.set_prop)(live.node, prop)
            }
          }
        }
        live.style_dirty = true
        if reset_affects_layout {
          live.content_dirty = true
        }
        mark_node_layout_dirty(live)
        layout_changed = true
        match mark_needs_layout {
          Some(f) => f()
          None => ()
        }
      } else if reset_affects_layout {
        live.style_dirty = true
        live.content_dirty = true
        mark_node_layout_dirty(live)
        layout_changed = true
        match mark_needs_layout {
          Some(f) => f()
          None => ()
        }
      }
      sync_node_z_after_change(style_state, live, prev_eff_z, prev_sc)
      update_node_tracked_states(host, style_state, ensure_listener, live, 0U)
      let child_force = force_subtree ||
        epoch_stale ||
        prev_child_inherited is Some(_) ||
        prev_passthrough_inherited != Some(node_inherited) ||
        prev_scope != node_scope ||
        prev_ancestor_styled != ancestor_styled
      if !live.children.is_empty() {
        if resolve_style_subtree(
            host,
            style_state,
            node_engine,
            node_scope,
            mark_needs_layout,
            ensure_listener,
            live.children,
            node_inherited,
            ancestor_styled,
            focus_within_ids,
            child_force,
            child_pos_dirty,
          ) {
          layout_changed = true
        }
      }
      continue
    }
    live.last_passthrough_inherited = None
    let (node_layout_changed, child_inherited) = resolve_single_styled_node(
      host,
      style_state,
      node_engine,
      node_scope,
      mark_needs_layout,
      ensure_listener,
      live,
      node_inherited,
      pos_mask,
      if focus_within_ids.is_empty() {
        false
      } else {
        focus_within_ids.get(live.id).unwrap_or(false)
      },
    )
    if node_layout_changed {
      layout_changed = true
    }
    let child_force = force_subtree ||
      epoch_stale ||
      prev_child_inherited != Some(child_inherited) ||
      prev_scope != node_scope
    if !live.children.is_empty() {
      if resolve_style_subtree(
          host,
          style_state,
          node_engine,
          node_scope,
          mark_needs_layout,
          ensure_listener,
          live.children,
          child_inherited,
          true,
          focus_within_ids,
          child_force,
          child_pos_dirty,
        ) {
        layout_changed = true
      }
    }
  }
  layout_changed
}

///|
fn[Node] run_targeted_style_pass(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
  mark_needs_layout : (() -> Unit)?,
  ensure_listener : (HostNode[Node]) -> Unit,
  live : HostNode[Node],
) -> Bool {
  if live.disposed {
    return false
  }
  guard live.last_node_inherited is Some(node_inherited) else { return false }
  let has_rich = live.props.get("custom:__rich_runs")
    is Some(CustomProp(_, Str(raw_rich))) &&
    !raw_rich.is_empty()
  let self_styled = !live.class_name.is_empty() ||
    live.chrome_override is Some(_) ||
    has_rich ||
    !live.last_rich_resolved.is_empty()
  let apply_inherited_label = !self_styled &&
    inherited_has_text_overrides(node_inherited) &&
    (live.kind == Label || live.kind == Paragraph || live.kind is Heading(_))
  if !self_styled && !apply_inherited_label {
    return false
  }
  let node_engine = match live.last_scope {
    Some(scope) =>
      match style_state.scoped_engines.get(scope) {
        Some((scoped_eng, _)) => scoped_eng
        None => style_state.engine
      }
    None => style_state.engine
  }
  let prev_child_inherited = live.last_child_inherited
  live.node_style_dirty = false
  live.last_style_epoch = style_state.style_epoch
  let (layout_changed, child_inherited) = resolve_single_styled_node(
    host,
    style_state,
    node_engine,
    live.last_scope,
    mark_needs_layout,
    ensure_listener,
    live,
    node_inherited,
    live.last_pos_mask,
    live.focused,
  )
  let mut any_layout_changed = layout_changed
  if !live.children.is_empty() && prev_child_inherited != Some(child_inherited) {
    if resolve_style_subtree(
        host,
        style_state,
        node_engine,
        live.last_scope,
        mark_needs_layout,
        ensure_listener,
        live.children,
        child_inherited,
        true,
        Map([]),
        true,
        false,
      ) {
      any_layout_changed = true
    }
  }
  any_layout_changed
}

///|
fn[Node] run_style_pass(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
  mark_needs_layout : (() -> Unit)?,
  ensure_listener : (HostNode[Node]) -> Unit,
  root_live : HostNode[Node],
  active_focused : HostNode[Node]?,
) -> Bool {
  let (vw, vh, _scale) = (host.viewport_size)()
  let viewport_changed = style_state.last_vw != vw || style_state.last_vh != vh
  if viewport_changed {
    let prev_bucket = style_state.last_vp_bucket
    let next_bucket = std_breakpoint_bucket(vw)
    let first_vp = style_state.last_vw < 0.0
    style_state.last_vw = vw
    style_state.last_vh = vh
    style_state.last_vp_bucket = next_bucket
    if first_vp ||
      style_state.vp_unit_node_count > 0 ||
      (next_bucket != prev_bucket && style_state.vp_breakpoint_node_count > 0) {
      mark_full_style_dirty(style_state)
    }
  }
  if !style_state.dirty &&
    !style_state.full_dirty &&
    !root_live.descendant_style_dirty &&
    !root_live.children_pos_dirty {
    style_state.suppress_transitions = false
    return false
  }
  let force_full = style_state.full_dirty
  let root_pos_dirty = root_live.children_pos_dirty
  style_state.dirty = false
  style_state.full_dirty = false
  root_live.node_style_dirty = false
  root_live.descendant_style_dirty = false
  root_live.children_pos_dirty = false
  let base_inherited : @FabricStyle.InheritedContext = {
    ..@FabricStyle.InheritedContext::default(),
    // No root text colour: text without an own or inherited colour keeps the
    // platform's scheme-aware default (labelColor, GTK theme, …).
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
  let focus_within_ids : Map[Int32, Bool] = Map([])
  collect_focus_within_from_active(active_focused, focus_within_ids)
  let changed = resolve_style_subtree(
    host,
    style_state,
    style_state.engine,
    None,
    mark_needs_layout,
    ensure_listener,
    root_live.children,
    base_inherited,
    false,
    focus_within_ids,
    force_full,
    root_pos_dirty,
  )
  style_state.suppress_transitions = false
  changed
}

///|
fn[Node] step_style_transitions(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
  nodes_by_id : Map[Int32, HostNode[Node]],
  dt_ms : Double,
) -> Bool {
  if host.motion is Some(_) {
    style_state.transitions.clear()
    return false
  }
  if !style_state.transitions.has_active() {
    return false
  }
  let updates = style_state.transitions.step(dt_ms)
  for pair in updates {
    let (id, next_vis_raw) = pair
    match nodes_by_id.get(id) {
      Some(live) if !live.disposed => {
        let next_vis = match style_state.animated_overrides.get(id) {
          Some(ov) => apply_animated_overrides(next_vis_raw, ov)
          None => next_vis_raw
        }
        let (patch, changed) = @FabricStyle.diff_visuals(
          live.committed_visuals,
          next_vis,
        )
        if changed {
          live.committed_visuals = Some(next_vis)
          style_state.patches_applied += 1
          (host.apply_visuals)(live.node, next_vis, patch)
        }
      }
      _ => ()
    }
  }
  style_state.transitions.has_active()
}

///|
priv struct StyleDriver[Node] {
  mark_full_dirty : () -> Unit
  mark_dirty : () -> Unit
  is_dirty : () -> Bool
  style_epoch : () -> UInt64
  set_dark : (Bool) -> Unit
  set_window_active : (Bool) -> Unit
  set_reduce_motion : (Bool) -> Unit
  set_rtl : (Bool) -> Unit
  set_safe_area : ((Double, Double, Double, Double)) -> Unit
  set_design : (@TailwindTokens.DesignSystemSpec) -> Unit
  set_scoped_design : (String, @TailwindTokens.DesignSystemSpec, Bool?) -> Unit
  vp_breakpoint_node_count : () -> Int32
  vp_unit_node_count : () -> Int32
  run_pass : (
    (() -> Unit)?,
    (HostNode[Node]) -> Unit,
    HostNode[Node],
    HostNode[Node]?,
  ) -> Bool
  run_targeted_pass : ((() -> Unit)?, (HostNode[Node]) -> Unit, HostNode[Node]) -> Bool
  sync_z_order : () -> Unit
  has_dirty_z_parents : () -> Bool
  mark_z_dirty : (HostNode[Node]) -> Unit
  propagate_z_upward : (HostNode[Node]) -> Unit
  finalize_visuals : () -> Unit
  has_active_transitions : () -> Bool
  step_transitions : (Map[Int32, HostNode[Node]], Double) -> Bool
  focus_within_tracked_count : () -> Int32
  remove_node_tracking : (HostNode[Node]) -> Unit
  clear_transient_state : () -> Unit
  clear_dispose_state : () -> Unit
  reset_patches_applied : () -> Unit
  patches_applied : () -> Int32
  set_commit_motion_context : (@UiHostCore.AnimTransition?, Int32?) -> Unit
  clear_pending_tx_anim : () -> Unit
  set_animated_override : (HostNode[Node], @UiHostCore.HostProp) -> Bool
  clear_animated_override : (HostNode[Node], String) -> Bool
  on_class_changed : (HostNode[Node], String) -> Unit
  clear_node_vp_dep : (HostNode[Node]) -> Unit
  allows_pointer_event : (HostNode[Node]) -> Bool
  visuals_transition_of : (HostNode[Node]) -> (
    Bool,
    @UiHostCore.AnimTransition?,
  )
  paint_color_swatch : (Node, String) -> Unit
}

///|
fn[Node] node_pointer_events(
  live : HostNode[Node],
) -> @FabricStyle.PointerEventsMode {
  match live.committed_visuals {
    Some(vis) => vis.view.pointer_events.unwrap_or(Auto)
    None => Auto
  }
}

///|
fn[Node] style_allows_pointer_event(live : HostNode[Node]) -> Bool {
  if !node_pointer_events(live).allows_self_hit() {
    return false
  }
  let mut cur = live.parent
  while cur is Some(p) {
    if !node_pointer_events(p).allows_children_hit() {
      return false
    }
    cur = p.parent
  }
  true
}

///|
fn[Node] make_fabric_style_driver(
  host : @HostDriverCore.HostOps[Node],
  style_state : StyleState[Node],
) -> StyleDriver[Node] {
  {
    mark_full_dirty: fn() { mark_full_style_dirty(style_state) },
    mark_dirty: fn() { style_state.dirty = true },
    is_dirty: fn() { style_state.dirty },
    style_epoch: fn() { style_state.style_epoch },
    set_dark: fn(v) {
      if style_state.dark != v {
        style_state.dark = v
        style_state.suppress_transitions = true
      }
    },
    set_window_active: fn(v) { style_state.window_active = v },
    set_reduce_motion: fn(v) { style_state.reduce_motion = v },
    set_rtl: fn(v) { style_state.rtl = v },
    set_safe_area: fn(v) { style_state.safe_area = v },
    set_design: fn(d) { style_state.engine.set_design(d) },
    set_scoped_design: fn(scope, d, dark_opt) {
      match style_state.scoped_engines.get(scope) {
        Some((eng, _)) => {
          eng.set_design(d)
          style_state.scoped_engines[scope] = (eng, dark_opt)
        }
        None =>
          style_state.scoped_engines[scope] = (
            @FabricStyle.StyleEngine::new(design=d),
            dark_opt,
          )
      }
    },
    vp_breakpoint_node_count: fn() { style_state.vp_breakpoint_node_count },
    vp_unit_node_count: fn() { style_state.vp_unit_node_count },
    run_pass: fn(
      mark_needs_layout,
      ensure_listener,
      root_live,
      active_focused,
    ) {
      run_style_pass(
        host, style_state, mark_needs_layout, ensure_listener, root_live, active_focused,
      )
    },
    run_targeted_pass: fn(mark_needs_layout, ensure_listener, changed) {
      run_targeted_style_pass(
        host, style_state, mark_needs_layout, ensure_listener, changed,
      )
    },
    sync_z_order: fn() { sync_z_order_parents(host, style_state) },
    has_dirty_z_parents: fn() { !style_state.z_dirty_parents.is_empty() },
    mark_z_dirty: fn(parent) { mark_z_order_dirty(style_state, parent) },
    propagate_z_upward: fn(parent) {
      propagate_z_index_upward(style_state, parent)
    },
    finalize_visuals: fn() { finalize_pending_visuals(host, style_state) },
    has_active_transitions: fn() { style_state.transitions.has_active() },
    step_transitions: fn(nodes_by_id, dt_ms) {
      step_style_transitions(host, style_state, nodes_by_id, dt_ms)
    },
    focus_within_tracked_count: fn() { style_state.focus_within_tracked_count },
    remove_node_tracking: fn(live) {
      if (live.tracked_states & @Tailwind.TW_STATE_FOCUS_WITHIN) != 0U &&
        style_state.focus_within_tracked_count > 0 {
        style_state.focus_within_tracked_count -= 1
      }
      live.tracked_states = 0U
      update_node_vp_dep(style_state, live, VP_DEP_NONE)
      live.has_pos_variant = false
      style_state.transitions.remove_node(live.id)
      style_state.animated_overrides.remove(live.id)
    },
    clear_transient_state: fn() {
      style_state.transitions.clear()
      style_state.pending_visual_applies.clear()
      style_state.pending_motion_visuals.clear()
      style_state.z_dirty_parents.clear()
      style_state.focus_within_tracked_count = 0
    },
    clear_dispose_state: fn() {
      style_state.transitions.clear()
      style_state.animated_overrides.clear()
      style_state.pending_visual_applies.clear()
      style_state.pending_motion_visuals.clear()
      style_state.pending_motion_keyframes.clear()
      style_state.z_dirty_parents.clear()
      style_state.class_flags_cache.clear()
      style_state.focus_within_tracked_count = 0
    },
    reset_patches_applied: fn() { style_state.patches_applied = 0 },
    patches_applied: fn() { style_state.patches_applied },
    set_commit_motion_context: fn(tx, pan_id) {
      style_state.pending_tx_anim = tx
      style_state.active_pan_id = pan_id
    },
    clear_pending_tx_anim: fn() { style_state.pending_tx_anim = None },
    set_animated_override: fn(live, prop) {
      let ov = match style_state.animated_overrides.get(live.id) {
        Some(existing) => existing
        None => AnimatedChannelOverrides::empty()
      }
      let matched = match prop {
        Opacity(v) => {
          ov.opacity = Some(v)
          true
        }
        TranslateX(v) => {
          ov.translate_x = Some(v)
          true
        }
        TranslateY(v) => {
          ov.translate_y = Some(v)
          true
        }
        ScaleX(v) => {
          ov.scale_x = Some(v)
          true
        }
        ScaleY(v) => {
          ov.scale_y = Some(v)
          true
        }
        _ => false
      }
      if matched {
        style_state.animated_overrides[live.id] = ov
        match live.committed_visuals {
          Some(vis) => {
            let prev_eff = effective_z_index(live)
            let prev_sc = node_creates_stacking_context(live)
            live.committed_visuals = Some(apply_animated_overrides(vis, ov))
            sync_node_z_after_change(style_state, live, prev_eff, prev_sc)
            if !style_state.z_dirty_parents.is_empty() {
              sync_z_order_parents(host, style_state)
            }
          }
          None => ()
        }
      }
      matched
    },
    clear_animated_override: fn(live, key) {
      match style_state.animated_overrides.get(live.id) {
        Some(ov) => {
          let cleared = match key {
            "opacity" => {
              ov.opacity = None
              true
            }
            "translate_x" => {
              ov.translate_x = None
              true
            }
            "translate_y" => {
              ov.translate_y = None
              true
            }
            "scale_x" => {
              ov.scale_x = None
              true
            }
            "scale_y" => {
              ov.scale_y = None
              true
            }
            _ => false
          }
          if cleared && ov.is_empty() {
            style_state.animated_overrides.remove(live.id)
          }
          cleared
        }
        None => false
      }
    },
    on_class_changed: fn(live, s) {
      let flags = cached_class_flags(style_state, s)
      update_node_vp_dep(style_state, live, flags & VP_DEP_MASK)
      live.has_pos_variant = (flags & CLASS_FLAG_POS_VARIANT) != 0
    },
    clear_node_vp_dep: fn(live) {
      update_node_vp_dep(style_state, live, VP_DEP_NONE)
      live.has_pos_variant = false
    },
    allows_pointer_event: style_allows_pointer_event,
    visuals_transition_of: fn(live) {
      match live.committed_visuals {
        Some(vis) if vis.transition_layout =>
          (true, tailwind_visuals_transition(vis))
        _ => (false, None)
      }
    },
    paint_color_swatch: fn(swatch, text) {
      paint_fabric_color_swatch(host, swatch, text)
    },
  }
}

///|
fn[Node] paint_fabric_color_swatch(
  host : @HostDriverCore.HostOps[Node],
  swatch : Node,
  text : String,
) -> Unit {
  guard @TailwindTokens.RgbaColor::parse(text) is Some(color) else { return }
  let vis : @FabricStyle.NodeVisuals = {
    ..@FabricStyle.NodeVisuals::default(),
    view: {
      ..@FabricStyle.ViewVisuals::default(),
      background: color,
      corner_radii: Some(@TailwindTokens.CornerRadiiSpec::all(4.0)),
    },
  }
  let (patch, _) = @FabricStyle.diff_visuals(None, vis)
  (host.apply_visuals)(swatch, vis, patch)
}
