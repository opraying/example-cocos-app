/// - **Overlay**: raii-async — Native animation engine (`AnimValue`, `timing`, `spring`, repeated-knot safe `interpolate`, `LayoutAnimation`, and O(1) reactive `opacity`/`transform` bindings).

///|
/// Easing curve for timing animations (`@effect/ui-native/kit/Animation`).
#derive(Eq, Debug)
pub(all) enum Easing {
  Linear
  EaseIn
  EaseOut
  EaseInOut
  CubicBezier(Double, Double, Double, Double)
  /// Damped harmonic spring, normalized over its own settling time: progress
  /// `t` in `[0, 1]` maps to `t * spring_settle_ms`. A timing animation whose
  /// `duration_ms` equals `spring_settle_ms(...)` plays the spring at natural
  /// speed; any other duration plays the same shape time-compressed.
  Spring(stiffness~ : Double, damping~ : Double, mass~ : Double)
}

///|
pub impl Show for Easing with fn output(self, logger) {
  match self {
    Linear => logger.write_string("Linear")
    EaseIn => logger.write_string("EaseIn")
    EaseOut => logger.write_string("EaseOut")
    EaseInOut => logger.write_string("EaseInOut")
    CubicBezier(x1, y1, x2, y2) =>
      logger.write_string("CubicBezier(\{x1}, \{y1}, \{x2}, \{y2})")
    Spring(stiffness~, damping~, mass~) =>
      logger.write_string(
        "Spring(stiffness=\{stiffness}, damping=\{damping}, mass=\{mass})",
      )
  }
}

///|
fn normalize_spring_params(
  stiffness : Double,
  damping : Double,
  mass : Double,
) -> (Double, Double, Double) {
  let k = if stiffness > 0.0 { stiffness } else { 180.0 }
  let c = if damping > 0.0 { damping } else { 0.0 }
  let m = if mass > 0.0 { mass } else { 1.0 }
  (k, c, m)
}

///|
fn spring_motion(
  stiffness : Double,
  damping : Double,
  mass : Double,
  x0 : Double,
  v0 : Double,
  t : Double,
) -> (Double, Double) {
  let w0 = (stiffness / mass).sqrt()
  let zeta = damping / (2.0 * (stiffness * mass).sqrt())
  if (zeta - 1.0).abs() < 1.0e-9 {
    let b = v0 + w0 * x0
    let e = @math.exp(-w0 * t)
    ((x0 + b * t) * e, (b - w0 * (x0 + b * t)) * e)
  } else if zeta < 1.0 {
    let wd = w0 * (1.0 - zeta * zeta).sqrt()
    let b = (v0 + zeta * w0 * x0) / wd
    let e = @math.exp(-zeta * w0 * t)
    let (c, s) = (@math.cos(wd * t), @math.sin(wd * t))
    let x = e * (x0 * c + b * s)
    (x, -zeta * w0 * x + e * (-x0 * wd * s + b * wd * c))
  } else {
    let root = w0 * (zeta * zeta - 1.0).sqrt()
    let r1 = -zeta * w0 + root
    let r2 = -zeta * w0 - root
    let c2 = (v0 - r1 * x0) / (r2 - r1)
    let c1 = x0 - c2
    let (e1, e2) = (@math.exp(r1 * t), @math.exp(r2 * t))
    (c1 * e1 + c2 * e2, r1 * c1 * e1 + r2 * c2 * e2)
  }
}

///|
fn spring_displacement(
  stiffness : Double,
  damping : Double,
  mass : Double,
  x0 : Double,
  v0 : Double,
  t : Double,
) -> Double {
  let w0 = (stiffness / mass).sqrt()
  let zeta = damping / (2.0 * (stiffness * mass).sqrt())
  if (zeta - 1.0).abs() < 1.0e-9 {
    (x0 + (v0 + w0 * x0) * t) * @math.exp(-w0 * t)
  } else if zeta < 1.0 {
    let wd = w0 * (1.0 - zeta * zeta).sqrt()
    let b = (v0 + zeta * w0 * x0) / wd
    @math.exp(-zeta * w0 * t) * (x0 * @math.cos(wd * t) + b * @math.sin(wd * t))
  } else {
    let root = w0 * (zeta * zeta - 1.0).sqrt()
    let r1 = -zeta * w0 + root
    let r2 = -zeta * w0 - root
    let c2 = (v0 - r1 * x0) / (r2 - r1)
    let c1 = x0 - c2
    c1 * @math.exp(r1 * t) + c2 * @math.exp(r2 * t)
  }
}

///|
fn spring_progress(
  stiffness : Double,
  damping : Double,
  mass : Double,
  t : Double,
) -> Double {
  1.0 + spring_displacement(stiffness, damping, mass, -1.0, 0.0, t)
}

///|
fn spring_settle_sec(
  stiffness : Double,
  damping : Double,
  mass : Double,
  epsilon~ : Double = 1.0e-3,
) -> Double {
  let m = if mass > 0.0 { mass } else { 1.0 }
  let w0 = (stiffness / m).sqrt()
  let zeta = damping / (2.0 * (stiffness * m).sqrt())
  if !(zeta > 0.0) || !(w0 > 0.0) {
    return 4.0
  }
  let (amp, decay) = if zeta < 1.0 {
    ((1.0 / (1.0 - zeta * zeta).sqrt()).min(10.0), zeta * w0)
  } else {
    let s = (zeta * zeta - 1.0).sqrt()
    let a = if s < 0.05 { 10.0 } else { (zeta + s) / (2.0 * s) }
    (a.min(10.0), w0 * (zeta - s))
  }
  (@math.ln(amp / epsilon) / decay).max(0.05).min(4.0)
}

