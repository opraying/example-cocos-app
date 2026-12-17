///|
/// Presentation-driven motion bridge (`PresentationMotion`) implementing
/// `@HostDriverCore.HostMotionOps[Int32]` for any host that can write a sampled
/// presentation over its model tree (GTK 4, WinUI 3, Android Views, Win32).
///
/// Curves are sampled by the portable `@MotionUi.SamplerBackend` (the same
/// `@MotionCurve.Curve::progress` that Core Animation / WAAPI hosts play, so
/// springs, timing curves, additive residuals and retire lifecycles match
/// AppKit / UIKit) on the host's frame clock (`PresentationTarget.request_frame`,
/// only while something animates). Each frame the sampled presentation goes
/// through the `PresentationTarget`:
///
/// - `Opacity` -> `set_opacity`
/// - `Position` (offset from the model frame) and `AffineTransform` ->
///   `set_transform` (one node-local affine, no layout pass)
/// - `Bounds` -> `set_size`
/// - `BackgroundColor` / `CornerRadius` / `BorderWidth` / `BorderColor` ->
///   `set_paint`
///
/// and the model value is restored once a channel settles. Retiring nodes stop
/// hit testing (`set_interactive`). `reduce_motion` snaps.
///
/// A surface implements `@HostDriverCore.PresentationHost`; the platform packages
/// (`HostMotionGtk`, `HostMotionWinUI3`, ...) only name the types for it.

///|
/// Telemetry counters recorded by `PresentationMotion`.
#derive(Eq, Debug)
pub(all) struct PresentationMotionStats {
  frame_anims : Int32
  visual_anims : Int32
  enter_anims : Int32
  retire_anims : Int32
  /// Frame-clock ticks that sampled the backend.
  frames : Int32
  /// Sampled `(node, channel)` values written to the target.
  samples : Int32
  /// `(node, channel)` tracks animating right now.
  active : Int32
  /// Highest `active` seen.
  peak_active : Int32
}

///|
pub impl Show for PresentationMotionStats with fn output(self, logger) {
  logger.write_string(
    "PresentationMotionStats(frame=\{self.frame_anims}, visual=\{self.visual_anims}, enter=\{self.enter_anims}, retire=\{self.retire_anims}, frames=\{self.frames}, samples=\{self.samples}, active=\{self.active}, peak_active=\{self.peak_active})",
  )
}

///|
/// Where sampled presentation values go. A platform package builds one over
/// its surface; tests pass a recording fake.
pub(all) struct PresentationTarget {
  /// Model frame `(x, y, w, h)` in parent coordinates.
  model_frame : (Int32) -> (Double, Double, Double, Double)?
  /// `None` restores the model opacity.
  set_opacity : (Int32, Double?) -> Unit
  /// 2D affine `(a, b, c, d, e, f)`, node-local, top-left origin; `None` = identity.
  set_transform : (Int32, (Double, Double, Double, Double, Double, Double)?) -> Unit
  /// `None` restores the model size.
  set_size : (Int32, (Double, Double)?) -> Unit
  /// Background rgba, corner radius, border width, border rgba (`0..1`).
  set_paint : (
    Int32,
    (Double, Double, Double, Double)?,
    Double?,
    Double?,
    (Double, Double, Double, Double)?,
  ) -> Unit
  reset_paint : (Int32) -> Unit
  set_interactive : (Int32, Bool) -> Unit
  request_frame : ((Double) -> Unit) -> Unit
  reduce_motion : () -> Bool
}

///|
priv struct PaintAcc {
  mut bg : (Double, Double, Double, Double)?
  mut radius : Double?
  mut border_width : Double?
  mut border_color : (Double, Double, Double, Double)?
}

///|
/// Sampler-driven `MotionOps[Int32]` bridge writing through a `PresentationTarget`.
pub struct PresentationMotion {
  backend : @MotionUi.SamplerBackend
  priv target : PresentationTarget
  priv pos_target : Map[Int32, (Double, Double)]
  priv pos_offset : Map[Int32, (Double, Double)]
  priv affine : Map[Int32, @MotionCore.Matrix]
  priv size_now : Map[Int32, (Double, Double)]
  priv live_keys : Map[(Int32, @MotionLower.Channel), Bool]
  priv keyframe_anims : Map[Int32, String]
  priv mut ticking : Bool
  priv mut last_ms : Double?
  priv mut speed_val : Double
  priv mut frame_anims : Int32
  priv mut visual_anims : Int32
  priv mut enter_anims : Int32
  priv mut retire_anims : Int32
  priv mut frames : Int32
  priv mut samples : Int32
  priv mut peak_active : Int32
}

