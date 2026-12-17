///|
/// Zero-FFI `HostMotionOps[Int32]` driver backed by `@MotionUi.SamplerBackend`
/// with an explicit clock (`step` / `advance_to`): headless sessions and E2E
/// tests on `native` and `js`. Live hosts use `PresentationMotion`.

///|
/// Telemetry counters recorded by `SamplerMotion`.
#derive(Eq, Debug)
pub(all) struct SamplerMotionStats {
  frame_anims : Int32
  visual_anims : Int32
  enter_anims : Int32
  retire_anims : Int32
}

///|
pub impl Show for SamplerMotionStats with fn output(self, logger) {
  logger.write_string(
    "SamplerMotionStats(frame=\{self.frame_anims}, visual=\{self.visual_anims}, enter=\{self.enter_anims}, retire=\{self.retire_anims})",
  )
}

///|
/// Cross-platform `MotionOps[Int32]` driver backed by `@MotionUi.SamplerBackend`.
pub struct SamplerMotion {
  backend : @MotionUi.SamplerBackend
  priv resolve_size : ((Int32) -> (Double, Double))?
  priv resolve_frame : ((Int32) -> @Taffy.Rect?)?
  priv on_retire_start : ((Int32) -> Unit)?
  priv keyframe_anims : Map[Int32, String]
  priv mut playback_rate_val : Double
  priv mut clock_sec_val : Double
  priv mut frame_anims : Int32
  priv mut visual_anims : Int32
  priv mut enter_anims : Int32
  priv mut retire_anims : Int32
}

///|
/// Construct a `SamplerMotion` bridge. Optionally supply `resolve_frame` (used
/// as fallback for `presentation_frame` on nodes that have not animated yet,
/// e.g. `matched_geometry` source views), `resolve_size` for centered
/// scale/rotation transforms, and/or `on_retire_start` callback.
pub fn SamplerMotion::new(
  resolve_size? : (Int32) -> (Double, Double),
  resolve_frame? : (Int32) -> @Taffy.Rect?,
  on_retire_start? : (Int32) -> Unit,
) -> SamplerMotion {
  {
    backend: @MotionUi.SamplerBackend::new(),
    resolve_size,
    resolve_frame,
    on_retire_start,
    keyframe_anims: Map([]),
    playback_rate_val: 1.0,
    clock_sec_val: 0.0,
    frame_anims: 0,
    visual_anims: 0,
    enter_anims: 0,
    retire_anims: 0,
  }
}

///|
/// Convert `@UiHostCore.AnimTransition` into `@MotionCurve.Curve`.
pub fn curve_of_transition(
  tr : @UiHostCore.AnimTransition,
) -> @MotionCurve.Curve {
  @HostMotionCommon.curve_of_transition(tr)
}

///|
fn SamplerMotion::node_size(
  self : SamplerMotion,
  node_id : Int32,
) -> (Double, Double) {
  if self.resolve_size is Some(f) {
    return f(node_id)
  }
  match self.backend.presentation_rect(node_id) {
    Some((_, _, w, h)) => (w, h)
    None =>
      match self.resolve_frame {
        Some(f) =>
          match f(node_id) {
            Some(r) => (r.w, r.h)
            None => (0.0, 0.0)
          }
        None => (0.0, 0.0)
      }
  }
}

///|
/// Set the playback speed multiplier (`1.0` = normal, `0.35` = slow motion)
/// applied to subsequent `step(dt)` calls on `self`.
pub fn SamplerMotion::set_playback_rate(
  self : SamplerMotion,
  rate : Double,
) -> Unit {
  self.playback_rate_val = if rate > 0.0 { rate } else { 1.0 }
}

///|
/// Return the current playback speed multiplier on `self`.
pub fn SamplerMotion::playback_rate(self : SamplerMotion) -> Double {
  self.playback_rate_val
}

///|
/// Return the cumulative animation clock time in seconds on `self`.
pub fn SamplerMotion::clock(self : SamplerMotion) -> Double {
  self.clock_sec_val
}

///|
/// Return the active Tailwind keyframe animation CSS string on `node_id`, if any.
pub fn SamplerMotion::active_keyframe_animation(
  self : SamplerMotion,
  node_id : Int32,
) -> String? {
  self.keyframe_anims.get(node_id)
}