///|
#inline
fn cubic_bezier(a : Double, b : Double, t : Double) -> Double {
  let s = 1.0 - t
  3.0 * a * s * s * t + 3.0 * b * s * t * t + t * t * t
}

///|
#inline
fn cubic_bezier_deriv(a : Double, b : Double, t : Double) -> Double {
  let s = 1.0 - t
  3.0 * a * s * s + 6.0 * (b - a) * s * t + 3.0 * (1.0 - b) * t * t
}

///|
fn cubic_solve_x(x1 : Double, x2 : Double, p : Double) -> Double {
  if p <= 0.0 {
    return 0.0
  }
  if p >= 1.0 {
    return 1.0
  }
  let mut low = 0.0
  let mut high = 1.0
  let mut t = p
  for _ in 0..<6 {
    let x = cubic_bezier(x1, x2, t)
    let err = x - p
    if err.abs() <= 1.0e-12 {
      return t
    }
    if err < 0.0 {
      low = t
    } else {
      high = t
    }
    let d = cubic_bezier_deriv(x1, x2, t)
    if d.abs() < 1.0e-6 {
      t = (low + high) * 0.5
    } else {
      let next = t - err / d
      if next > low && next < high {
        t = next
      } else {
        t = (low + high) * 0.5
      }
    }
  }
  for _ in 0..<34 {
    if high - low <= 1.0e-12 {
      break
    }
    let x = cubic_bezier(x1, x2, t)
    let err = x - p
    if err.abs() <= 1.0e-12 {
      return t
    }
    if err < 0.0 {
      low = t
    } else {
      high = t
    }
    t = (low + high) * 0.5
  }
  t
}

///|
fn eval_cubic_bezier(
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  p : Double,
) -> Double {
  if p <= 0.0 {
    0.0
  } else if p >= 1.0 {
    1.0
  } else {
    cubic_bezier(y1, y2, cubic_solve_x(x1, x2, p))
  }
}

///|
/// Evaluate `self` at normalized progress `t` in `[0.0, 1.0]`.
pub fn Easing::eval(self : Easing, t : Double) -> Double {
  let clamped = if t <= 0.0 { 0.0 } else if t >= 1.0 { 1.0 } else { t }
  match self {
    Linear => clamped
    EaseIn => clamped * clamped * clamped
    EaseOut => {
      let inv = 1.0 - clamped
      1.0 - inv * inv * inv
    }
    EaseInOut =>
      if clamped < 0.5 {
        4.0 * clamped * clamped * clamped
      } else {
        let inv = 2.0 - 2.0 * clamped
        1.0 - inv * inv * inv * 0.5
      }
    CubicBezier(x1, y1, x2, y2) => eval_cubic_bezier(x1, y1, x2, y2, clamped)
    Spring(stiffness~, damping~, mass~) =>
      if clamped >= 1.0 {
        1.0
      } else if clamped <= 0.0 {
        0.0
      } else {
        let (k, c, m) = normalize_spring_params(stiffness, damping, mass)
        spring_progress(k, c, m, clamped * spring_settle_sec(k, c, m))
      }
  }
}

///|
/// Milliseconds until a spring's envelope decays to 1/1000 of its travel
/// (clamped to `[50, 4000]`): the natural duration of `Easing::Spring`.
pub fn spring_settle_ms(
  stiffness~ : Double,
  damping~ : Double,
  mass~ : Double = 1.0,
) -> Double {
  let (k, c, m) = normalize_spring_params(stiffness, damping, mass)
  spring_settle_sec(k, c, m) * 1000.0
}

///|
/// Out-of-range behavior for `interpolate`.
#derive(Eq, Debug)
pub(all) enum Extrapolate {
  Extend
  Clamp
  Identity
}

///|
pub impl Show for Extrapolate with fn output(self, logger) {
  logger.write_string(
    match self {
      Extend => "Extend"
      Clamp => "Clamp"
      Identity => "Identity"
    },
  )
}

///|
/// Piecewise-linear interpolation mapping `value` across `input_range` -> `output_range`.
/// Safe for repeated input knots (step discontinuities) without dividing by zero or producing `NaN`.
pub fn interpolate(
  value : Double,
  input_range : ArrayView[Double],
  output_range : ArrayView[Double],
  extrapolate~ : Extrapolate = Extend,
) -> Double {
  let n = input_range.length().min(output_range.length())
  if n == 0 {
    return value
  }
  if n == 1 {
    return match extrapolate {
      Identity => value
      Clamp | Extend => output_range[0]
    }
  }
  let first_x = input_range[0]
  let last_x = input_range[n - 1]
  if value < first_x {
    match extrapolate {
      Clamp => return output_range[0]
      Identity => return value
      Extend => {
        for i in 0..<(n - 1) {
          let dx = input_range[i + 1] - input_range[i]
          if dx != 0.0 {
            let slope = (output_range[i + 1] - output_range[i]) / dx
            return output_range[0] + (value - first_x) * slope
          }
        }
        return output_range[0]
      }
    }
  }
  if value > last_x {
    match extrapolate {
      Clamp => return output_range[n - 1]
      Identity => return value
      Extend => {
        let mut i = n - 2
        while i >= 0 {
          let dx = input_range[i + 1] - input_range[i]
          if dx != 0.0 {
            let slope = (output_range[i + 1] - output_range[i]) / dx
            return output_range[n - 1] + (value - last_x) * slope
          }
          i -= 1
        }
        return output_range[n - 1]
      }
    }
  }
  // Inside [first_x, last_x]: handle repeated knots cleanly without division by zero.
  let mut matched_knot : Int32? = Option::None
  for i in 0..<(n - 1) {
    let x0 = input_range[i]
    let x1 = input_range[i + 1]
    if x0 == x1 {
      if value == x0 {
        matched_knot = Some(i + 1)
      }
      continue
    }
    if value >= x0 && value <= x1 {
      if value == x1 {
        let mut k = i + 1
        while k + 1 < n && input_range[k + 1] == x1 {
          k += 1
        }
        return output_range[k]
      }
      match matched_knot {
        Some(idx) if value == x0 => return output_range[idx]
        _ => ()
      }
      let ratio = (value - x0) / (x1 - x0)
      return output_range[i] + ratio * (output_range[i + 1] - output_range[i])
    }
  }
  match matched_knot {
    Some(idx) => output_range[idx]
    Option::None => output_range[n - 1]
  }
}

