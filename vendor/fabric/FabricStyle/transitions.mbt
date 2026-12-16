///|
/// Non-compositor fallback CSS `transition-*` & harmonic spring interpolation tracker (`TransitionTracker`).
/// Bypassed completely when a compositor `HostMotionOps` (`opraying/motion`) backend is attached.
/// Interpolates `background`, `text_color`, `border_color`, `opacity`, and `transform` smoothly
/// across display frames from current in-flight values without snapping on mid-flight retargets.

///|
priv struct NodeTransition {
  mut elapsed_ms : Double
  delay_ms : Double
  settle_ms : Double
  spring : (Double, Double, Double)?
  timing : TimingFn
  animate_colors : Bool
  animate_opacity : Bool
  animate_transform : Bool
  from_bg : @TailwindTokens.RgbaColor
  to_bg : @TailwindTokens.RgbaColor
  from_text_color : @TailwindTokens.RgbaColor
  to_text_color : @TailwindTokens.RgbaColor
  from_opacity : Double
  to_opacity : Double
  from_transform : Transform2D
  to_transform : Transform2D
  target_visuals : NodeVisuals
  mut current_visuals : NodeVisuals
}

///|
/// Stateful frame-driven transition interpolator keyed by node ID.
pub struct TransitionTracker {
  priv active : Map[Int32, NodeTransition]
}

///|
/// Create an empty `TransitionTracker`.
pub fn TransitionTracker::new() -> TransitionTracker {
  { active: Map([]), }
}

///|
/// Return `true` when at least one transition track is currently in flight.
pub fn TransitionTracker::has_active(self : TransitionTracker) -> Bool {
  !self.active.is_empty()
}

///|
/// Return the number of currently active transition tracks.
pub fn TransitionTracker::active_count(self : TransitionTracker) -> Int32 {
  self.active.length()
}

///|
/// Remove any active transition for `node_id` (e.g. on unmount).
pub fn TransitionTracker::remove_node(
  self : TransitionTracker,
  node_id : Int32,
) -> Unit {
  self.active.remove(node_id)
}

///|
/// Clear all active transitions.
pub fn TransitionTracker::clear(self : TransitionTracker) -> Unit {
  self.active.clear()
}

///|
#inline
fn lerp_double(a : Double, b : Double, t : Double) -> Double {
  a + (b - a) * t
}

