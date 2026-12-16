///|
/// Core Animation UI Motion backend (`CABackend`) implementing `@MotionUi.Backend`
/// on backing `CALayer`s of AppKit `NSView` trees.
///
/// Key invariants (validated by Phase 0 Spikes 1–3):
/// 1. Overdamped (`zeta > 1`), `play_in`-compressed, or non-zero-velocity springs
///    are lowered via `@MotionUi.lower_change` into `CAKeyframeAnimation`s; only
///    `zeta <= 1` natural zero-velocity springs emit `CASpringAnimation`.
/// 2. Additive residual keys on the same `(node, keyPath)` fold automatically into
///    a single `FromPresentation` animation once more than 2 additive animations
///    are concurrently in flight.
/// 3. Retire completion blocks are guarded by an idempotent generation token and
///    backed by a lightweight commit-time deadline scavenger so paused ancestor
///    clocks never leak retired subtrees permanently.

///|
priv struct PendingRetire {
  gen : Int32
  deadline : Double
  fired : Ref[Bool]
  finalize : () -> Unit
}

///|
/// Core Animation compositor driver implementing `@MotionUi.Backend`.
pub struct CABackend {
  priv resolve_layer : (Int32, @MotionLower.Channel) -> @QuartzCore.CALayer?
  priv mut clock_origin : Double?
  priv centered_anchor : Bool
  priv serial : Ref[Int32]
  priv additive_keys : Map[(Int32, String), Array[String]]
  priv retires : Map[Int32, PendingRetire]
  priv active_nodes : Map[Int32, Bool]
  /// Runs a callback after a delay in seconds (an `NSTimer` on the main run
  /// loop). Arms the retire deadline so `finalize` runs even when the
  /// transaction's completion block never fires (window off screen, layer
  /// removed) and no later `apply` / `retire` drives the scavenger.
  priv mut schedule_after : ((Double, () -> Unit) -> Unit)?
}

///|
/// Construct a `CABackend` resolving `(node_id, channel)` to a target `CALayer`.
/// Pass `clock_origin = Some(1000.0)` in headless parity tests whose container
/// layer is frozen (`speed = 0`, `timeOffset = origin + t`); leave `None` for
/// live windows (`beginTime = 0` or `convert_time_from_layer + delay`).
/// Set `centered_anchor = true` for UIKit `UIView` layers (`anchorPoint = (0.5, 0.5)`)
/// so `presentation_rect` converts layer center `position` back to top-left `(x, y, w, h)`.
pub fn CABackend::new(
  resolve_layer : (Int32, @MotionLower.Channel) -> @QuartzCore.CALayer?,
  clock_origin? : Double,
  centered_anchor~ : Bool = false,
) -> CABackend {
  {
    resolve_layer,
    clock_origin,
    centered_anchor,
    serial: { val: 1, },
    additive_keys: Map([]),
    retires: Map([]),
    active_nodes: Map([]),
    schedule_after: None,
  }
}

///|
/// Install the delayed-callback hook (`(delay_sec, cb)`) that guarantees a
/// retire's `finalize` by its deadline; `None` relies on Core Animation's
/// completion block and the scavenger run by later `apply` / `retire`.
pub fn CABackend::set_scheduler(
  self : CABackend,
  schedule_after : ((Double, () -> Unit) -> Unit)?,
) -> Unit {
  self.schedule_after = schedule_after
}

///|
/// Number of retires still waiting for their exit animation to finish.
pub fn CABackend::pending_retire_count(self : CABackend) -> Int32 {
  self.retires.length()
}

///|
fn CABackend::maybe_prune_active_node(self : CABackend, node : Int32) -> Unit {
  if self.retires.contains(node) {
    return
  }
  for k, _ in self.additive_keys {
    if k.0 == node {
      return
    }
  }
  self.active_nodes.remove(node)
}