///|
/// How an `AnimValue` transitions to a new target value.
#derive(Eq, Debug)
pub(all) enum AnimTransition {
  Immediate
  Timing(duration_ms~ : Double, easing~ : Easing, delay_ms~ : Double)
  Spring(
    stiffness~ : Double,
    damping~ : Double,
    mass~ : Double,
    velocity~ : Double,
  )
}

///|
pub impl Show for AnimTransition with fn output(self, logger) {
  match self {
    Immediate => logger.write_string("Immediate")
    Timing(duration_ms~, easing~, delay_ms~) =>
      logger.write_string(
        "Timing(duration_ms=\{duration_ms}, easing=\{easing}, delay_ms=\{delay_ms})",
      )
    Spring(stiffness~, damping~, mass~, velocity~) =>
      logger.write_string(
        "Spring(stiffness=\{stiffness}, damping=\{damping}, mass=\{mass}, velocity=\{velocity})",
      )
  }
}

///|
/// Construct an immediate (zero-duration) animation transition.
pub fn anim_immediate() -> AnimTransition {
  Immediate
}

///|
/// Construct a timing animation transition (`duration_ms=300.0`, `easing=EaseInOut`, `delay_ms=0.0`).
pub fn anim_timing(
  duration_ms~ : Double = 300.0,
  easing~ : Easing = EaseInOut,
  delay_ms~ : Double = 0.0,
) -> AnimTransition {
  Timing(duration_ms~, easing~, delay_ms~)
}

///|
/// Construct a damped harmonic spring transition (`stiffness=180.0`, `damping=22.0`, `mass=1.0`).
pub fn anim_spring(
  stiffness~ : Double = 180.0,
  damping~ : Double = 22.0,
  mass~ : Double = 1.0,
  velocity~ : Double = 0.0,
) -> AnimTransition {
  Spring(stiffness~, damping~, mass~, velocity~)
}

///|
/// Compute normalized spring velocity (`1/s`) from a gesture pointer velocity (`pts/sec`)
/// and travel distance (`pts`) for seamless gesture-to-spring velocity handoff.
pub fn spring_velocity_for_delta(
  velocity_pts_per_sec : Double,
  delta_pts : Double,
) -> Double {
  if delta_pts.abs() < 1.0e-3 {
    0.0
  } else {
    let norm = velocity_pts_per_sec / delta_pts
    if norm > 50.0 {
      50.0
    } else if norm < -50.0 {
      -50.0
    } else {
      norm
    }
  }
}

///|
/// Construct a damped harmonic spring transition inheriting a gesture's release velocity (`pts/sec`)
/// normalized by the remaining travel `delta_pts`.
pub fn anim_spring_with_velocity(
  stiffness~ : Double = 180.0,
  damping~ : Double = 22.0,
  mass~ : Double = 1.0,
  velocity_pts~ : Double = 0.0,
  delta_pts~ : Double = 0.0,
) -> AnimTransition {
  anim_spring(
    stiffness~,
    damping~,
    mass~,
    velocity=spring_velocity_for_delta(velocity_pts, delta_pts),
  )
}

///|
priv enum ActiveAnim {
  Idle
  TimingRun(
    from~ : Double,
    to~ : Double,
    elapsed_ms~ : Double,
    duration_ms~ : Double,
    delay_ms~ : Double,
    easing~ : Easing,
  )
  SpringRun(
    to~ : Double,
    stiffness~ : Double,
    damping~ : Double,
    mass~ : Double,
  )
}

///|
/// Per-session animation registry isolating active `AnimValue` instances,
/// wakeups, and batched frame stepping across independent `UiHostSession`s.
///
/// Used solely for reactive scalar `AnimValue` bindings (`bind_opacity`, etc.).
/// Layout, visual, presence, and matched-geometry transitions delegate through
/// `HostMotionOps` (`opraying/motion`) with 0 main-thread stepping when attached.
pub struct AnimRegistry {
  priv id : Int32
  priv active : Map[Int32, AnimValue]
  priv wakeup_listeners : Map[Int32, () -> Unit]
  priv mut disposed : Bool
}

///|
let next_registry_id_ref : Ref[Int32] = Ref(1)

///|
let next_anim_id_ref : Ref[Int32] = Ref(1)

///|
let global_anim_registry : AnimRegistry = {
  id: 0,
  active: Map([]),
  wakeup_listeners: Map([]),
  disposed: false,
}

///|
let active_registry_stack : Array[AnimRegistry] = []

///|
/// Create a new isolated per-session `AnimRegistry`.
pub fn AnimRegistry::new() -> AnimRegistry {
  let id = next_registry_id_ref.val
  next_registry_id_ref.val += 1
  { id, active: Map([]), wakeup_listeners: Map([]), disposed: false, }
}

///|
/// Return the unique numeric ID of this registry.
pub fn AnimRegistry::id(self : AnimRegistry) -> Int32 {
  self.id
}

///|
fn AnimRegistry::notify_wakeup(self : AnimRegistry) -> Unit {
  if self.disposed || self.wakeup_listeners.is_empty() {
    return
  }
  let snap : Array[() -> Unit] = []
  for _, cb in self.wakeup_listeners {
    snap.push(cb)
  }
  for cb in snap {
    cb()
  }
}

