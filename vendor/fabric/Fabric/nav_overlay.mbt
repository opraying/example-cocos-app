///|
/// Navigation & Overlay Controller (`NavAndOverlayController`):
/// Platform-neutral stack push/pop transitions with parallax/fade + snapshot pop,
/// modal present/dismiss transitions, deferred leave animations, overlay z-order,
/// focus traps, and tooltip hover-delay scheduling.

///|
/// Default duration in milliseconds for stack slide push/pop transitions.
pub const NAV_SLIDE_MS : Double = 300.0

///|
/// Default duration in milliseconds for fade transitions.
pub const NAV_FADE_MS : Double = 200.0

///|
/// Default duration in milliseconds for modal slide transitions.
pub const NAV_MODAL_MS : Double = 300.0

///|
/// Default duration in milliseconds for deferred leave animations.
pub const NAV_LEAVE_MS : Double = 200.0

///|
const NAV_PARALLAX : Double = 0.3

///|
/// Cubic ease-out curve clamped to `[0.0, 1.0]` used for navigation transitions.
pub fn nav_ease(t : Double) -> Double {
  let c = if t < 0.0 { 0.0 } else if t > 1.0 { 1.0 } else { t }
  let u = 1.0 - c
  1.0 - u * u * u
}

///|
/// Stack screen push/pop transition animation style.
#derive(Eq, @debug.Debug)
pub(all) enum ScreenAnimation {
  Default
  Fade
  None_
}

///|
/// Modal present/dismiss transition animation style.
#derive(Eq, @debug.Debug)
pub(all) enum ModalAnimation {
  Slide
  Fade
  None_
}

///|
/// Direction of the most recent stack transition.
#derive(Eq, @debug.Debug)
pub(all) enum StackTransitionKind {
  NoTransition
  Push
  Pop
}

///|
/// Resolve `(duration_ms, is_fade)` for a screen transition given `reduce_motion`.
pub fn screen_motion_params(
  animation : ScreenAnimation,
  reduce_motion : Bool,
) -> (Double, Bool)? {
  match animation {
    None_ => None
    Fade => Some((NAV_FADE_MS, true))
    Default =>
      if reduce_motion {
        Some((NAV_FADE_MS, true))
      } else {
        Some((NAV_SLIDE_MS, false))
      }
  }
}

///|
/// Resolve `(duration_ms, is_fade)` for a modal transition given `reduce_motion`.
pub fn modal_motion_params(
  animation : ModalAnimation,
  reduce_motion : Bool,
) -> (Double, Bool)? {
  match animation {
    None_ => None
    Fade => Some((NAV_FADE_MS, true))
    Slide =>
      if reduce_motion {
        Some((NAV_FADE_MS, true))
      } else {
        Some((NAV_MODAL_MS, false))
      }
  }
}

///|
/// Compute `(entering_tx, below_tx)` parallax slide offsets during a stack push.
pub fn nav_push_offsets(width : Double, e : Double) -> (Double, Double) {
  (width * (1.0 - e), -NAV_PARALLAX * width * e)
}

///|
/// Compute `(leaving_tx, below_tx)` parallax slide offsets during a stack pop.
pub fn nav_pop_offsets(width : Double, e : Double) -> (Double, Double) {
  (width * e, -NAV_PARALLAX * width * (1.0 - e))
}

///|
/// Porter-Duff constant optical dimming compensation for stacked modal overlays:
/// when an upper overlay with `overlay_alpha` fades in/out at `progress` in `[0, 1]`,
/// returns the alpha for the lower underlay so combined opacity stays equal to `target`.
pub fn compute_underlay_dim_alpha(
  target : Double,
  overlay_alpha : Double,
  progress : Double,
) -> Double {
  let t = if target < 0.0 { 0.0 } else if target > 1.0 { 1.0 } else { target }
  let oa = if overlay_alpha < 0.0 {
    0.0
  } else if overlay_alpha > 1.0 {
    1.0
  } else {
    overlay_alpha
  }
  let p = if progress < 0.0 {
    0.0
  } else if progress > 1.0 {
    1.0
  } else {
    progress
  }
  let denom = 1.0 - oa * p
  if denom <= 1.0e-6 {
    return 0.0
  }
  let raw = 1.0 - (1.0 - t) / denom
  if raw < 0.0 {
    0.0
  } else if raw > 1.0 {
    1.0
  } else {
    raw
  }
}