///|
/// Construct a `PresentationMotion` writing presentation values through `target`.
pub fn PresentationMotion::new(
  target : PresentationTarget,
) -> PresentationMotion {
  {
    backend: @MotionUi.SamplerBackend::new(),
    target,
    pos_target: Map([]),
    pos_offset: Map([]),
    affine: Map([]),
    size_now: Map([]),
    live_keys: Map([]),
    keyframe_anims: Map([]),
    ticking: false,
    last_ms: None,
    speed_val: 1.0,
    frame_anims: 0,
    visual_anims: 0,
    enter_anims: 0,
    retire_anims: 0,
    frames: 0,
    samples: 0,
    peak_active: 0,
  }
}

///|
/// `PresentationTarget` writing to `surface`'s presentation layer.
pub fn[S : @HostDriverCore.PresentationHost] presentation_target(
  surface : S,
) -> PresentationTarget {
  {
    model_frame: fn(id) { S::model_frame_of(surface, id) },
    set_opacity: fn(id, v) { S::set_presentation_opacity(surface, id, v) },
    set_transform: fn(id, m) { S::set_presentation_transform(surface, id, m) },
    set_size: fn(id, s) { S::set_presentation_size(surface, id, s) },
    set_paint: fn(id, bg, radius, bw, bc) {
      S::set_presentation_paint_parts(surface, id, bg, radius, bw, bc)
    },
    reset_paint: fn(id) { S::reset_presentation_paint(surface, id) },
    set_interactive: fn(id, on) {
      S::set_presentation_interactive(surface, id, on)
    },
    request_frame: fn(cb) { S::request_frame(surface, cb) },
    reduce_motion: fn() { S::reduce_motion(surface) },
  }
}

///|
/// Attach a `PresentationMotion` to `surface`, registering its
/// `MotionOps[Int32]` via `set_motion_ops`. Call before the surface's
/// `host_ops()` is captured (the `setup` hook of `mount_window` /
/// `mount_session`).
pub fn[S : @HostDriverCore.PresentationHost] PresentationMotion::attach(
  surface : S,
) -> PresentationMotion {
  let host = PresentationMotion::new(presentation_target(surface))
  S::set_motion_ops(surface, Some(host.motion_ops()))
  host
}

///|
/// Playback speed (`1.0` = real time, `0.25` = slow motion for inspection).
pub fn PresentationMotion::set_speed(
  self : PresentationMotion,
  speed : Double,
) -> Unit {
  self.speed_val = if speed > 0.0 { speed } else { 1.0 }
}

///|
pub fn PresentationMotion::speed(self : PresentationMotion) -> Double {
  self.speed_val
}

///|
/// `true` while any channel animation is in flight.
pub fn PresentationMotion::has_active(self : PresentationMotion) -> Bool {
  self.backend.has_active()
}

///|
/// Active Tailwind keyframe animation recorded on `node` (not rendered yet).
pub fn PresentationMotion::active_keyframe_animation(
  self : PresentationMotion,
  node : Int32,
) -> String? {
  self.keyframe_anims.get(node)
}

///|
/// Snapshot cumulative counters and the live track count.
pub fn PresentationMotion::stats(
  self : PresentationMotion,
) -> PresentationMotionStats {
  {
    frame_anims: self.frame_anims,
    visual_anims: self.visual_anims,
    enter_anims: self.enter_anims,
    retire_anims: self.retire_anims,
    frames: self.frames,
    samples: self.samples,
    active: self.backend.active_count(),
    peak_active: self.peak_active,
  }
}

///|
fn PresentationMotion::write_transform(
  self : PresentationMotion,
  node : Int32,
) -> Unit {
  let (ox, oy) = self.pos_offset.get(node).unwrap_or((0.0, 0.0))
  match self.affine.get(node) {
    Some(m) =>
      (self.target.set_transform)(
        node,
        Some((m.a, m.b, m.c, m.d, m.e + ox, m.f + oy)),
      )
    None =>
      if ox == 0.0 && oy == 0.0 {
        (self.target.set_transform)(node, None)
      } else {
        (self.target.set_transform)(node, Some((1.0, 0.0, 0.0, 1.0, ox, oy)))
      }
  }
}