///|
/// Register a wakeup callback invoked whenever an `AnimValue` in `self` starts running.
/// Returns an unsubscribe closure.
pub fn AnimRegistry::on_wakeup(
  self : AnimRegistry,
  cb : () -> Unit,
) -> () -> Unit {
  let id = next_anim_id_ref.val
  next_anim_id_ref.val += 1
  self.wakeup_listeners[id] = cb
  () => self.wakeup_listeners.remove(id)
}

///|
/// Whether any `AnimValue` attached to `self` is currently animating.
pub fn AnimRegistry::has_active(self : AnimRegistry) -> Bool {
  !self.disposed && !self.active.is_empty()
}

///|
/// Number of currently running `AnimValue`s tracked by `self`.
pub fn AnimRegistry::active_count(self : AnimRegistry) -> Int32 {
  if self.disposed {
    0
  } else {
    self.active.length()
  }
}

///|
/// Attach `av` to this registry so its running state and frame steps are owned by `self`.
pub fn AnimRegistry::attach(self : AnimRegistry, av : AnimValue) -> Unit {
  av.bind_registry(self)
}

///|
/// Detach `av` from this registry.
pub fn AnimRegistry::detach(self : AnimRegistry, av : AnimValue) -> Unit {
  av.unbind_registry(self)
}

///|
/// Clear active animations and wakeup listeners on `self` (used on session dispose).
pub fn AnimRegistry::clear(self : AnimRegistry) -> Unit {
  self.active.clear()
  self.wakeup_listeners.clear()
}

///|
/// Mark `self` disposed and release all active animations and listeners.
pub fn AnimRegistry::dispose(self : AnimRegistry) -> Unit {
  self.disposed = true
  self.active.clear()
  self.wakeup_listeners.clear()
  let mut i = active_registry_stack.length() - 1
  while i >= 0 {
    if active_registry_stack[i].id == self.id {
      ignore(active_registry_stack.remove(i))
    }
    i -= 1
  }
}

///|
/// Push `reg` as the ambient active `AnimRegistry` so any `AnimValue::get()`
/// evaluated inside the dynamic scope automatically binds to `reg`.
pub fn push_active_anim_registry(reg : AnimRegistry) -> Unit {
  active_registry_stack.push(reg)
}

///|
/// Pop the most recently pushed ambient `AnimRegistry`.
pub fn pop_active_anim_registry() -> Unit {
  ignore(active_registry_stack.pop())
}

///|
/// Remove the most recent matching `reg` entry from the ambient `AnimRegistry`
/// stack, preserving other sessions' active scopes under interleaved
/// `begin_batch` / `end_batch` / `dispose` orderings.
pub fn remove_active_anim_registry(reg : AnimRegistry) -> Unit {
  let mut i = active_registry_stack.length() - 1
  while i >= 0 {
    if active_registry_stack[i].id == reg.id {
      ignore(active_registry_stack.remove(i))
      return
    }
    i -= 1
  }
}

///|
/// Run `body` with `reg` installed as the ambient active `AnimRegistry`.
pub fn[R] with_anim_registry(reg : AnimRegistry, body : () -> R) -> R {
  push_active_anim_registry(reg)
  defer remove_active_anim_registry(reg)
  body()
}

///|
fn step_anim_snapshot_batched(snap : Array[AnimValue], dt_ms : Double) -> Unit {
  if snap.is_empty() {
    return
  }
  if snap.length() == 1 {
    let av = snap[0]
    av.graph.batch(fn() { ignore(av.step(dt_ms)) })
    return
  }
  // Collect distinct Reactive graphs so all signal updates in each graph flush
  // together inside a single `@Reactive.Graph::batch` transaction.
  let first_graph = snap[0].graph
  let mut same_graph = true
  for i in 1..<snap.length() {
    if !physical_equal(snap[i].graph, first_graph) {
      same_graph = false
      break
    }
  }
  if same_graph {
    first_graph.batch(fn() {
      for av in snap {
        ignore(av.step(dt_ms))
      }
    })
  } else {
    let graphs : Array[@Reactive.Graph] = [first_graph]
    for i in 1..<snap.length() {
      let g = snap[i].graph
      let mut found = false
      for existing in graphs {
        if physical_equal(existing, g) {
          found = true
          break
        }
      }
      if !found {
        graphs.push(g)
      }
    }
    fn run_nested(idx : Int32) -> Unit {
      if idx >= graphs.length() {
        for av in snap {
          ignore(av.step(dt_ms))
        }
      } else {
        graphs[idx].batch(fn() { run_nested(idx + 1) })
      }
    }
    run_nested(0)
  }
}

///|
/// Advance all active `AnimValue`s registered in `self` by `dt_ms` milliseconds
/// inside a single `@Reactive.Graph::batch` per graph. Returns `true` if any remain running.
pub fn AnimRegistry::advance_ms(self : AnimRegistry, dt_ms : Double) -> Bool {
  if self.disposed || self.active.is_empty() {
    return false
  }
  let snap : Array[AnimValue] = Array(capacity=self.active.length())
  for _, av in self.active {
    snap.push(av)
  }
  step_anim_snapshot_batched(snap, dt_ms)
  !self.disposed && !self.active.is_empty()
}

///|
/// Reactive animated scalar value (`@effect/ui-native/kit/Animation`).
/// Reading `get()` inside a reactive prop binding updates native widgets in O(1) without VDOM re-renders.
pub struct AnimValue {
  priv id : Int32
  priv graph : @Reactive.Graph
  priv signal : @Reactive.Signal[Double]
  priv registries : Array[AnimRegistry]
  priv mut current : Double
  priv mut target_val : Double
  priv mut vel : Double
  priv mut state : ActiveAnim
  priv mut on_complete : (() -> Unit)?
}

