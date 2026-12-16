///|

///|
/// Resolve one `UIPanGestureRecognizer` state transition into a
/// `(PanPhase, PanGesture)?` event while maintaining `(pan_active, pan_last_loc)`.
///
/// Enforces the `Start -> Move* -> (End | Cancel)` invariant:
/// - `Possible -> Failed/Cancelled` (e.g. an ordinary tap that never began a pan)
///   returns `None` instead of emitting a spurious `Pan(Cancel)`.
/// - `Ended` and `Cancelled`/`Failed` preserve the last known pointer location
///   when UIKit reports `touches == 0`, and `Cancel` zeroes velocity `(vx, vy)`
///   so cancelled gestures never commit a fling.
fn resolve_uikit_pan_transition(
  state : @UIKit.UIGestureRecognizerState,
  axis : @UiHostCore.PanAxis,
  pan_active : Bool,
  pan_last_loc : (Double, Double),
  loc_x : Double,
  loc_y : Double,
  tr_x : Double,
  tr_y : Double,
  vel_x : Double,
  vel_y : Double,
  touches : Int32,
) -> (Bool, (Double, Double), (@UiHostCore.PanPhase, @UiHostCore.PanGesture)?) {
  let (dx, dy) = match axis {
    Horizontal => (tr_x, 0.0)
    Vertical => (0.0, tr_y)
    Any => (tr_x, tr_y)
  }
  if state == @UIKit.UIGestureRecognizerState::began() {
    let next_loc = (loc_x, loc_y)
    let g : @UiHostCore.PanGesture = {
      x0: loc_x - dx,
      y0: loc_y - dy,
      move_x: loc_x,
      move_y: loc_y,
      dx,
      dy,
      vx: vel_x,
      vy: vel_y,
      active_touches: touches,
    }
    (true, next_loc, Some((Start, g)))
  } else if state == @UIKit.UIGestureRecognizerState::changed() {
    let eff_loc = if touches > 0 { (loc_x, loc_y) } else { pan_last_loc }
    let g : @UiHostCore.PanGesture = {
      x0: eff_loc.0 - dx,
      y0: eff_loc.1 - dy,
      move_x: eff_loc.0,
      move_y: eff_loc.1,
      dx,
      dy,
      vx: vel_x,
      vy: vel_y,
      active_touches: touches,
    }
    let phase : @UiHostCore.PanPhase = if pan_active { Move } else { Start }
    (true, eff_loc, Some((phase, g)))
  } else if state == @UIKit.UIGestureRecognizerState::ended() {
    if !pan_active {
      return (false, pan_last_loc, None)
    }
    let eff_loc = if touches > 0 { (loc_x, loc_y) } else { pan_last_loc }
    let g : @UiHostCore.PanGesture = {
      x0: eff_loc.0 - dx,
      y0: eff_loc.1 - dy,
      move_x: eff_loc.0,
      move_y: eff_loc.1,
      dx,
      dy,
      vx: vel_x,
      vy: vel_y,
      active_touches: 0,
    }
    (false, eff_loc, Some((End, g)))
  } else if state == @UIKit.UIGestureRecognizerState::cancelled() ||
    state == @UIKit.UIGestureRecognizerState::failed() {
    if !pan_active {
      return (false, pan_last_loc, None)
    }
    let eff_loc = if touches > 0 { (loc_x, loc_y) } else { pan_last_loc }
    let g : @UiHostCore.PanGesture = {
      x0: eff_loc.0 - dx,
      y0: eff_loc.1 - dy,
      move_x: eff_loc.0,
      move_y: eff_loc.1,
      dx,
      dy,
      vx: 0.0,
      vy: 0.0,
      active_touches: 0,
    }
    (false, eff_loc, Some((Cancel, g)))
  } else {
    (pan_active, pan_last_loc, None)
  }
}

///|
fn UIKitSurface::cancel_active_pan_if_needed(
  self : UIKitSurface,
  node : UIKitNode,
) -> Unit {
  if !node.pan_active {
    return
  }
  node.pan_active = false
  let (lx, ly) = node.pan_last_loc
  let g : @UiHostCore.PanGesture = {
    x0: lx,
    y0: ly,
    move_x: lx,
    move_y: ly,
    dx: 0.0,
    dy: 0.0,
    vx: 0.0,
    vy: 0.0,
    active_touches: 0,
  }
  self.emit_event(node.id, Pan(Cancel, g))
}

///|
fn clear_pan_tap_recognizer(node : UIKitNode) -> Unit {
  match node.pan_tap_sub {
    Some(sub) => {
      sub.cancel()
      node.pan_tap_sub = None
    }
    None => ()
  }
  match node.pan_tap_gr {
    Some(gr) => {
      node.view.remove_gesture_recognizer(gr.as_uigesturerecognizer())
      node.pan_tap_gr = None
    }
    None => ()
  }
}