///|
/// Finalize every pending retire now (for example before tearing a window
/// down, or in tests whose layer clock is frozen).
pub fn CABackend::finish_retires(self : CABackend) -> Unit {
  let pending : Array[(Int32, PendingRetire)] = []
  for nid, entry in self.retires {
    pending.push((nid, entry))
  }
  self.retires.clear()
  for pair in pending {
    let (nid, entry) = pair
    if !entry.fired.val {
      entry.fired.val = true
      (entry.finalize)()
    }
    self.maybe_prune_active_node(nid)
  }
}

///|
/// Override or clear the frozen test clock origin (`None` = live window clock).
pub fn CABackend::set_clock_origin(
  self : CABackend,
  clock_origin : Double?,
) -> Unit {
  self.clock_origin = clock_origin
}

///|
fn presented_layer(layer : @QuartzCore.CALayer) -> @QuartzCore.CALayer {
  match layer.presentation_layer() {
    Some(p) => p
    None => layer
  }
}

///|
fn matrix_from_ca_transform(
  t : @QuartzCore.CATransform3D,
) -> @MotionCore.Matrix {
  { a: t.m11, b: t.m12, c: t.m21, d: t.m22, e: t.m41, f: t.m42, }
}

///|
fn read_presented_sample(
  layer : @QuartzCore.CALayer,
  channel : @MotionLower.Channel,
) -> @MotionLower.Sample? {
  let p = presented_layer(layer)
  match channel {
    Position => {
      let pt = p.position()
      Some(Point(pt.x, pt.y))
    }
    Bounds => {
      let sz = p.bounds().size
      Some(Point(sz.width, sz.height))
    }
    Opacity => Some(Scalar(p.opacity()))
    CornerRadius => Some(Scalar(p.corner_radius()))
    BorderWidth => Some(Scalar(p.border_width()))
    BackgroundColor => {
      let (r, g, b, a) = color_components(p.background_color())
      Some(Rgba(r, g, b, a))
    }
    BorderColor => {
      let (r, g, b, a) = color_components(p.border_color())
      Some(Rgba(r, g, b, a))
    }
    AffineTransform => Some(Affine(matrix_from_ca_transform(p.transform())))
    _ => None
  }
}

///|
fn ui_channel_key_path(channel : @MotionLower.Channel) -> String {
  channel.key_path(Group)
}

///|
fn CABackend::live_additive_keys(
  self : CABackend,
  node : Int32,
  layer : @QuartzCore.CALayer,
  key_path : String,
) -> Array[String] {
  match self.additive_keys.get((node, key_path)) {
    None => []
    Some(recorded) => {
      let active_set = @set.Set([])
      match layer.animation_keys() {
        Some(ns_keys) =>
          for k in ns_keys.to_array() {
            active_set.add(k.to_string())
          }
        None => ()
      }
      // In frozen-clock tests `removedOnCompletion = false` keeps keys present;
      // in live windows CA removes completed animations automatically.
      let kept = recorded.filter(fn(k) { active_set.contains(k) })
      if kept.is_empty() {
        self.additive_keys.remove((node, key_path))
      } else {
        self.additive_keys[(node, key_path)] = kept
      }
      kept
    }
  }
}

///|
fn CABackend::configure_timing(
  self : CABackend,
  layer : @QuartzCore.CALayer,
  anim : @QuartzCore.CAAnimation,
  duration : Double,
  delay : Double,
  hold_forwards : Bool,
) -> Unit {
  let timing = anim.as_camediatiming()
  timing.set_duration(duration)
  match self.clock_origin {
    Some(orig) => {
      timing.set_begin_time(orig + delay)
      anim.set_removed_on_completion(false)
      let mode = if delay > 0.0 {
        @QuartzCore.k_ca_fill_mode_both()
      } else {
        @QuartzCore.k_ca_fill_mode_forwards()
      }
      if mode is Some(m) {
        timing.set_fill_mode(m)
      }
    }
    None => {
      if delay > 0.0 {
        let now_local = layer.convert_time_from_layer(
          @QuartzCore.ca_current_media_time(),
        )
        timing.set_begin_time(now_local + delay)
        if (if hold_forwards {
            @QuartzCore.k_ca_fill_mode_both()
          } else {
            @QuartzCore.k_ca_fill_mode_backwards()
          })
          is Some(m) {
          timing.set_fill_mode(m)
        }
      } else if hold_forwards {
        if @QuartzCore.k_ca_fill_mode_forwards() is Some(m) {
          timing.set_fill_mode(m)
        }
      }
      anim.set_removed_on_completion(!hold_forwards)
    }
  }
}