///|
fn AnimValue::prune_disposed_registries(self : AnimValue) -> Unit {
  let mut has_disposed = false
  for reg in self.registries {
    if reg.disposed {
      has_disposed = true
      break
    }
  }
  if has_disposed {
    let kept : Array[AnimRegistry] = []
    for reg in self.registries {
      if !reg.disposed {
        kept.push(reg)
      }
    }
    self.registries.clear()
    for reg in kept {
      self.registries.push(reg)
    }
  }
}

///|
fn AnimValue::register_active(self : AnimValue) -> Unit {
  self.prune_disposed_registries()
  if self.registries.is_empty() {
    global_anim_registry.active[self.id] = self
    global_anim_registry.notify_wakeup()
  } else {
    global_anim_registry.active.remove(self.id)
    for reg in self.registries {
      if !reg.disposed {
        reg.active[self.id] = self
        reg.notify_wakeup()
      }
    }
  }
}

///|
fn AnimValue::unregister_active(self : AnimValue) -> Unit {
  global_anim_registry.active.remove(self.id)
  for reg in self.registries {
    reg.active.remove(self.id)
  }
}

///|
/// Bind this `AnimValue` to a per-session `AnimRegistry` so it no longer uses
/// the process-global fallback registry.
pub fn AnimValue::bind_registry(self : AnimValue, reg : AnimRegistry) -> Unit {
  if reg.disposed {
    return
  }
  self.prune_disposed_registries()
  for existing in self.registries {
    if existing.id == reg.id {
      return
    }
  }
  self.registries.push(reg)
  if self.is_running() {
    global_anim_registry.active.remove(self.id)
    reg.active[self.id] = self
    reg.notify_wakeup()
  }
}

///|
/// Unbind this `AnimValue` from `reg`.
pub fn AnimValue::unbind_registry(self : AnimValue, reg : AnimRegistry) -> Unit {
  reg.active.remove(self.id)
  let kept : Array[AnimRegistry] = []
  for existing in self.registries {
    if existing.id != reg.id && !existing.disposed {
      kept.push(existing)
    }
  }
  self.registries.clear()
  for existing in kept {
    self.registries.push(existing)
  }
}

///|
/// Register a callback invoked whenever a global/unbound `AnimValue` starts running.
/// Returns an unsubscribe closure.
pub fn on_animation_wakeup(cb : () -> Unit) -> () -> Unit {
  global_anim_registry.on_wakeup(cb)
}

///|
/// Whether any registered global/unbound `AnimValue` is currently animating.
pub fn has_active_animations() -> Bool {
  global_anim_registry.has_active()
}

///|
/// Advance all active global/unbound `AnimValue`s by `dt_ms` milliseconds.
/// Returns `true` if any remain running.
pub fn advance_animations_ms(dt_ms : Double) -> Bool {
  global_anim_registry.advance_ms(dt_ms)
}

///|
/// Create a new `AnimValue` initialized at `initial`, optionally bound to a per-session `registry`.
pub fn AnimValue::new(
  initial : Double,
  graph? : @Reactive.Graph,
  registry? : AnimRegistry,
) -> AnimValue {
  let g = graph.unwrap_or(@Reactive.Graph::default_graph())
  let id = next_anim_id_ref.val
  next_anim_id_ref.val += 1
  let registries : Array[AnimRegistry] = match registry {
    Some(reg) if !reg.disposed => [reg]
    _ => []
  }
  {
    id,
    graph: g,
    signal: g.signal(initial),
    registries,
    current: initial,
    target_val: initial,
    vel: 0.0,
    state: Idle,
    on_complete: Option::None,
  }
}

///|
/// Read the current value with reactive dependency tracking.
/// When evaluated inside a `UiHostSession` batch/mount scope, automatically binds
/// this `AnimValue` to that session's `AnimRegistry`.
pub fn AnimValue::get(self : AnimValue) -> Double {
  let stack_len = active_registry_stack.length()
  if stack_len > 0 {
    self.bind_registry(active_registry_stack[stack_len - 1])
  }
  self.signal.get()
}

///|
/// Read the current value without tracking a reactive dependency.
pub fn AnimValue::peek(self : AnimValue) -> Double {
  self.current
}

///|
/// Read the current target value.
pub fn AnimValue::target(self : AnimValue) -> Double {
  self.target_val
}

///|
/// Read the current spring velocity (units per second).
pub fn AnimValue::velocity(self : AnimValue) -> Double {
  self.vel
}

///|
/// Return `true` while an active timing or spring animation is in flight.
pub fn AnimValue::is_running(self : AnimValue) -> Bool {
  match self.state {
    Idle => false
    _ => true
  }
}

///|
fn AnimValue::write_value(self : AnimValue, next : Double) -> Unit {
  self.current = next
  ignore(self.signal.try_set(next))
}

///|
/// Jump immediately to `value`, stopping any running animation.
pub fn AnimValue::set(self : AnimValue, value : Double) -> Unit {
  self.state = Idle
  self.target_val = value
  self.vel = 0.0
  self.on_complete = Option::None
  self.unregister_active()
  self.write_value(value)
}

///|
/// Stop any active animation at its current value without jumping to target.
pub fn AnimValue::stop(self : AnimValue) -> Unit {
  self.state = Idle
  self.target_val = self.current
  self.vel = 0.0
  self.on_complete = Option::None
  self.unregister_active()
}