///|
fn UIKitSurface::ensure_pan_gesture(
  self : UIKitSurface,
  node : UIKitNode,
) -> Unit {
  if !is_uikit_available() {
    return
  }
  if !node.pan_enabled {
    self.cancel_active_pan_if_needed(node)
    match node.pan_recognizer_sub {
      Some(sub) => {
        sub.cancel()
        node.pan_recognizer_sub = None
      }
      None => ()
    }
    match node.pan_recognizer_gr {
      Some(gr) => {
        node.view.remove_gesture_recognizer(gr.as_uigesturerecognizer())
        node.pan_recognizer_gr = None
      }
      None => ()
    }
    clear_pan_tap_recognizer(node)
    return
  }
  let node_id = node.id
  match node.pan_recognizer_gr {
    Some(existing) =>
      existing
      .as_uigesturerecognizer()
      .set_cancels_touches_in_view(node.pan_cancelable)
    None => {
      let pan = @UIKit.UIPanGestureRecognizer::new()
      pan
      .as_uigesturerecognizer()
      .set_cancels_touches_in_view(node.pan_cancelable)
      let sub = pan.on_pan(fn(p) {
        let gr = p.as_uigesturerecognizer()
        let st = gr.state()
        let loc = gr.location_in_view(Some(node.view))
        let tr = p.translation_in_view(Some(self.root_view))
        let vel = p.velocity_in_view(Some(self.root_view))
        let touches = gr.number_of_touches().to_int()
        let (next_active, next_loc, ev_opt) = resolve_uikit_pan_transition(
          st,
          node.pan_axis,
          node.pan_active,
          node.pan_last_loc,
          loc.x,
          loc.y,
          tr.x,
          tr.y,
          vel.x,
          vel.y,
          touches,
        )
        node.pan_active = next_active
        node.pan_last_loc = next_loc
        match ev_opt {
          Some((phase, g)) => self.emit_event(node_id, Pan(phase, g))
          None => ()
        }
      })
      node.view.add_gesture_recognizer(pan.as_uigesturerecognizer())
      node.pan_recognizer_gr = Some(pan)
      node.pan_recognizer_sub = Some(sub)
    }
  }
  if node.pan_threshold <= 0.0 {
    if node.pan_tap_gr is None {
      let tap = @UIKit.UITapGestureRecognizer::new()
      tap.as_uigesturerecognizer().set_cancels_touches_in_view(false)
      let tap_sub = tap.on_tap(fn(t) {
        let loc = t.as_uigesturerecognizer().location_in_view(Some(node.view))
        let g : @UiHostCore.PanGesture = {
          x0: loc.x,
          y0: loc.y,
          move_x: loc.x,
          move_y: loc.y,
          dx: 0.0,
          dy: 0.0,
          vx: 0.0,
          vy: 0.0,
          active_touches: 0,
        }
        self.emit_event(node_id, Pan(Start, g))
        self.emit_event(node_id, Pan(End, g))
      })
      node.view.add_gesture_recognizer(tap.as_uigesturerecognizer())
      node.pan_tap_gr = Some(tap)
      node.pan_tap_sub = Some(tap_sub)
    }
  } else {
    clear_pan_tap_recognizer(node)
  }
}

///|
fn UIKitSurface::position_popover_overlay(
  self : UIKitSurface,
  node : UIKitNode,
) -> Unit {
  guard node.popover_overlay is Some(overlay) else { return }
  let root_b = self.root_view.bounds()
  let pw = node.popover_width.max(120.0)
  let ph = node.popover_height.max(60.0)
  // Compute anchor origin relative to root_view by walking parent frames.
  let mut ax = node.last_x
  let mut ay = node.last_y
  let mut cur_parent = node.parent_id
  let mut guard_depth = 0
  while cur_parent > 0 && guard_depth < 64 {
    match self.nodes.get(cur_parent) {
      Some(p) => {
        ax += p.last_x
        ay += p.last_y
        cur_parent = p.parent_id
      }
      None => break
    }
    guard_depth += 1
  }
  let desired_x = ax
  let desired_y = ay + node.last_h + 6.0
  let max_x = (root_b.size.width - pw - 12.0).max(12.0)
  let max_y = (root_b.size.height - ph - 12.0).max(12.0)
  let clamped_x = desired_x.max(12.0).min(max_x)
  let clamped_y = desired_y.max(12.0).min(max_y)
  overlay.set_frame(@CoreFoundation.CGRect::new(clamped_x, clamped_y, pw, ph))
  node.content_view.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, pw, ph))
  match node.popover_backdrop {
    Some(bd) => bd.as_uiview().set_frame(root_b)
    None => ()
  }
}