///|
fn CABackend::build_ca_animation(
  self : CABackend,
  layer : @QuartzCore.CALayer,
  lowered : @MotionUi.LoweredAnim,
  hold_forwards : Bool,
) -> (@QuartzCore.CAAnimation, String, Bool) {
  match lowered {
    Basic(channel~, additive~, from~, to~, duration~, delay~, timing~) => {
      let kp = ui_channel_key_path(channel)
      let basic = @QuartzCore.CABasicAnimation::animation_with_key_path(
        Some(ns(kp)),
      )
      basic.set_from_value(Some(sample_object(channel, from)))
      basic.set_to_value(Some(sample_object(channel, to)))
      basic.as_capropertyanimation().set_additive(additive)
      let ca = basic.as_caanimation()
      ca.set_timing_function(Some(timing_function(timing)))
      self.configure_timing(layer, ca, duration, delay, hold_forwards)
      (ca, kp, additive)
    }
    Spring(
      channel~,
      additive~,
      from~,
      to~,
      stiffness~,
      damping~,
      mass~,
      duration~,
      delay~,
    ) => {
      let kp = ui_channel_key_path(channel)
      let sp = @QuartzCore.CASpringAnimation::animation_with_key_path(
        Some(ns(kp)),
      )
      sp.set_mass(mass)
      sp.set_stiffness(stiffness)
      sp.set_damping(damping)
      sp.set_initial_velocity(0.0)
      sp
      .as_cabasicanimation()
      .set_from_value(Some(sample_object(channel, from)))
      sp.as_cabasicanimation().set_to_value(Some(sample_object(channel, to)))
      sp.as_capropertyanimation().set_additive(additive)
      let ca = sp.as_caanimation()
      ca.set_timing_function(Some(timing_function(Linear)))
      let eff_dur = duration.max(sp.settling_duration())
      self.configure_timing(layer, ca, eff_dur, delay, hold_forwards)
      (ca, kp, additive)
    }
    Keyframes(track~, additive~, duration~, delay~) => {
      let kp = ui_channel_key_path(track.channel)
      let kf = @QuartzCore.CAKeyframeAnimation::animation_with_key_path(
        Some(ns(kp)),
      )
      kf.set_values(
        Some(
          @Foundation.NSArray::from_objects(
            track.values.map(fn(v) { sample_object(track.channel, v) }),
          ),
        ),
      )
      kf.set_key_times(
        Some(
          @Foundation.NSArrayOf::from_array(
            track.times.map(fn(t) {
              @Foundation.NSNumber::number_with_double(t)
            }),
          ),
        ),
      )
      if !track.timings.is_empty() {
        kf.set_timing_functions(
          Some(
            @Foundation.NSArrayOf::from_array(
              track.timings.map(timing_function),
            ),
          ),
        )
      }
      kf.as_capropertyanimation().set_additive(additive)
      let ca = kf.as_caanimation()
      self.configure_timing(layer, ca, duration, delay, hold_forwards)
      (ca, kp, additive)
    }
  }
}

///|
fn CABackend::scavenge_expired_retires(self : CABackend) -> Unit {
  if self.retires.is_empty() || self.clock_origin is Some(_) {
    return
  }
  let now = @QuartzCore.ca_current_media_time()
  let expired : Array[(Int32, PendingRetire)] = []
  for nid, entry in self.retires {
    if now >= entry.deadline {
      expired.push((nid, entry))
    }
  }
  for pair in expired {
    let (nid, entry) = pair
    self.retires.remove(nid)
    if !entry.fired.val {
      entry.fired.val = true
      (entry.finalize)()
    }
    self.maybe_prune_active_node(nid)
  }
}