///|
/// Animate this value toward `to` using `transition`.
pub fn AnimValue::animate(
  self : AnimValue,
  to : Double,
  transition : AnimTransition,
  on_complete? : () -> Unit,
) -> Unit {
  self.target_val = to
  match transition {
    Immediate => {
      self.state = Idle
      self.vel = 0.0
      self.on_complete = Option::None
      self.unregister_active()
      self.write_value(to)
      match on_complete {
        Some(f) => f()
        Option::None => ()
      }
    }
    Timing(duration_ms~, easing~, delay_ms~) =>
      if duration_ms <= 0.0 && delay_ms <= 0.0 {
        self.animate(to, Immediate, on_complete?)
      } else {
        self.vel = 0.0
        self.on_complete = on_complete
        self.state = TimingRun(
          from=self.current,
          to~,
          elapsed_ms=0.0,
          duration_ms=duration_ms.max(0.0),
          delay_ms=delay_ms.max(0.0),
          easing~,
        )
        self.register_active()
      }
    Spring(stiffness~, damping~, mass~, velocity~) => {
      let eff_mass = if mass <= 0.0 { 1.0 } else { mass }
      let eff_stiffness = if stiffness <= 0.0 { 180.0 } else { stiffness }
      let eff_damping = if damping < 0.0 { 0.0 } else { damping }
      if velocity != 0.0 {
        self.vel = velocity
      }
      self.on_complete = on_complete
      self.state = SpringRun(
        to~,
        stiffness=eff_stiffness,
        damping=eff_damping,
        mass=eff_mass,
      )
      self.register_active()
    }
  }
}

///|
/// Convenience method to start a timing animation to `to`.
pub fn AnimValue::timing(
  self : AnimValue,
  to : Double,
  duration_ms~ : Double = 300.0,
  easing~ : Easing = EaseInOut,
  delay_ms~ : Double = 0.0,
  on_complete? : () -> Unit,
) -> Unit {
  self.animate(to, Timing(duration_ms~, easing~, delay_ms~), on_complete?)
}

///|
/// Convenience method to start a spring animation to `to`.
pub fn AnimValue::spring(
  self : AnimValue,
  to : Double,
  stiffness~ : Double = 180.0,
  damping~ : Double = 22.0,
  mass~ : Double = 1.0,
  velocity~ : Double = 0.0,
  on_complete? : () -> Unit,
) -> Unit {
  self.animate(to, Spring(stiffness~, damping~, mass~, velocity~), on_complete?)
}

///|
/// Advance this animation by `dt_ms` milliseconds. Returns `true` while still running.
pub fn AnimValue::step(self : AnimValue, dt_ms : Double) -> Bool {
  if dt_ms <= 0.0 {
    return self.is_running()
  }
  match self.state {
    Idle => false
    TimingRun(from~, to~, elapsed_ms~, duration_ms~, delay_ms~, easing~) => {
      let next_elapsed = elapsed_ms + dt_ms
      if next_elapsed < delay_ms {
        self.state = TimingRun(
          from~,
          to~,
          elapsed_ms=next_elapsed,
          duration_ms~,
          delay_ms~,
          easing~,
        )
        return true
      }
      let active_t = next_elapsed - delay_ms
      if duration_ms <= 0.0 || active_t >= duration_ms {
        self.state = Idle
        self.vel = 0.0
        self.unregister_active()
        self.write_value(to)
        let cb = self.on_complete
        self.on_complete = Option::None
        match cb {
          Some(f) => f()
          Option::None => ()
        }
        return false
      }
      let eased = easing.eval(active_t / duration_ms)
      let next_val = from + (to - from) * eased
      self.state = TimingRun(
        from~,
        to~,
        elapsed_ms=next_elapsed,
        duration_ms~,
        delay_ms~,
        easing~,
      )
      self.write_value(next_val)
      true
    }
    SpringRun(to~, stiffness~, damping~, mass~) => {
      // Exact closed-form harmonic oscillator step (identical to MotionCore::Spring).
      let (next_dx, next_v) = spring_motion(
        stiffness,
        damping,
        mass,
        self.current - to,
        self.vel,
        dt_ms / 1000.0,
      )
      let x = to + next_dx
      if next_dx.abs() < 0.001 && next_v.abs() < 0.001 {
        self.state = Idle
        self.vel = 0.0
        self.unregister_active()
        self.write_value(to)
        let cb = self.on_complete
        self.on_complete = Option::None
        match cb {
          Some(f) => f()
          Option::None => ()
        }
        return false
      }
      self.vel = next_v
      self.write_value(x)
      true
    }
  }
}

///|
/// Return a reactive interpolated getter derived from `self`.
pub fn AnimValue::interpolate(
  self : AnimValue,
  input_range : ArrayView[Double],
  output_range : ArrayView[Double],
  extrapolate~ : Extrapolate = Extend,
) -> () -> Double {
  let inputs : Array[Double] = Array(capacity=input_range.length())
  for v in input_range {
    inputs.push(v)
  }
  let outputs : Array[Double] = Array(capacity=output_range.length())
  for v in output_range {
    outputs.push(v)
  }
  fn() { interpolate(self.get(), inputs, outputs, extrapolate~) }
}

///|
/// Configuration for `LayoutAnimation` (`@effect/ui-native/kit/LayoutAnimation`)
/// smoothly interpolating `@Taffy.LayoutTree` frames on the next layout pass.
#derive(Eq, Debug)
pub(all) struct LayoutAnimationConfig {
  duration_ms : Double
  easing : Easing
  animate_opacity : Bool
}

///|
pub impl Show for LayoutAnimationConfig with fn output(self, logger) {
  logger.write_string(
    "LayoutAnimationConfig(duration_ms=\{self.duration_ms}, easing=\{self.easing}, animate_opacity=\{self.animate_opacity})",
  )
}