///|
fn UIKitSurface::open_popover_overlay(
  self : UIKitSurface,
  node : UIKitNode,
) -> Unit {
  if node.kind != Popover {
    return
  }
  let root_b = self.root_view.bounds()
  let backdrop = match node.popover_backdrop {
    Some(b) => b
    None => {
      let b = @UIKit.UIButton::button_with_type(@UIKit.UIButtonType::custom())
      b.as_uiview().set_frame(root_b)
      b
      .as_uiview()
      .set_background_color(@UIKit.UIColor::black_color().with_alpha(0.08))
      let node_id = node.id
      let sub = b.on_click(fn(_) {
        if !node.applying.val {
          node.want_open = false
          self.untrack_open_popover(node_id)
          self.close_popover_overlay(node)
          self.emit_event(node_id, Dismiss)
        }
      })
      node.subs.push(sub)
      node.popover_backdrop = Some(b)
      b
    }
  }
  let overlay = match node.popover_overlay {
    Some(o) => o
    None => {
      let o = @UIKit.UIView::new_with_frame(
        @CoreFoundation.CGRect::new(
          0.0,
          0.0,
          node.popover_width,
          node.popover_height,
        ),
      )
      o
      .layer()
      .set_shadow(
        r=0.0,
        g=0.0,
        b=0.0,
        a=1.0,
        opacity=0.2,
        offset_x=0.0,
        offset_y=6.0,
        radius=14.0,
      )
      o.add_subview(node.content_view)
      node.popover_overlay = Some(o)
      o
    }
  }
  self.apply_node_chrome(node)
  self.root_view.add_subview(backdrop.as_uiview())
  self.root_view.add_subview(overlay)
  self.root_view.bring_subview_to_front(backdrop.as_uiview())
  self.root_view.bring_subview_to_front(overlay)
  self.position_popover_overlay(node)
  node.popover_shown = true
}

///|
fn UIKitSurface::close_popover_overlay(
  _self : UIKitSurface,
  node : UIKitNode,
) -> Unit {
  match node.popover_overlay {
    Some(o) => o.remove_from_superview()
    None => ()
  }
  match node.popover_backdrop {
    Some(b) => b.as_uiview().remove_from_superview()
    None => ()
  }
  node.popover_shown = false
}

///|
fn UIKitSurface::ensure_hover_gesture(
  self : UIKitSurface,
  node : UIKitNode,
) -> Unit {
  if !is_uikit_available() {
    return
  }
  let want = node.hover_enabled ||
    (node.tracked_states & @UiHostCore.TRACKED_STATE_HOVERED) != 0U
  if !want {
    match node.hover_recognizer_sub {
      Some(sub) => {
        sub.cancel()
        node.hover_recognizer_sub = None
      }
      None => ()
    }
    match node.hover_recognizer_gr {
      Some(gr) => {
        node.view.remove_gesture_recognizer(gr.as_uigesturerecognizer())
        node.hover_recognizer_gr = None
      }
      None => ()
    }
    node.is_hovered = false
    return
  }
  if node.hover_recognizer_gr is Some(_) {
    return
  }
  let node_id = node.id
  let hover = @UIKit.UIHoverGestureRecognizer::new()
  let sub = hover
    .as_uigesturerecognizer()
    .on_action(fn(gr) {
      let st = gr.state()
      if st == @UIKit.UIGestureRecognizerState::began() ||
        st == @UIKit.UIGestureRecognizerState::changed() {
        if !node.is_hovered {
          node.is_hovered = true
          self.emit_event(node_id, Hover(true))
        }
      } else if st == @UIKit.UIGestureRecognizerState::ended() ||
        st == @UIKit.UIGestureRecognizerState::cancelled() ||
        st == @UIKit.UIGestureRecognizerState::failed() {
        if node.is_hovered {
          node.is_hovered = false
          self.emit_event(node_id, Hover(false))
        }
      }
    })
  node.view.add_gesture_recognizer(hover.as_uigesturerecognizer())
  node.hover_recognizer_gr = Some(hover)
  node.hover_recognizer_sub = Some(sub)
}

///|
fn UIKitSurface::set_tracked_states(
  self : UIKitSurface,
  node_id : Int32,
  mask : UInt32,
) -> Unit {
  match self.nodes.get(node_id) {
    Some(node) =>
      if node.tracked_states != mask {
        node.tracked_states = mask
        self.ensure_hover_gesture(node)
      }
    None => ()
  }
}