///|
/// Double-check outside-click dismissal guard for modals/popovers:
/// requires pointer-down outside (non-Ctrl), pointer-up still outside, and no window
/// movement between down and up (preventing accidental dismiss on drag-out or window drag).
pub struct ModalOutsidePressGuard {
  priv mut pressed_outside : Bool
  priv mut down_window_x : Double
  priv mut down_window_y : Double
}

///|
/// Create a fresh `ModalOutsidePressGuard` in the idle state.
pub fn ModalOutsidePressGuard::new() -> ModalOutsidePressGuard {
  { pressed_outside: false, down_window_x: 0.0, down_window_y: 0.0, }
}

///|
/// Return `true` if a qualifying outside pointer-down is currently armed.
pub fn ModalOutsidePressGuard::is_armed(self : ModalOutsidePressGuard) -> Bool {
  self.pressed_outside
}

///|
/// Record a pointer-down event with whether it landed `inside_modal`, the current
/// window origin `(window_x, window_y)`, and whether `ctrl_click` was held.
pub fn ModalOutsidePressGuard::on_pointer_down(
  self : ModalOutsidePressGuard,
  inside_modal : Bool,
  window_x~ : Double = 0.0,
  window_y~ : Double = 0.0,
  ctrl_click~ : Bool = false,
) -> Unit {
  if !inside_modal && !ctrl_click {
    self.pressed_outside = true
    self.down_window_x = window_x
    self.down_window_y = window_y
  } else {
    self.pressed_outside = false
  }
}

///|
/// Record a pointer-up event and return `true` if and only if the modal should dismiss.
/// Always disarms the guard.
pub fn ModalOutsidePressGuard::on_pointer_up(
  self : ModalOutsidePressGuard,
  inside_modal : Bool,
  window_x~ : Double = 0.0,
  window_y~ : Double = 0.0,
) -> Bool {
  let armed = self.pressed_outside
  self.pressed_outside = false
  if !armed || inside_modal {
    return false
  }
  (window_x - self.down_window_x).abs() <= 1.0e-3 &&
  (window_y - self.down_window_y).abs() <= 1.0e-3
}

///|
/// Disarm any pending outside-press state (e.g. on pointer cancel or focus loss).
pub fn ModalOutsidePressGuard::reset(self : ModalOutsidePressGuard) -> Unit {
  self.pressed_outside = false
}

///|
priv enum NavLeaveSource {
  LeaveView(Int32)
  LeaveSnapshot(Int32)
}

///|
priv enum NavMotion {
  PushMotion(stack~ : Int32, entering~ : Int32, below~ : Int32?, fade~ : Bool)
  PopMotion(
    stack~ : Int32,
    leaving~ : NavLeaveSource,
    below~ : Int32?,
    fade~ : Bool,
  )
  ModalInMotion(id~ : Int32, fade~ : Bool)
  ModalOutMotion(
    id~ : Int32,
    snapshot_id~ : Int32,
    fade~ : Bool,
    distance~ : Double,
  )
}

///|
fn NavMotion::stack_id(self : NavMotion) -> Int32? {
  match self {
    PushMotion(stack~, ..) | PopMotion(stack~, ..) => Some(stack)
    _ => None
  }
}

///|
priv struct ActiveTransition {
  mut start_ms : Double
  duration_ms : Double
  motion : NavMotion
}

///|
priv struct LeavingNode {
  mut start_ms : Double
  duration_ms : Double
  scale_out : Bool
  mut destroy : Bool
  frame : Rect
}

///|
/// Tracked overlay layer descriptor (`Modal`, `Sheet`, `Popover`, `Menu`, `Tooltip`, `Alert`).
pub(all) struct OverlayEntry {
  id : Int32
  layer_id : Int32
  backdrop_id : Int32
  anchor_id : Int32
  kind : OverlayKind
  order : Int32
  mut open : Bool
  mut ending : Bool
  mut close_on_escape : Bool
  mut watches_press_outside : Bool
  mut traps_focus : Bool
  mut initial_focus : Int32
  mut prev_scope : Int32
  mut prev_focus : Int32
  mut hint_delay_ms : Double
  mut hover_since_ms : Double
  mut preferred_below : Bool
  mut width : Double
  mut height : Double
}