///|
/// Preset easing layout animation (`300ms` cubic `EaseInOut`).
pub fn LayoutAnimationConfig::ease_in_ease_out(
  duration_ms~ : Double = 300.0,
) -> LayoutAnimationConfig {
  { duration_ms, easing: EaseInOut, animate_opacity: true, }
}

///|
/// Preset linear layout animation (`500ms` `Linear`).
pub fn LayoutAnimationConfig::linear(
  duration_ms~ : Double = 500.0,
) -> LayoutAnimationConfig {
  { duration_ms, easing: Linear, animate_opacity: true, }
}

///|
/// Preset spring layout animation: a real damped spring (closed form), by
/// default lightly under-damped (damping ratio 0.85, settles in ~425 ms).
/// Without `duration_ms` it plays at natural speed; with it the same spring
/// shape is time-compressed into that duration.
pub fn LayoutAnimationConfig::spring(
  stiffness~ : Double = 438.65,
  damping~ : Double = 35.6,
  mass~ : Double = 1.0,
  duration_ms? : Double,
) -> LayoutAnimationConfig {
  {
    duration_ms: duration_ms.unwrap_or(
      spring_settle_ms(stiffness~, damping~, mass~),
    ),
    easing: Spring(stiffness~, damping~, mass~),
    animate_opacity: true,
  }
}

///|
/// Encode `LayoutAnimationConfig` into a wire string for host effects.
pub fn LayoutAnimationConfig::encode(self : LayoutAnimationConfig) -> String {
  let curve = match self.easing {
    Linear => "linear"
    EaseIn => "ease_in"
    EaseOut => "ease_out"
    EaseInOut => "ease_in_out"
    CubicBezier(x1, y1, x2, y2) => "bezier:\{x1}:\{y1}:\{x2}:\{y2}"
    Spring(stiffness~, damping~, mass~) =>
      "spring:\{stiffness}:\{damping}:\{mass}"
  }
  let op = if self.animate_opacity { "1" } else { "0" }
  "\{self.duration_ms};\{curve};\{op}"
}

///|
/// Decode `LayoutAnimationConfig` from its wire string representation.
pub fn LayoutAnimationConfig::decode(raw : String) -> LayoutAnimationConfig? {
  let parts : Array[StringView] = []
  for part in raw.split(";") {
    parts.push(part)
  }
  if parts.length() != 3 {
    return Option::None
  }
  let duration_ms = match parse_double_wire(parts[0]) {
    Some(v) if v >= 0.0 => v
    _ => return Option::None
  }
  let curve_raw = parts[1].to_owned()
  let easing : Easing = if curve_raw == "linear" {
    Linear
  } else if curve_raw == "ease_in" {
    EaseIn
  } else if curve_raw == "ease_out" {
    EaseOut
  } else if curve_raw == "ease_in_out" {
    EaseInOut
  } else if curve_raw.has_prefix("bezier:") {
    let bparts : Array[StringView] = []
    for bp in curve_raw.split(":") {
      bparts.push(bp)
    }
    match bparts {
      [_, sx1, sy1, sx2, sy2] =>
        match
          (
            parse_double_wire(sx1),
            parse_double_wire(sy1),
            parse_double_wire(sx2),
            parse_double_wire(sy2),
          ) {
          (Some(x1), Some(y1), Some(x2), Some(y2)) =>
            CubicBezier(x1, y1, x2, y2)
          _ => EaseInOut
        }
      _ => EaseInOut
    }
  } else if curve_raw.has_prefix("spring:") {
    let sparts : Array[StringView] = []
    for sp in curve_raw.split(":") {
      sparts.push(sp)
    }
    match sparts {
      [_, sk, sc, sm] =>
        match
          (parse_double_wire(sk), parse_double_wire(sc), parse_double_wire(sm)) {
          (Some(stiffness), Some(damping), Some(mass)) =>
            Spring(stiffness~, damping~, mass~)
          _ => EaseInOut
        }
      _ => EaseInOut
    }
  } else {
    EaseInOut
  }
  let animate_opacity = parts[2] == "1"
  Some({ duration_ms, easing, animate_opacity, })
}

///|
/// Encode `Easing` into a wire token string.
pub fn Easing::encode(self : Easing) -> String {
  match self {
    Linear => "linear"
    EaseIn => "ease_in"
    EaseOut => "ease_out"
    EaseInOut => "ease_in_out"
    CubicBezier(x1, y1, x2, y2) => "bezier:\{x1}:\{y1}:\{x2}:\{y2}"
    Spring(stiffness~, damping~, mass~) =>
      "spring:\{stiffness}:\{damping}:\{mass}"
  }
}

///|
/// Decode `Easing` from a wire token string.
pub fn Easing::decode(raw : String) -> Easing? {
  if raw == "linear" {
    Some(Linear)
  } else if raw == "ease_in" {
    Some(EaseIn)
  } else if raw == "ease_out" {
    Some(EaseOut)
  } else if raw == "ease_in_out" {
    Some(EaseInOut)
  } else if raw.has_prefix("bezier:") {
    let bparts : Array[StringView] = []
    for bp in raw.split(":") {
      bparts.push(bp)
    }
    match bparts {
      [_, sx1, sy1, sx2, sy2] =>
        match
          (
            parse_double_wire(sx1),
            parse_double_wire(sy1),
            parse_double_wire(sx2),
            parse_double_wire(sy2),
          ) {
          (Some(x1), Some(y1), Some(x2), Some(y2)) =>
            Some(CubicBezier(x1, y1, x2, y2))
          _ => Option::None
        }
      _ => Option::None
    }
  } else if raw.has_prefix("spring:") {
    let sparts : Array[StringView] = []
    for sp in raw.split(":") {
      sparts.push(sp)
    }
    match sparts {
      [_, sk, sc, sm] =>
        match
          (parse_double_wire(sk), parse_double_wire(sc), parse_double_wire(sm)) {
          (Some(stiffness), Some(damping), Some(mass)) =>
            Some(Spring(stiffness~, damping~, mass~))
          _ => Option::None
        }
      _ => Option::None
    }
  } else {
    Option::None
  }
}