///|
/// Write sampled values to the target (one transform / paint write per node).
fn PresentationMotion::apply_updates(
  self : PresentationMotion,
  updates : Array[@MotionUi.SampledUpdate],
) -> Unit {
  let transform_dirty : Array[Int32] = []
  let paint : Map[Int32, PaintAcc] = Map([])
  let paint_of = fn(node : Int32) -> PaintAcc {
    match paint.get(node) {
      Some(p) => p
      None => {
        let p : PaintAcc = {
          bg: None,
          radius: None,
          border_width: None,
          border_color: None,
        }
        paint[node] = p
        p
      }
    }
  }
  for u in updates {
    let node = u.node
    let mut wrote = true
    match (u.channel, u.value) {
      (Opacity, Scalar(v)) => (self.target.set_opacity)(node, Some(v))
      (Position, Point(x, y)) => {
        let (tx, ty) = self.pos_target.get(node).unwrap_or((x, y))
        self.pos_offset[node] = (x - tx, y - ty)
        if !transform_dirty.contains(node) {
          transform_dirty.push(node)
        }
      }
      (AffineTransform, Affine(m)) => {
        self.affine[node] = m
        if !transform_dirty.contains(node) {
          transform_dirty.push(node)
        }
      }
      (Bounds, Point(w, h)) => {
        self.size_now[node] = (w, h)
        (self.target.set_size)(node, Some((w, h)))
      }
      (BackgroundColor, Rgba(r, g, b, a)) =>
        paint_of(node).bg = Some((r, g, b, a))
      (CornerRadius, Scalar(r)) => paint_of(node).radius = Some(r)
      (BorderWidth, Scalar(w)) => paint_of(node).border_width = Some(w)
      (BorderColor, Rgba(r, g, b, a)) =>
        paint_of(node).border_color = Some((r, g, b, a))
      _ => wrote = false
    }
    if wrote {
      self.samples += 1
    }
  }
  for node in transform_dirty {
    self.write_transform(node)
  }
  for node, p in paint {
    (self.target.set_paint)(
      node,
      p.bg,
      p.radius,
      p.border_width,
      p.border_color,
    )
  }
}

///|
/// Put the model value of a settled `(node, channel)` back on screen.
fn PresentationMotion::restore(
  self : PresentationMotion,
  node : Int32,
  channel : @MotionLower.Channel,
) -> Unit {
  match channel {
    Opacity => (self.target.set_opacity)(node, None)
    Position => {
      self.pos_offset.remove(node)
      self.pos_target.remove(node)
      self.write_transform(node)
    }
    AffineTransform => {
      self.affine.remove(node)
      self.write_transform(node)
    }
    Bounds => {
      self.size_now.remove(node)
      (self.target.set_size)(node, None)
    }
    BackgroundColor | CornerRadius | BorderWidth | BorderColor =>
      (self.target.reset_paint)(node)
    _ => ()
  }
}

///|
/// Drop all per-node presentation bookkeeping (node retired or cancelled).
fn PresentationMotion::forget(self : PresentationMotion, node : Int32) -> Unit {
  self.pos_target.remove(node)
  self.pos_offset.remove(node)
  self.affine.remove(node)
  self.size_now.remove(node)
  let stale : Array[(Int32, @MotionLower.Channel)] = []
  for key, _ in self.live_keys {
    if key.0 == node {
      stale.push(key)
    }
  }
  for key in stale {
    self.live_keys.remove(key)
  }
}

///|
/// Advance every track by `dt_sec` (scaled by `speed`), write the sampled
/// presentation, and restore channels that settled. Returns `has_active()`.
pub fn PresentationMotion::advance(
  self : PresentationMotion,
  dt_sec : Double,
) -> Bool {
  self.frames += 1
  let updates = self.backend.step(dt_sec.max(0.0) * self.speed_val)
  self.apply_updates(updates)
  let seen : Map[(Int32, @MotionLower.Channel), Bool] = Map([])
  for u in updates {
    seen[(u.node, u.channel)] = true
  }
  let settled : Array[(Int32, @MotionLower.Channel)] = []
  for key, _ in self.live_keys {
    if !seen.contains(key) {
      settled.push(key)
    }
  }
  let active = self.backend.has_active()
  if !active {
    // Everything emitted its landing value this step.
    for key, _ in seen {
      settled.push(key)
    }
  }
  self.live_keys.clear()
  if active {
    for key, _ in seen {
      self.live_keys[key] = true
    }
  }
  for key in settled {
    self.restore(key.0, key.1)
  }
  let n = self.backend.active_count()
  if n > self.peak_active {
    self.peak_active = n
  }
  active
}

///|
fn PresentationMotion::tick(self : PresentationMotion, now_ms : Double) -> Unit {
  let dt = match self.last_ms {
    Some(prev) => ((now_ms - prev) / 1000.0).max(0.0).min(0.1)
    None => 1.0 / 60.0
  }
  self.last_ms = Some(now_ms)
  if self.advance(dt) {
    (self.target.request_frame)(fn(t) { self.tick(t) })
  } else {
    self.ticking = false
    self.last_ms = None
  }
}

///|
fn PresentationMotion::ensure_ticking(self : PresentationMotion) -> Unit {
  if !self.ticking && self.backend.has_active() {
    self.ticking = true
    self.last_ms = None
    (self.target.request_frame)(fn(t) { self.tick(t) })
  }
}