///|
#inline
fn clamp01(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn lerp_color(
  a : @TailwindTokens.RgbaColor,
  b : @TailwindTokens.RgbaColor,
  t : Double,
) -> @TailwindTokens.RgbaColor {
  let c = @Colors.Color::from_packed(a.to_u32()).lerp(
    @Colors.Color::from_packed(b.to_u32()),
    t,
  )
  @TailwindTokens.RgbaColor::from_u32(c.packed)
}

///|
fn lerp_transform(a : Transform2D, b : Transform2D, t : Double) -> Transform2D {
  {
    tx: lerp_double(a.tx, b.tx, t),
    ty: lerp_double(a.ty, b.ty, t),
    sx: lerp_double(a.sx, b.sx, t),
    sy: lerp_double(a.sy, b.sy, t),
    rotate_deg: lerp_double(a.rotate_deg, b.rotate_deg, t),
  }
}

///|
fn eval_transition_progress(
  elapsed_ms : Double,
  delay_ms : Double,
  settle_ms : Double,
  spring : (Double, Double, Double)?,
  timing : TimingFn,
) -> (Double, Bool) {
  let active_ms = elapsed_ms - delay_ms
  if active_ms <= 0.0 {
    return (0.0, false)
  }
  match spring {
    Some((stiffness, damping, mass)) =>
      if active_ms >= settle_ms {
        (1.0, true)
      } else {
        let m = if mass > 0.01 { mass } else { 1.0 }
        let k = if stiffness > 0.1 { stiffness } else { 180.0 }
        let c = if damping > 0.1 { damping } else { 20.0 }
        (spring_progress(k, c, m, active_ms / 1000.0), false)
      }
    None =>
      if active_ms >= settle_ms {
        (1.0, true)
      } else {
        (timing.eval(active_ms / settle_ms), false)
      }
  }
}

///|
fn transition_property_flags(prop : String?) -> (Bool, Bool, Bool) {
  match prop {
    None => (true, true, true)
    Some(p) =>
      if p == "none" {
        (false, false, false)
      } else if p == "colors" || p.contains("color") {
        (true, false, false)
      } else if p == "opacity" {
        (false, true, false)
      } else if p == "transform" {
        (false, false, true)
      } else {
        // default / all
        (true, true, true)
      }
  }
}

///|
fn sample_visuals(tr : NodeTransition, progress : Double) -> NodeVisuals {
  let tv = tr.target_visuals
  let next_bg = if tr.animate_colors {
    lerp_color(tr.from_bg, tr.to_bg, progress)
  } else {
    tv.view.background
  }
  let next_tc = if tr.animate_colors {
    lerp_color(tr.from_text_color, tr.to_text_color, progress)
  } else {
    tv.text.color
  }
  let next_op = if tr.animate_opacity {
    lerp_double(tr.from_opacity, tr.to_opacity, clamp01(progress))
  } else {
    tv.view.opacity
  }
  let next_tr = if tr.animate_transform {
    lerp_transform(tr.from_transform, tr.to_transform, progress)
  } else {
    tv.view.transform
  }
  let next_tr_ops = if tr.animate_transform &&
    tr.from_transform != tr.to_transform &&
    !has_non_decomposable_ops(tv.view.transform_ops) {
    transform_2d_to_ops(next_tr)
  } else {
    tv.view.transform_ops
  }
  {
    ..tv,
    view: {
      ..tv.view,
      background: next_bg,
      opacity: next_op,
      transform: next_tr,
      transform_ops: next_tr_ops,
    },
    text: { ..tv.text, color: next_tc, },
  }
}

///|
/// Synchronize a newly resolved target `NodeVisuals` for `node_id`.
/// If `target.transition` is set (and `!reduce_motion`) and an animatable property changed
/// relative to `prev` (or the current in-flight visuals), arms/retargets a smooth transition
/// and returns the starting visuals for the current frame; otherwise returns `target` directly.
pub fn TransitionTracker::sync_target(
  self : TransitionTracker,
  node_id : Int32,
  prev : NodeVisuals?,
  target : NodeVisuals,
  reduce_motion~ : Bool = false,
) -> NodeVisuals {
  if reduce_motion {
    if !self.active.is_empty() {
      self.active.remove(node_id)
    }
    return target
  }
  guard target.transition is Some(spec) else {
    if !self.active.is_empty() {
      self.active.remove(node_id)
    }
    return target
  }
  let (anim_colors, anim_opacity, anim_transform) = transition_property_flags(
    target.transition_property,
  )
  if !anim_colors && !anim_opacity && !anim_transform {
    if !self.active.is_empty() {
      self.active.remove(node_id)
    }
    return target
  }
  let start_vis : NodeVisuals = match self.active.get(node_id) {
    Some(existing) => {
      if existing.target_visuals.view.background == target.view.background &&
        existing.target_visuals.text.color == target.text.color &&
        existing.target_visuals.view.opacity == target.view.opacity &&
        existing.target_visuals.view.transform == target.view.transform &&
        (
          physical_equal(
            existing.target_visuals.view.transform_ops,
            target.view.transform_ops,
          ) ||
          (
            existing.target_visuals.view.transform_ops.is_empty() &&
            target.view.transform_ops.is_empty()
          ) ||
          existing.target_visuals.view.transform_ops ==
          target.view.transform_ops
        ) {
        // Animatable target unchanged, but non-animatable fields of `target`
        // may have moved: retarget the in-flight transition onto the new
        // visuals (same `from_*` / elapsed) so `step` finishes at `target`.
        let updated : NodeTransition = { ..existing, target_visuals: target, }
        let (progress, done) = eval_transition_progress(
          existing.elapsed_ms,
          existing.delay_ms,
          existing.settle_ms,
          existing.spring,
          existing.timing,
        )
        if done {
          self.active.remove(node_id)
          return target
        }
        let sampled = sample_visuals(updated, progress)
        self.active[node_id] = { ..updated, current_visuals: sampled, }
        return sampled
      }
      existing.current_visuals
    }
    None =>
      match prev {
        Some(p) => p
        None => return target
      }
  }
  let colors_changed = anim_colors &&
    (
      start_vis.view.background != target.view.background ||
      start_vis.text.color != target.text.color
    )
  let opacity_changed = anim_opacity &&
    start_vis.view.opacity != target.view.opacity
  let transform_changed = anim_transform &&
    start_vis.view.transform != target.view.transform
  if !colors_changed && !opacity_changed && !transform_changed {
    // Already at the target on every animatable channel: retire any
    // in-flight entry so a later `step` cannot resurrect its stale target.
    if !self.active.is_empty() {
      self.active.remove(node_id)
    }
    return target
  }
  let duration_ms = if spec.duration_ms > 0.0 {
    spec.duration_ms
  } else {
    150.0
  }
  let settle_ms = match spec.spring {
    Some((stiffness, damping, mass)) => {
      let m = if mass > 0.01 { mass } else { 1.0 }
      let k = if stiffness > 0.1 { stiffness } else { 180.0 }
      let c = if damping > 0.1 { damping } else { 20.0 }
      spring_settle_sec(k, c, m) * 1000.0
    }
    None => duration_ms
  }
  let tr : NodeTransition = {
    elapsed_ms: 0.0,
    delay_ms: if spec.delay_ms > 0.0 {
      spec.delay_ms
    } else {
      0.0
    },
    settle_ms,
    spring: spec.spring,
    timing: TimingFn::parse(target.transition_timing),
    animate_colors: anim_colors,
    animate_opacity: anim_opacity,
    animate_transform: anim_transform,
    from_bg: start_vis.view.background,
    to_bg: target.view.background,
    from_text_color: start_vis.text.color,
    to_text_color: target.text.color,
    from_opacity: start_vis.view.opacity,
    to_opacity: target.view.opacity,
    from_transform: start_vis.view.transform,
    to_transform: target.view.transform,
    target_visuals: target,
    current_visuals: start_vis,
  }
  let initial = sample_visuals(tr, 0.0)
  tr.current_visuals = initial
  self.active[node_id] = tr
  initial
}

///|
/// Advance all active transitions by `dt_ms` milliseconds and return `(node_id, visuals)` updates.
pub fn TransitionTracker::step(
  self : TransitionTracker,
  dt_ms : Double,
) -> Array[(Int32, NodeVisuals)] {
  if self.active.is_empty() || dt_ms <= 0.0 {
    return []
  }
  let updates : Array[(Int32, NodeVisuals)] = []
  let finished : Array[Int32] = []
  for id, tr in self.active {
    tr.elapsed_ms = tr.elapsed_ms + dt_ms
    let (progress, done) = eval_transition_progress(
      tr.elapsed_ms,
      tr.delay_ms,
      tr.settle_ms,
      tr.spring,
      tr.timing,
    )
    let next_vis = if done {
      finished.push(id)
      tr.target_visuals
    } else {
      sample_visuals(tr, progress)
    }
    tr.current_visuals = next_vis
    updates.push((id, next_vis))
  }
  for id in finished {
    self.active.remove(id)
  }
  updates
}