///|
/// Encode `AnimTransition` into a wire string for props and host effects.
pub fn AnimTransition::encode(self : AnimTransition) -> String {
  match self {
    Immediate => "immediate"
    Timing(duration_ms~, easing~, delay_ms~) =>
      "timing;\{duration_ms};\{easing.encode()};\{delay_ms}"
    Spring(stiffness~, damping~, mass~, velocity~) =>
      "spring;\{stiffness};\{damping};\{mass};\{velocity}"
  }
}

///|
/// Decode `AnimTransition` from its wire string representation.
pub fn AnimTransition::decode(raw : String) -> AnimTransition? {
  if raw == "immediate" {
    return Some(Immediate)
  }
  let parts : Array[StringView] = []
  for p in raw.split(";") {
    parts.push(p)
  }
  match parts {
    [kind, sdur, sease, sdelay] if kind == "timing" =>
      match
        (
          parse_double_wire(sdur),
          Easing::decode(sease.to_owned()),
          parse_double_wire(sdelay),
        ) {
        (Some(duration_ms), Some(easing), Some(delay_ms)) =>
          Some(Timing(duration_ms~, easing~, delay_ms~))
        _ => Option::None
      }
    [kind, sk, sc, sm, sv] if kind == "spring" =>
      match
        (
          parse_double_wire(sk),
          parse_double_wire(sc),
          parse_double_wire(sm),
          parse_double_wire(sv),
        ) {
        (Some(stiffness), Some(damping), Some(mass), Some(velocity)) =>
          Some(Spring(stiffness~, damping~, mass~, velocity~))
        _ => Option::None
      }
    _ => Option::None
  }
}

///|
/// Convert `LayoutAnimationConfig` into an `AnimTransition`.
pub fn LayoutAnimationConfig::to_transition(
  self : LayoutAnimationConfig,
) -> AnimTransition {
  if self.duration_ms <= 0.0 {
    Immediate
  } else {
    Timing(duration_ms=self.duration_ms, easing=self.easing, delay_ms=0.0)
  }
}

///|
/// Convert `AnimTransition` into a `LayoutAnimationConfig` for fallback steppers.
pub fn AnimTransition::to_layout_config(
  self : AnimTransition,
) -> LayoutAnimationConfig? {
  match self {
    Immediate => Option::None
    Timing(duration_ms~, easing~, ..) =>
      if duration_ms <= 0.0 {
        Option::None
      } else {
        Some({ duration_ms, easing, animate_opacity: true, })
      }
    Spring(stiffness~, damping~, mass~, ..) =>
      Some(LayoutAnimationConfig::spring(stiffness~, damping~, mass~))
  }
}

///|
let pending_transaction_anim : Ref[AnimTransition?] = { val: Option::None, }

///|
/// Arm `transition` for the next committed update (covering both layout frames
/// and visual properties unless overridden by a node's own transition).
pub fn[R] with_animation(transition : AnimTransition, body : () -> R) -> R {
  pending_transaction_anim.val = Some(transition)
  body()
}

///|
/// Take and clear any pending transaction-level animation armed via `with_animation`.
pub fn take_pending_animation() -> AnimTransition? {
  let cur = pending_transaction_anim.val
  pending_transaction_anim.val = Option::None
  cur
}

///|
/// Enter/exit effect preset for `presence_transition`.
#derive(Eq, Debug)
pub(all) enum PresenceEffect {
  None
  Fade
  Grow(scale~ : Double)
  Pop(scale~ : Double)
  Slide(dx~ : Double, dy~ : Double)
}

///|
pub impl Show for PresenceEffect with fn output(self, logger) {
  match self {
    None => logger.write_string("None")
    Fade => logger.write_string("Fade")
    Grow(scale~) => logger.write_string("Grow(scale=\{scale})")
    Pop(scale~) => logger.write_string("Pop(scale=\{scale})")
    Slide(dx~, dy~) => logger.write_string("Slide(dx=\{dx}, dy=\{dy})")
  }
}

///|
/// Encode `PresenceEffect` into a wire string.
pub fn PresenceEffect::encode(self : PresenceEffect) -> String {
  match self {
    None => "none"
    Fade => "fade"
    Grow(scale~) => "grow:\{scale}"
    Pop(scale~) => "pop:\{scale}"
    Slide(dx~, dy~) => "slide:\{dx}:\{dy}"
  }
}

///|
/// Decode `PresenceEffect` from a wire string.
pub fn PresenceEffect::decode(raw : String) -> PresenceEffect? {
  if raw == "none" {
    Some(None)
  } else if raw == "fade" {
    Some(Fade)
  } else if raw.has_prefix("grow:") {
    match parse_double_wire(raw[5:]) {
      Some(scale) => Some(Grow(scale~))
      Option::None => Option::None
    }
  } else if raw.has_prefix("pop:") {
    match parse_double_wire(raw[4:]) {
      Some(scale) => Some(Pop(scale~))
      Option::None => Option::None
    }
  } else if raw.has_prefix("slide:") {
    let parts : Array[StringView] = []
    for p in raw[6:].split(":") {
      parts.push(p)
    }
    match parts {
      [sx, sy] =>
        match (parse_double_wire(sx), parse_double_wire(sy)) {
          (Some(dx), Some(dy)) => Some(Slide(dx~, dy~))
          _ => Option::None
        }
      _ => Option::None
    }
  } else {
    Option::None
  }
}