///|
/// Return the number of active additive animation keys currently tracked on
/// `(node, channel)` (used by folding tests and diagnostics).
pub fn CABackend::active_additive_count(
  self : CABackend,
  node : Int32,
  channel : @MotionLower.Channel,
) -> Int32 {
  match (self.resolve_layer)(node, channel) {
    Some(layer) =>
      self
      .live_additive_keys(node, layer, ui_channel_key_path(channel))
      .length()
    None => 0
  }
}

///|
fn CABackend::emit_change(
  self : CABackend,
  node : Int32,
  raw_change : @MotionUi.Change,
  hold_forwards : Bool,
) -> Unit {
  guard (self.resolve_layer)(node, raw_change.channel) is Some(layer) else {
    return
  }
  let kp = ui_channel_key_path(raw_change.channel)
  let existing_add = self.live_additive_keys(node, layer, kp)
  // Spike 2 invariant: fold > 2 stacked additive animations into 1 FromPresentation
  // animation reading the current presentation_layer() value.
  let effective_change : @MotionUi.Change = if raw_change.mode is Residual &&
    existing_add.length() >= 2 {
    for k in existing_add {
      layer.remove_animation_for_key(ns(k))
    }
    self.additive_keys.remove((node, kp))
    let from_pres = read_presented_sample(layer, raw_change.channel).unwrap_or(
      raw_change.from,
    )
    { ..raw_change, mode: FromPresentation, from: from_pres, }
  } else if raw_change.mode is FromPresentation && !hold_forwards {
    // When interrupting an existing animation with FromPresentation, start from
    // the live presentation value if an animation on this keyPath is already running.
    let has_running = !existing_add.is_empty() ||
      layer.animation_for_key(ns("ui.\{kp}")) is Some(_)
    if !existing_add.is_empty() {
      for k in existing_add {
        layer.remove_animation_for_key(ns(k))
      }
      self.additive_keys.remove((node, kp))
    }
    if has_running {
      match read_presented_sample(layer, raw_change.channel) {
        Some(pres) => { ..raw_change, from: pres, }
        None => raw_change
      }
    } else {
      raw_change
    }
  } else {
    raw_change
  }
  guard @MotionUi.lower_change(effective_change) is Some(lowered) else {
    return
  }
  let (ca_anim, key_path, is_additive) = self.build_ca_animation(
    layer, lowered, hold_forwards,
  )
  if is_additive {
    let seq = self.serial.val
    self.serial.val = seq + 1
    let key = "ui.add.\{key_path}.\{seq}"
    layer.add_animation(ca_anim, for_key=ns(key))
    let list = self.additive_keys.get((node, key_path)).unwrap_or([])
    list.push(key)
    self.additive_keys[(node, key_path)] = list
  } else {
    let key = if hold_forwards {
      "ui.retire.\{key_path}"
    } else {
      "ui.\{key_path}"
    }
    layer.add_animation(ca_anim, for_key=ns(key))
  }
}

///|
/// Apply one or more property transitions onto `node`.
pub fn CABackend::apply(
  self : CABackend,
  node : Int32,
  changes : ArrayView[@MotionUi.Change],
) -> Unit {
  self.scavenge_expired_retires()
  if changes.is_empty() {
    return
  }
  self.active_nodes[node] = true
  @QuartzCore.CATransaction::without_actions(fn() {
    for ch in changes {
      self.emit_change(node, ch, false)
    }
  })
}

///|
pub impl @MotionUi.Backend for CABackend with fn apply(self, node, changes) {
  self.apply(node, changes)
}