///|
/// Advance all active sampler tracks by `dt * playback_rate` seconds and return
/// the merged zero-layout visual updates for this frame.
pub fn SamplerMotion::step(
  self : SamplerMotion,
  dt : Double,
) -> Array[@MotionUi.SampledUpdate] {
  let eff_dt = dt.max(0.0) * self.playback_rate_val
  self.clock_sec_val += eff_dt
  self.backend.step(eff_dt)
}

///|
/// Deterministically advance `self` until `clock() == target_sec` (bypassing
/// `playback_rate`) and return the merged updates.
pub fn SamplerMotion::advance_to(
  self : SamplerMotion,
  target_sec : Double,
) -> Array[@MotionUi.SampledUpdate] {
  if target_sec <= self.clock_sec_val {
    return []
  }
  let delta = target_sec - self.clock_sec_val
  self.clock_sec_val = target_sec
  self.backend.step(delta)
}

///|
/// Return `true` while any channel animation is still in flight.
pub fn SamplerMotion::has_active(self : SamplerMotion) -> Bool {
  self.backend.has_active()
}

///|
/// Snapshot cumulative delegation counters on `self`.
pub fn SamplerMotion::stats(self : SamplerMotion) -> SamplerMotionStats {
  {
    frame_anims: self.frame_anims,
    visual_anims: self.visual_anims,
    enter_anims: self.enter_anims,
    retire_anims: self.retire_anims,
  }
}

///|
/// Build the `@HostDriverCore.HostMotionOps[Int32]` vtable backed by `self`.
pub fn SamplerMotion::motion_ops(
  self : SamplerMotion,
) -> @HostDriverCore.HostMotionOps[Int32] {
  @HostDriverCore.HostMotionOps::make(
    animate_frame=fn(node_id, from_rect, to_rect, tr) {
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return
      }
      let changes = @HostMotionCommon.build_frame_changes(
        from_rect, to_rect, curve,
      )
      if !changes.is_empty() {
        self.frame_anims += 1
        self.backend.apply(node_id, changes)
      }
    },
    animate_visuals=fn(node_id, prev_vis, next_vis, patch, tr) {
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return
      }
      let changes = @HostMotionCommon.build_visual_changes(
        prev_vis,
        next_vis,
        patch,
        curve,
        fn() { self.node_size(node_id) },
      )
      if !changes.is_empty() {
        self.visual_anims += 1
        self.backend.apply(node_id, changes)
      }
    },
    animate_presence_enter=fn(node_id, effect, tr) {
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return
      }
      let (w, h) = self.node_size(node_id)
      let changes = @HostMotionCommon.build_presence_changes(
        w, h, effect, curve, true,
      )
      if !changes.is_empty() {
        self.enter_anims += 1
        self.backend.apply(node_id, changes)
      }
    },
    retire_node=fn(node_id, effect, tr, finalize) {
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return false
      }
      let (w, h) = self.node_size(node_id)
      let changes = @HostMotionCommon.build_presence_changes(
        w, h, effect, curve, false,
      )
      if changes.is_empty() {
        return false
      }
      let accepted = self.backend.retire(node_id, changes, finalize)
      if accepted {
        self.retire_anims += 1
        if self.on_retire_start is Some(cb) {
          cb(node_id)
        }
      }
      accepted
    },
    presentation_frame=fn(node_id) {
      match self.backend.presentation_rect(node_id) {
        Some((x, y, w, h)) => Some(@Taffy.Rect::new(x~, y~, w~, h~))
        None =>
          match self.resolve_frame {
            Some(f) => f(node_id)
            None => None
          }
      }
    },
    cancel_node=fn(node_id) {
      self.keyframe_anims.remove(node_id)
      self.backend.cancel(node_id)
    },
    sync_keyframe_animation=fn(node_id, raw_anim) {
      match @HostMotionCommon.parse_tailwind_keyframe(raw_anim) {
        Some(_) =>
          match raw_anim {
            Some(s) => self.keyframe_anims[node_id] = s
            None => self.keyframe_anims.remove(node_id)
          }
        None => self.keyframe_anims.remove(node_id)
      }
    },
  )
}