///|
/// Show `node`'s first frame (its `from` values) right away, so the model
/// value written by the session never flashes before the first tick.
fn PresentationMotion::apply_now(
  self : PresentationMotion,
  node : Int32,
) -> Unit {
  let mine = self.backend.step(0.0).filter(fn(u) { u.node == node })
  self.apply_updates(mine)
  for u in mine {
    self.live_keys[(u.node, u.channel)] = true
  }
  let n = self.backend.active_count()
  if n > self.peak_active {
    self.peak_active = n
  }
  self.ensure_ticking()
}

///|
fn PresentationMotion::record_targets(
  self : PresentationMotion,
  node : Int32,
  changes : Array[@MotionUi.Change],
) -> Unit {
  for ch in changes {
    if ch.channel is Position && ch.to is Point(x, y) {
      self.pos_target[node] = (x, y)
    }
  }
}

///|
fn PresentationMotion::node_size(
  self : PresentationMotion,
  node : Int32,
) -> (Double, Double) {
  match self.size_now.get(node) {
    Some(s) => s
    None =>
      match (self.target.model_frame)(node) {
        Some((_, _, w, h)) => (w, h)
        None => (0.0, 0.0)
      }
  }
}

///|
fn PresentationMotion::start(
  self : PresentationMotion,
  node : Int32,
  changes : Array[@MotionUi.Change],
) -> Unit {
  self.record_targets(node, changes)
  self.backend.apply(node, changes)
  self.apply_now(node)
}

///|
/// Build the `@HostDriverCore.HostMotionOps[Int32]` vtable backed by `self`.
pub fn PresentationMotion::motion_ops(
  self : PresentationMotion,
) -> @HostDriverCore.HostMotionOps[Int32] {
  @HostDriverCore.HostMotionOps::make(
    animate_frame=fn(node, from_rect, to_rect, tr) {
      if (self.target.reduce_motion)() {
        return
      }
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return
      }
      let changes = @HostMotionCommon.build_frame_changes(
        from_rect, to_rect, curve,
      )
      if !changes.is_empty() {
        self.frame_anims += 1
        self.start(node, changes)
      }
    },
    animate_visuals=fn(node, prev_vis, next_vis, patch, tr) {
      if (self.target.reduce_motion)() {
        return
      }
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return
      }
      let changes = @HostMotionCommon.build_visual_changes(
        prev_vis,
        next_vis,
        patch,
        curve,
        fn() { self.node_size(node) },
      )
      if !changes.is_empty() {
        self.visual_anims += 1
        self.start(node, changes)
      }
    },
    animate_presence_enter=fn(node, effect, tr) {
      if (self.target.reduce_motion)() {
        return
      }
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return
      }
      let (w, h) = self.node_size(node)
      let changes = @HostMotionCommon.build_presence_changes(
        w, h, effect, curve, true,
      )
      if !changes.is_empty() {
        self.enter_anims += 1
        self.start(node, changes)
      }
    },
    retire_node=fn(node, effect, tr, finalize) {
      if (self.target.reduce_motion)() {
        return false
      }
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return false
      }
      let (w, h) = self.node_size(node)
      let changes = @HostMotionCommon.build_presence_changes(
        w, h, effect, curve, false,
      )
      if changes.is_empty() {
        return false
      }
      self.record_targets(node, changes)
      let accepted = self.backend.retire(node, changes, fn() {
        self.forget(node)
        finalize()
      })
      if accepted {
        self.retire_anims += 1
        (self.target.set_interactive)(node, false)
        self.apply_now(node)
      }
      accepted
    },
    presentation_frame=fn(node) {
      match (self.target.model_frame)(node) {
        Some((x, y, w, h)) => {
          let (ox, oy) = self.pos_offset.get(node).unwrap_or((0.0, 0.0))
          let (pw, ph) = self.size_now.get(node).unwrap_or((w, h))
          Some(@Taffy.Rect::new(x=x + ox, y=y + oy, w=pw, h=ph))
        }
        None => None
      }
    },
    cancel_node=fn(node) {
      self.keyframe_anims.remove(node)
      self.backend.cancel(node)
      let touched : Array[@MotionLower.Channel] = []
      for key, _ in self.live_keys {
        if key.0 == node {
          touched.push(key.1)
        }
      }
      for ch in touched {
        self.restore(node, ch)
      }
      if self.pos_offset.contains(node) || self.affine.contains(node) {
        self.pos_offset.remove(node)
        self.affine.remove(node)
        self.write_transform(node)
      }
      if self.size_now.contains(node) {
        self.size_now.remove(node)
        (self.target.set_size)(node, None)
      }
      self.forget(node)
    },
    sync_keyframe_animation=fn(node, raw_anim) {
      match @HostMotionCommon.parse_tailwind_keyframe(raw_anim) {
        Some(_) =>
          match raw_anim {
            Some(s) => self.keyframe_anims[node] = s
            None => self.keyframe_anims.remove(node)
          }
        None => self.keyframe_anims.remove(node)
      }
    },
  )
}