///|
/// Play `changes` as an exit transition on `node`, invoking `finalize` idempotently
/// once the compositor finishes (or returning `false` if `node` cannot be retired).
pub fn CABackend::retire(
  self : CABackend,
  node : Int32,
  changes : ArrayView[@MotionUi.Change],
  finalize : () -> Unit,
) -> Bool {
  self.scavenge_expired_retires()
  if changes.is_empty() {
    return false
  }
  let mut max_total = 0.0
  let mut any_layer = false
  for ch in changes {
    if !ch.curve.is_instant() && ch.from != ch.to {
      if (self.resolve_layer)(node, ch.channel) is Some(_) {
        any_layer = true
        max_total = max_total.max(ch.curve.total())
      }
    }
  }
  if !any_layer || !(max_total > 0.0) {
    return false
  }
  let gen = self.serial.val
  self.serial.val = gen + 1
  let fired : Ref[Bool] = { val: false, }
  let deadline = @QuartzCore.ca_current_media_time() + max_total + 0.25
  self.active_nodes[node] = true
  self.retires[node] = { gen, deadline, fired, finalize, }
  let complete_once = fn() {
    if fired.val {
      return
    }
    match self.retires.get(node) {
      Some(cur) if cur.gen == gen => {
        self.retires.remove(node)
        fired.val = true
        finalize()
        self.maybe_prune_active_node(node)
      }
      _ => ()
    }
  }
  @QuartzCore.CATransaction::begin()
  @QuartzCore.CATransaction::set_disable_actions(true)
  if self.clock_origin is None {
    @QuartzCore.CATransaction::set(complete_once)
  }
  for ch in changes {
    self.emit_change(node, ch, true)
  }
  @QuartzCore.CATransaction::commit()
  match (self.clock_origin, self.schedule_after) {
    (None, Some(after)) =>
      after(deadline - @QuartzCore.ca_current_media_time() + 0.05, fn() {
        self.scavenge_expired_retires()
      })
    _ => ()
  }
  true
}

///|
pub impl @MotionUi.Backend for CABackend with fn retire(
  self,
  node,
  changes,
  finalize,
) {
  self.retire(node, changes, finalize)
}

///|
/// Read `node`'s in-flight presentation frame `(x, y, w, h)` in parent coordinates.
pub fn CABackend::presentation_rect(
  self : CABackend,
  node : Int32,
) -> (Double, Double, Double, Double)? {
  guard (self.resolve_layer)(node, Position) is Some(layer) else { return None }
  let p = presented_layer(layer)
  let pos = p.position()
  let sz = p.bounds().size
  if self.centered_anchor {
    Some((pos.x - sz.width * 0.5, pos.y - sz.height * 0.5, sz.width, sz.height))
  } else {
    Some((pos.x, pos.y, sz.width, sz.height))
  }
}

///|
pub impl @MotionUi.Backend for CABackend with fn presentation_rect(self, node) {
  self.presentation_rect(node)
}

///|
/// Cancel all active animations and pending retire callbacks for `node`.
pub fn CABackend::cancel(self : CABackend, node : Int32) -> Unit {
  if !self.active_nodes.contains(node) && !self.retires.contains(node) {
    return
  }
  self.active_nodes.remove(node)
  // Remove any pending retire entry without re-invoking finalize (caller owns teardown).
  if self.retires.get(node) is Some(entry) {
    entry.fired.val = true
    self.retires.remove(node)
  }
  let stale : Array[(Int32, String)] = []
  for k, _ in self.additive_keys {
    if k.0 == node {
      stale.push(k)
    }
  }
  for k in stale {
    self.additive_keys.remove(k)
  }
  let seen = @set.Set([])
  for ch in [@MotionLower.Channel::Position, BackgroundColor, AffineTransform] {
    if (self.resolve_layer)(node, ch) is Some(layer) {
      let ptr_key = layer.as_object().raw_ptr().addr()
      if !seen.contains(ptr_key) {
        seen.add(ptr_key)
        layer.remove_all_animations()
      }
    }
  }
}

///|
pub impl @MotionUi.Backend for CABackend with fn cancel(self, node) {
  self.cancel(node)
}
