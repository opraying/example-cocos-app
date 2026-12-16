///|
/// Zero-FFI compositor motion specification types (`MotionCurveSpec`,
/// `MotionPresenceEffect`) and `FabricCoordinator[D]` motion forwarding with
/// `retire` lifecycle and `ViewRecyclePool` isolation guards.

///|
/// Platform-neutral animation curve specification isomorphic to
/// `opraying/motion/MotionUi` and `opraying/ui-native/UiNativeReconciler.MotionOps`
/// without introducing any external module dependency.
#derive(Eq, @debug.Debug)
pub(all) enum MotionCurveSpec {
  /// Apply the target state immediately without interpolation.
  Immediate
  /// Time-based curve driven by a `@FabricStyle.TimingFn`.
  Timing(
    duration_ms~ : Double,
    timing~ : @FabricStyle.TimingFn,
    delay_ms~ : Double,
  )
  /// Closed-form damped harmonic spring with optional `play_in_ms` time compression.
  Spring(
    stiffness~ : Double,
    damping~ : Double,
    mass~ : Double,
    velocity~ : Double,
    play_in_ms~ : Double?,
    delay_ms~ : Double,
  )
}

///|
/// Construct an `Immediate` curve specification.
pub fn MotionCurveSpec::immediate() -> MotionCurveSpec {
  Immediate
}

///|
/// Construct a time-based `MotionCurveSpec::Timing` curve.
pub fn MotionCurveSpec::timing(
  duration_ms : Double,
  timing~ : @FabricStyle.TimingFn = Default,
  delay_ms~ : Double = 0.0,
) -> MotionCurveSpec {
  Timing(duration_ms~, timing~, delay_ms~)
}

///|
/// Construct a damped spring `MotionCurveSpec::Spring` curve.
pub fn MotionCurveSpec::spring(
  stiffness~ : Double = 300.0,
  damping~ : Double = 26.0,
  mass~ : Double = 1.0,
  velocity~ : Double = 0.0,
  play_in_ms? : Double,
  delay_ms~ : Double = 0.0,
) -> MotionCurveSpec {
  Spring(stiffness~, damping~, mass~, velocity~, play_in_ms~, delay_ms~)
}

///|
/// Return `true` when this curve resolves immediately with zero duration.
pub fn MotionCurveSpec::is_immediate(self : MotionCurveSpec) -> Bool {
  match self {
    Immediate => true
    Timing(duration_ms~, delay_ms~, ..) => duration_ms <= 0.0 && delay_ms <= 0.0
    Spring(..) => false
  }
}

///|
/// Built-in presence enter/exit motion effect applied to mounting or retiring nodes.
#derive(Eq, @debug.Debug)
pub(all) enum MotionPresenceEffect {
  /// No presence effect.
  None
  /// Opacity fade in/out.
  Fade
  /// Uniform scale growth from/to `scale` combined with fade.
  Grow(scale~ : Double)
  /// Snappy pop scale from/to `scale` combined with fade.
  Pop(scale~ : Double)
  /// Translation offset `(dx, dy)` combined with fade.
  Slide(dx~ : Double, dy~ : Double)
}

///|
/// Return `true` when the underlying `ToolkitDriver` supports compositor-driven motion.
pub fn[D : ToolkitDriver] FabricCoordinator::supports_compositor_motion(
  self : FabricCoordinator[D],
) -> Bool {
  self.driver.supports_compositor_motion()
}

///|
/// Return `true` when node `id` is logically detached and currently running a
/// deferred compositor exit (`retire`) animation.
pub fn[D] FabricCoordinator::is_node_retiring(
  self : FabricCoordinator[D],
  id : Int32,
) -> Bool {
  match self.get_slot(id) {
    Some(slot) => slot.retiring
    None => false
  }
}

///|
/// Request the underlying `ToolkitDriver` to animate node `id`'s frame from `from`
/// to `to` using `curve`. Returns `true` if accepted by the compositor.
pub fn[D : ToolkitDriver] FabricCoordinator::animate_node_frame(
  self : FabricCoordinator[D],
  id : Int32,
  from : Rect,
  to : Rect,
  curve : MotionCurveSpec,
) -> Bool {
  self.driver.animate_node_frame(id, from, to, curve)
}

///|
/// Request the underlying `ToolkitDriver` to animate visual properties described by
/// `patch` from `from` to `to` using `curve`. Returns `true` if accepted.
pub fn[D : ToolkitDriver] FabricCoordinator::animate_node_visuals(
  self : FabricCoordinator[D],
  id : Int32,
  from : @FabricStyle.NodeVisuals,
  to : @FabricStyle.NodeVisuals,
  patch : @FabricStyle.VisualPatch,
  curve : MotionCurveSpec,
) -> Bool {
  self.driver.animate_node_visuals(id, from, to, patch, curve)
}

///|
/// Request the underlying `ToolkitDriver` to run an enter presence `effect` on node `id`.
/// Returns `true` if accepted by the compositor.
pub fn[D : ToolkitDriver] FabricCoordinator::animate_node_presence_enter(
  self : FabricCoordinator[D],
  id : Int32,
  effect : MotionPresenceEffect,
  curve : MotionCurveSpec,
) -> Bool {
  self.driver.animate_node_presence_enter(id, effect, curve)
}

///|
/// Query the in-flight compositor presentation frame of node `id`, if available.
pub fn[D : ToolkitDriver] FabricCoordinator::node_presentation_frame(
  self : FabricCoordinator[D],
  id : Int32,
) -> Rect? {
  self.driver.node_presentation_frame(id)
}

///|
/// Cancel all active compositor animations on node `id`.
pub fn[D : ToolkitDriver] FabricCoordinator::cancel_node_motion(
  self : FabricCoordinator[D],
  id : Int32,
) -> Unit {
  self.driver.cancel_node_motion(id)
}

///|
/// Logically detach node `id` immediately and hand its native view to
/// `ToolkitDriver::retire_node_with_motion` for a deferred exit animation.
/// While retiring, `is_node_retiring(id)` is `true` and `recycle_node(id)` is
/// unconditionally blocked so the animating view can never enter `ViewRecyclePool`.
/// Returns `true` when the driver accepted deferred retirement; otherwise unmounts
/// and destroys the native view synchronously and returns `false`.
pub fn[D : ToolkitDriver] FabricCoordinator::retire_node(
  self : FabricCoordinator[D],
  id : Int32,
  effect : MotionPresenceEffect,
  curve : MotionCurveSpec,
) -> Bool {
  self.detach_node_state(id)
  let slot = self.ensure_slot(id)
  slot.retiring = true
  let finalized : Ref[Bool] = { val: false, }
  let finalize = fn() {
    if finalized.val {
      return
    }
    finalized.val = true
    match self.get_slot(id) {
      Some(s) => {
        s.retiring = false
        if !s.has_emitted {
          self.clear_node_slot(id)
        }
      }
      None => ()
    }
    self.driver.unmount_node(id, true)
  }
  if self.driver.retire_node_with_motion(id, effect, curve, finalize) {
    true
  } else {
    finalize()
    false
  }
}