///|
/// Construct a new `OverlayEntry` with sensible defaults for `kind`.
pub fn OverlayEntry::new(
  id : Int32,
  kind : OverlayKind,
  order : Int32,
  layer_id~ : Int32 = 0,
  backdrop_id~ : Int32 = 0,
  anchor_id~ : Int32 = 0,
  close_on_escape~ : Bool = true,
  watches_press_outside~ : Bool = false,
  traps_focus~ : Bool = false,
  initial_focus~ : Int32 = 0,
  hint_delay_ms~ : Double = 400.0,
  width~ : Double = 200.0,
  height~ : Double = 120.0,
) -> OverlayEntry {
  {
    id,
    layer_id: if layer_id > 0 {
      layer_id
    } else {
      id
    },
    backdrop_id,
    anchor_id,
    kind,
    order,
    open: true,
    ending: false,
    close_on_escape,
    watches_press_outside,
    traps_focus: traps_focus || kind == Modal || kind == Sheet,
    initial_focus,
    prev_scope: 0,
    prev_focus: 0,
    hint_delay_ms,
    hover_since_ms: -1.0,
    preferred_below: true,
    width,
    height,
  }
}

///|
/// Platform-neutral navigation stack, modal, deferred-leave, and overlay controller.
pub struct NavAndOverlayController {
  mut reduce_motion : Bool
  stacks : Map[Int32, Array[Int32]]
  stack_children : Map[Int32, Array[Int32]]
  screen_animations : Map[Int32, ScreenAnimation]
  modal_animations : Map[Int32, ModalAnimation]
  dirty_stacks : Array[Int32]
  presenting_modals : Array[Int32]
  priv pending_snapshots : Map[Int32, (Int32, Int32)]
  priv transitions : Array[ActiveTransition]
  priv leaving : Map[Int32, LeavingNode]
  overlays : Array[OverlayEntry]
  node_frames : Map[Int32, Rect]
  node_parents : Map[Int32, Int32]
  node_kinds : Map[Int32, ViewKind]
  mut next_snapshot_id : Int32
  mut next_overlay_order : Int32
  mut last_stack_transition : StackTransitionKind
  mut last_stack_fade : Bool
  mut active_focus_scope : Int32
  mut pending_events : Array[GuestEvent]
  priv layout_commits : Array[(Int32, Rect, Transform2D, Double)]
}

///|
/// Create a new `NavAndOverlayController`.
pub fn NavAndOverlayController::new(
  reduce_motion~ : Bool = false,
) -> NavAndOverlayController {
  {
    reduce_motion,
    stacks: Map([]),
    stack_children: Map([]),
    screen_animations: Map([]),
    modal_animations: Map([]),
    dirty_stacks: [],
    presenting_modals: [],
    pending_snapshots: Map([]),
    transitions: [],
    leaving: Map([]),
    overlays: [],
    node_frames: Map([]),
    node_parents: Map([]),
    node_kinds: Map([]),
    next_snapshot_id: 1,
    next_overlay_order: 1,
    last_stack_transition: NoTransition,
    last_stack_fade: false,
    active_focus_scope: 0,
    pending_events: [],
    layout_commits: [],
  }
}

///|
fn[D : ToolkitDriver] NavAndOverlayController::commit_layout(
  self : NavAndOverlayController,
  driver : D,
  id : Int32,
  frame : Rect,
  transform : Transform2D,
  opacity : Double,
) -> Unit {
  let op = clamp_opacity(opacity)
  driver.apply_layout_and_transform(id, frame, transform, op)
  self.layout_commits.push((id, frame, transform, op))
}

///|
fn NavAndOverlayController::reset(self : NavAndOverlayController) -> Unit {
  self.stacks.clear()
  self.stack_children.clear()
  self.screen_animations.clear()
  self.modal_animations.clear()
  self.dirty_stacks.clear()
  self.presenting_modals.clear()
  self.pending_snapshots.clear()
  self.transitions.clear()
  self.leaving.clear()
  self.overlays.clear()
  self.node_frames.clear()
  self.node_parents.clear()
  self.node_kinds.clear()
  self.next_snapshot_id = 1
  self.next_overlay_order = 1
  self.last_stack_transition = NoTransition
  self.last_stack_fade = false
  self.active_focus_scope = 0
  self.pending_events = []
  self.layout_commits.clear()
}

///|
/// Enable or disable reduced-motion transition fallbacks.
pub fn NavAndOverlayController::set_reduce_motion(
  self : NavAndOverlayController,
  on : Bool,
) -> Unit {
  self.reduce_motion = on
}

///|
/// Configure the `ScreenAnimation` for stack screen `screen_id`.
pub fn NavAndOverlayController::set_screen_animation(
  self : NavAndOverlayController,
  screen_id : Int32,
  anim : ScreenAnimation,
) -> Unit {
  self.screen_animations.set(screen_id, anim)
}

