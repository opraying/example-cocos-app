///|
priv struct HostFlipState {
  matched_exits : Map[String, @Taffy.Rect]
  entered_nodes : Map[Int32, Bool]
  mut pending_layout_anim : @UiHostCore.LayoutAnimationConfig?
  mut captured_in_batch : Bool
}

///|
fn HostFlipState::new() -> HostFlipState {
  {
    matched_exits: Map([]),
    entered_nodes: Map([]),
    pending_layout_anim: None,
    captured_in_batch: false,
  }
}

///|
fn HostFlipState::clear(self : HostFlipState) -> Unit {
  self.matched_exits.clear()
  self.entered_nodes.clear()
  self.pending_layout_anim = None
  self.captured_in_batch = false
}

///|
fn has_active_host_tx_anim(
  pending_tx_anim : @UiHostCore.AnimTransition?,
  pending_layout_anim : @UiHostCore.LayoutAnimationConfig?,
) -> Bool {
  match pending_tx_anim {
    Some(Immediate) => false
    Some(_) => true
    None =>
      match pending_layout_anim {
        Some(cfg) if cfg.duration_ms > 0.0 => true
        _ => false
      }
  }
}

///|
fn rect_changed_gt_half_px(a : @Taffy.Rect, b : @Taffy.Rect) -> Bool {
  (b.x - a.x).abs() > 0.5 ||
  (b.y - a.y).abs() > 0.5 ||
  (b.w - a.w).abs() > 0.5 ||
  (b.h - a.h).abs() > 0.5
}

///|
fn[Node] resolve_host_frame_transition(
  reduce_motion : Bool,
  active_pan_id : Int32?,
  live : HostNode[Node],
  pending_tx_anim : @UiHostCore.AnimTransition?,
  layout_anim : @UiHostCore.LayoutAnimationConfig?,
  visuals_transition? : (HostNode[Node]) -> (Bool, @UiHostCore.AnimTransition?),
) -> @UiHostCore.AnimTransition? {
  if reduce_motion || active_pan_id == Some(live.id) {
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
      match visuals_transition {
        Some(get_vt) => {
          let (tx_layout, vt_opt) = get_vt(live)
          if tx_layout {
            match vt_opt {
              Some(Immediate) => return None
              Some(tr) => return Some(tr)
              None => ()
            }
          }
        }
        None => ()
      }
      match pending_tx_anim {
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
/// Recursively record screen rects for any `with_matched_geometry` nodes being
/// unmounted while `engine_layout == false` (before host detach).
fn[Node] record_host_matched_exits(
  m : @HostDriverCore.HostMotionOps[Node],
  hf : HostFlipState,
  live : HostNode[Node],
) -> Unit {
  hf.entered_nodes.remove(live.id)
  match node_matched_geometry_spec(live.props) {
    Some((gid, _)) => {
      // Only reuse `live.last_frame` when freshly captured in the active batch
      // (`capture_host_flip_first` BEFORE DOM mutations); imperative unmounts
      // outside a batch read the live presentation frame to avoid stale rects.
      let rect_opt = if hf.captured_in_batch {
        match live.last_frame {
          Some(rect) => Some(rect)
          None => (m.presentation_frame)(live.node)
        }
      } else {
        match (m.presentation_frame)(live.node) {
          Some(rect) => Some(rect)
          None => live.last_frame
        }
      }
      match rect_opt {
        Some(rect) => hf.matched_exits[gid] = rect
        None => ()
      }
    }
    None => ()
  }
  for child in live.children {
    record_host_matched_exits(m, hf, child)
  }
}

///|
/// FLIP "First" pass before reconcile/style mutations when `engine_layout == false`.
/// Only queries `presentation_frame` for nodes participating in layout motion or
/// when a transaction/layout animation is pending.
fn[Node] capture_host_flip_first(
  m : @HostDriverCore.HostMotionOps[Node],
  hf : HostFlipState,
  nodes : Array[HostNode[Node]],
  has_tx_or_layout_anim : Bool,
  visuals_transition? : (HostNode[Node]) -> (Bool, @UiHostCore.AnimTransition?),
) -> Unit {
  hf.captured_in_batch = true
  capture_host_flip_first_walk(
    m,
    nodes,
    has_tx_or_layout_anim,
    visuals_transition?,
  )
}

///|
fn[Node] capture_host_flip_first_walk(
  m : @HostDriverCore.HostMotionOps[Node],
  nodes : Array[HostNode[Node]],
  has_tx_or_layout_anim : Bool,
  visuals_transition? : (HostNode[Node]) -> (Bool, @UiHostCore.AnimTransition?),
) -> Unit {
  for live in nodes {
    if !live.disposed {
      let (view_tr, view_layout) = if live.has_layout_transition_prop {
        node_view_motion_transition(live.props)
      } else {
        (None, false)
      }
      let has_matched = node_matched_geometry_spec(live.props) is Some(_)
      let has_visuals_layout = match visuals_transition {
        Some(get_vt) => {
          let (tx_layout, vt_opt) = get_vt(live)
          tx_layout && !(vt_opt is Some(Immediate))
        }
        None => false
      }
      let should_capture = match view_tr {
        Some(Immediate) => has_matched
        Some(_) if view_layout => true
        _ => has_tx_or_layout_anim || has_matched || has_visuals_layout
      }
      if should_capture {
        match (m.presentation_frame)(live.node) {
          Some(rect) => live.last_frame = Some(rect)
          None => ()
        }
      }
      if !live.children.is_empty() {
        capture_host_flip_first_walk(
          m,
          live.children,
          has_tx_or_layout_anim,
          visuals_transition?,
        )
      }
    }
  }
}

///|
priv enum HostFlipAction[Node] {
  FlipFrame(Node, @Taffy.Rect, @Taffy.Rect, @UiHostCore.AnimTransition)
  PresenceEnter(Node, @UiHostCore.PresenceEffect, @UiHostCore.AnimTransition)
}

///|
/// FLIP "Last + Invert + Play" pass after DOM reconcile, `apply_visuals`, and
/// `apply_layout` complete when `engine_layout == false`.
/// Uses strict two-phase Read-Then-Write batching so DOM `getBoundingClientRect`
/// reads never interleave with attribute/animation writes (avoiding N forced reflows).
fn[Node] run_host_layout_flip_pass(
  m : @HostDriverCore.HostMotionOps[Node],
  hf : HostFlipState,
  nodes : Array[HostNode[Node]],
  reduce_motion : Bool,
  active_pan_id : Int32?,
  pending_tx_anim : @UiHostCore.AnimTransition?,
  visuals_transition? : (HostNode[Node]) -> (Bool, @UiHostCore.AnimTransition?),
) -> Unit {
  let layout_anim = hf.pending_layout_anim
  hf.pending_layout_anim = None
  if !reduce_motion {
    let actions : Array[HostFlipAction[Node]] = []
    collect_host_layout_flip(
      m,
      hf,
      nodes,
      active_pan_id,
      pending_tx_anim,
      layout_anim,
      actions,
      visuals_transition?,
    )
    for act in actions {
      match act {
        FlipFrame(node, from_rect, to_rect, tr) =>
          (m.animate_frame)(node, from_rect, to_rect, tr)
        PresenceEnter(node, fx, enter_tr) =>
          (m.animate_presence_enter)(node, fx, enter_tr)
      }
    }
  }
  hf.matched_exits.clear()
  hf.captured_in_batch = false
}

///|
fn[Node] collect_host_layout_flip(
  m : @HostDriverCore.HostMotionOps[Node],
  hf : HostFlipState,
  nodes : Array[HostNode[Node]],
  active_pan_id : Int32?,
  pending_tx_anim : @UiHostCore.AnimTransition?,
  layout_anim : @UiHostCore.LayoutAnimationConfig?,
  actions : Array[HostFlipAction[Node]],
  visuals_transition? : (HostNode[Node]) -> (Bool, @UiHostCore.AnimTransition?),
) -> Unit {
  for live in nodes {
    if !live.disposed {
      let matched_spec = node_matched_geometry_spec(live.props)
      let eff_tr = resolve_host_frame_transition(
        false,
        active_pan_id,
        live,
        pending_tx_anim,
        layout_anim,
        visuals_transition?,
      )
      let mut handled_matched = false
      let is_first_mount = live.last_frame is None
      // Skip expensive `presentation_frame` (`getBoundingClientRect`) on newly mounted
      // non-matched nodes: they cannot FLIP on mount, and `capture_host_flip_first`
      // snapshots their rect before the next layout mutation.
      let need_measure = match (is_first_mount, matched_spec, eff_tr) {
        (true, Some((gid, _)), _) => hf.matched_exits.contains(gid)
        (true, None, _) => false
        (false, _, Some(_)) => true
        (false, _, None) => false
      }
      if need_measure {
        match (m.presentation_frame)(live.node) {
          Some(next_rect) => {
            if is_first_mount {
              match matched_spec {
                Some((gid, mtr_opt)) =>
                  match hf.matched_exits.get(gid) {
                    Some(from_rect) => {
                      hf.matched_exits.remove(gid)
                      handled_matched = true
                      let tr = mtr_opt.unwrap_or(
                        eff_tr.unwrap_or(
                          @UiHostCore.anim_timing(
                            duration_ms=200.0,
                            easing=EaseOut,
                          ),
                        ),
                      )
                      match tr {
                        Immediate => ()
                        _ =>
                          if rect_changed_gt_half_px(from_rect, next_rect) {
                            actions.push(
                              FlipFrame(live.node, from_rect, next_rect, tr),
                            )
                          }
                      }
                    }
                    None => ()
                  }
                None => ()
              }
            }
            if !handled_matched {
              match (live.last_frame, eff_tr) {
                (Some(prev_rect), Some(tr)) =>
                  if rect_changed_gt_half_px(prev_rect, next_rect) {
                    actions.push(FlipFrame(live.node, prev_rect, next_rect, tr))
                  }
                _ => ()
              }
            }
            live.last_frame = Some(next_rect)
          }
          None => ()
        }
      }
      if !hf.entered_nodes.contains(live.id) {
        match node_presence_enter_spec(live.props) {
          Some((fx, ptr_opt)) => {
            hf.entered_nodes[live.id] = true
            if !handled_matched {
              let enter_tr = ptr_opt.unwrap_or(
                eff_tr.unwrap_or(
                  @UiHostCore.anim_timing(duration_ms=200.0, easing=EaseOut),
                ),
              )
              match enter_tr {
                Immediate => ()
                _ => actions.push(PresenceEnter(live.node, fx, enter_tr))
              }
            }
          }
          None => ()
        }
      }
      if !live.children.is_empty() {
        collect_host_layout_flip(
          m,
          hf,
          live.children,
          active_pan_id,
          pending_tx_anim,
          layout_anim,
          actions,
          visuals_transition?,
        )
      }
    }
  }
}