///|
/// Configure the `ModalAnimation` for modal `modal_id`.
pub fn NavAndOverlayController::set_modal_animation(
  self : NavAndOverlayController,
  modal_id : Int32,
  anim : ModalAnimation,
) -> Unit {
  self.modal_animations.set(modal_id, anim)
}

///|
/// Record the latest committed layout `frame` for node `id`.
pub fn NavAndOverlayController::record_node_frame(
  self : NavAndOverlayController,
  id : Int32,
  frame : Rect,
) -> Unit {
  self.node_frames.set(id, frame)
}

///|
fn NavAndOverlayController::frame_of(
  self : NavAndOverlayController,
  id : Int32,
) -> Rect {
  self.node_frames.get(id).unwrap_or(Rect::zero())
}

///|
fn NavAndOverlayController::is_within(
  self : NavAndOverlayController,
  node : Int32,
  ancestor : Int32,
) -> Bool {
  let mut cur = node
  for _ in 0..<64 {
    if cur == ancestor {
      return true
    }
    match self.node_parents.get(cur) {
      Some(p) if p > 0 && p != cur => cur = p
      _ => return false
    }
  }
  false
}

///|
/// Mount hook: record node insertion, handle Stack/Screen/Modal bookkeeping,
/// and revive any leaving view re-inserted mid-transition.
pub fn[D : ToolkitDriver] NavAndOverlayController::on_inserted(
  self : NavAndOverlayController,
  parent : Int32,
  child : Int32,
  kind : ViewKind,
  driver : D,
) -> Unit {
  self.node_kinds.set(child, kind)
  self.node_parents.set(child, parent)
  if self.leaving.get(child) is Some(lv) {
    self.leaving.remove(child)
    let f = self.node_frames.get(child).unwrap_or(lv.frame)
    self.commit_layout(driver, child, f, Transform2D::identity(), 1.0)
  }
  if kind == Screen && self.node_kinds.get(parent) == Some(Stack) {
    let list = match self.stack_children.get(parent) {
      Some(a) => a
      None => {
        let a : Array[Int32] = []
        self.stack_children.set(parent, a)
        a
      }
    }
    if !list.contains(child) {
      list.push(child)
    }
    driver.apply_nav_layer(SetScreenShown(id=child, shown=false))
    if !self.dirty_stacks.contains(parent) {
      self.dirty_stacks.push(parent)
    }
  } else if kind == Modal {
    if !self.presenting_modals.contains(child) {
      self.presenting_modals.push(child)
    }
  }
}

///|
/// Unmount hook: returns `true` when `child` stays attached while animating out.
pub fn[D : ToolkitDriver] NavAndOverlayController::on_removing(
  self : NavAndOverlayController,
  id : Int32,
  deleting : Bool,
  animate_leave : Bool,
  scale_out : Bool,
  driver : D,
) -> Bool {
  let kind = self.node_kinds.get(id).unwrap_or(View)
  let parent = self.node_parents.get(id).unwrap_or(0)
  if kind == Screen && self.node_kinds.get(parent) == Some(Stack) {
    match self.stacks.get(parent) {
      Some(shown) if shown.last() == Some(id) =>
        if !self.pending_snapshots.contains(parent) {
          let snap = self.next_snapshot_id
          self.next_snapshot_id += 1
          self.pending_snapshots.set(parent, (id, snap))
          driver.apply_nav_layer(
            CaptureSnapshot(snapshot_id=snap, source_id=id, host_id=parent),
          )
        }
      _ => ()
    }
    match self.stack_children.get(parent) {
      Some(list) => list.retain(x => x != id)
      None => ()
    }
    if !self.dirty_stacks.contains(parent) {
      self.dirty_stacks.push(parent)
    }
    self.node_parents.remove(id)
    if deleting {
      self.node_kinds.remove(id)
    }
    return false
  }
  if kind == Modal {
    self.dismiss_modal(id, driver)
    self.node_parents.remove(id)
    if deleting {
      self.node_kinds.remove(id)
    }
    return false
  }
  if self.leaving.get(id) is Some(lv) {
    if deleting {
      lv.destroy = true
      self.node_parents.remove(id)
    }
    return true
  }
  if animate_leave && !self.reduce_motion {
    self.leaving.set(id, {
      start_ms: @double.not_a_number,
      duration_ms: NAV_LEAVE_MS,
      scale_out,
      destroy: deleting,
      frame: self.frame_of(id),
    })
    return true
  }
  self.node_parents.remove(id)
  if deleting {
    self.node_kinds.remove(id)
  }
  false
}
