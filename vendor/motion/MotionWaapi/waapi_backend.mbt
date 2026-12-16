///|
/// Web Animations API (WAAPI) compositor backend (`opraying/motion/MotionWaapi`).
/// Lowers `@MotionUi.Change` transitions into structured `WaapiKeyframePlan`s and
/// dispatches them onto `@Dom.Element` via `opraying/js/Animation` with zero raw
/// `extern "js"` glue.

///|
/// One keyframe entry in a WAAPI animation sequence.
#derive(Eq, Debug)
pub(all) struct WaapiKeyframe {
  offset : Double
  value : String
  easing : String?
}

///|
/// Pure, headless-testable WAAPI animation plan for a single CSS property.
#derive(Eq, Debug)
pub(all) struct WaapiKeyframePlan {
  property : String
  keyframes : Array[WaapiKeyframe]
  duration_ms : Double
  delay_ms : Double
  composite : String
  fill : String
}

///|
/// Format a `@MotionLower.Timing` segment as a CSS easing string.
pub fn format_timing(timing : @MotionLower.Timing) -> String {
  match timing {
    Linear => "linear"
    Cubic(x1, y1, x2, y2) => "cubic-bezier(\{x1}, \{y1}, \{x2}, \{y2})"
  }
}

///|
fn clamp01(x : Double) -> Double {
  if x < 0.0 {
    0.0
  } else if x > 1.0 {
    1.0
  } else {
    x
  }
}

///|
fn css_rgba(r : Double, g : Double, b : Double, a : Double) -> String {
  let ri = (clamp01(r) * 255.0).round().to_int()
  let gi = (clamp01(g) * 255.0).round().to_int()
  let bi = (clamp01(b) * 255.0).round().to_int()
  let ac = clamp01(a)
  "rgba(\{ri}, \{gi}, \{bi}, \{ac})"
}

///|
/// Map a `(channel, sample)` pair into one or more `(css_property, css_value)` pairs.
pub fn format_channel_value(
  channel : @MotionLower.Channel,
  sample : @MotionLower.Sample,
) -> Array[(String, String)] {
  match (channel, sample) {
    (Opacity, Scalar(x)) => [("opacity", "\{x}")]
    (BackgroundColor, Rgba(r, g, b, a)) =>
      [("backgroundColor", css_rgba(r, g, b, a))]
    (BorderColor, Rgba(r, g, b, a)) => [("borderColor", css_rgba(r, g, b, a))]
    (CornerRadius, Scalar(x)) => [("borderRadius", "\{x}px")]
    (BorderWidth, Scalar(x)) => [("borderWidth", "\{x}px")]
    (Position, Point(x, y)) => [("transform", "translate(\{x}px, \{y}px)")]
    (Bounds, Point(w, h)) => [("width", "\{w}px"), ("height", "\{h}px")]
    (AffineTransform, Affine(m)) =>
      [("transform", "matrix(\{m.a}, \{m.b}, \{m.c}, \{m.d}, \{m.e}, \{m.f})")]
    _ => []
  }
}

///|
fn compute_fill(delay : Double, hold_forwards : Bool) -> String {
  if hold_forwards {
    if delay > 0.0 {
      "both"
    } else {
      "forwards"
    }
  } else if delay > 0.0 {
    "backwards"
  } else {
    "none"
  }
}

///|
fn spring_sample_max_delta(
  a : @MotionLower.Sample,
  b : @MotionLower.Sample,
) -> Double {
  match (a, b) {
    (Scalar(x0), Scalar(x1)) => (x1 - x0).abs()
    (Point(x0, y0), Point(x1, y1)) => {
      let dx = (x1 - x0).abs()
      let dy = (y1 - y0).abs()
      if dx > dy {
        dx
      } else {
        dy
      }
    }
    (Rgba(r0, g0, b0, a0), Rgba(r1, g1, b1, a1)) => {
      let dr = (r1 - r0).abs()
      let dg = (g1 - g0).abs()
      let db = (b1 - b0).abs()
      let da = (a1 - a0).abs()
      let m0 = if dr > dg { dr } else { dg }
      let m1 = if db > da { db } else { da }
      if m0 > m1 {
        m0
      } else {
        m1
      }
    }
    (Shape(Oval(w0, h0)), Shape(Oval(w1, h1))) => {
      let dw = (w1 - w0).abs()
      let dh = (h1 - h0).abs()
      if dw > dh {
        dw
      } else {
        dh
      }
    }
    (Affine(m0), Affine(m1)) => {
      // Linear matrix entries (`a..d`) use `step_of(AffineTransform) == 0.02`;
      // pixel translation entries (`e, f`) use `2.0px` scale (0.01x relative).
      let da = (m1.a - m0.a).abs()
      let db = (m1.b - m0.b).abs()
      let dc = (m1.c - m0.c).abs()
      let dd = (m1.d - m0.d).abs()
      let de = (m1.e - m0.e).abs() * 0.01
      let df = (m1.f - m0.f).abs() * 0.01
      let m01 = if da > db { da } else { db }
      let m23 = if dc > dd { dc } else { dd }
      let m45 = if de > df { de } else { df }
      let m03 = if m01 > m23 { m01 } else { m23 }
      if m03 > m45 {
        m03
      } else {
        m45
      }
    }
    _ => {
      let c0 = a.components()
      let c1 = b.components()
      let n = c0.length()
      if n == 0 || n != c1.length() {
        return 0.0
      }
      let mut m = 0.0
      for i in 0..<n {
        let d = (c1[i] - c0[i]).abs()
        if d > m {
          m = d
        }
      }
      m
    }
  }
}

///|
fn fit_spring_scalar_unit(
  sp : @MotionCore.Spring,
  duration : Double,
  tol_p : Double,
) -> (Array[Double], Array[Double], Array[@MotionLower.Timing]) {
  let times = [0.0]
  let values = [0.0]
  let timings : Array[@MotionLower.Timing] = []
  fn eval_u(u : Double) -> Double {
    if u <= 0.0 {
      0.0
    } else if u >= 1.0 {
      1.0
    } else {
      sp.progress(u * duration)
    }
  }

  fn try_fit(
    a : Double,
    fa : Double,
    b : Double,
    fb : Double,
    last : Bool,
  ) -> @MotionLower.Timing? {
    let dt = b - a
    let h = dt * 1.0e-4
    let ga = eval_u(a + h)
    let gb = eval_u(b - h)
    let w0 = eval_u(a + 0.125 * dt)
    let w1 = eval_u(a + 0.25 * dt)
    let w2 = eval_u(a + 0.5 * dt)
    let w3 = eval_u(a + 0.75 * dt)
    let w4 = eval_u(a + 0.875 * dt)
    let delta = fb - fa
    let dd = delta * delta
    if dd > 1.0e-30 {
      let s0 = (ga - fa) / h * delta
      let s1 = (fb - gb) / h * delta
      let y1 = s0 / dd * dt / 3.0
      let y2 = 1.0 - s1 / dd * dt / 3.0
      if y1.abs() < 50.0 && y2.abs() < 50.0 {
        if (fa + delta * @MotionCore.bezier(y1, y2, 0.125) - w0).abs() <= tol_p &&
          (fa + delta * @MotionCore.bezier(y1, y2, 0.25) - w1).abs() <= tol_p &&
          (fa + delta * @MotionCore.bezier(y1, y2, 0.5) - w2).abs() <= tol_p &&
          (fa + delta * @MotionCore.bezier(y1, y2, 0.75) - w3).abs() <= tol_p &&
          (fa + delta * @MotionCore.bezier(y1, y2, 0.875) - w4).abs() <= tol_p {
          return Some(Cubic(1.0 / 3.0, y1, 2.0 / 3.0, y2))
        }
      }
    }
    if last ||
      (
        (fa + delta * 0.125 - w0).abs() <= tol_p &&
        (fa + delta * 0.25 - w1).abs() <= tol_p &&
        (fa + delta * 0.5 - w2).abs() <= tol_p &&
        (fa + delta * 0.75 - w3).abs() <= tol_p &&
        (fa + delta * 0.875 - w4).abs() <= tol_p
      ) {
      return Some(Linear)
    }
    None
  }

  fn segment(
    a : Double,
    fa : Double,
    b : Double,
    fb : Double,
    depth : Int32,
  ) -> Unit {
    match try_fit(a, fa, b, fb, depth >= 16) {
      Some(timing) => {
        times.push(b)
        values.push(fb)
        timings.push(timing)
      }
      None => {
        let m = (a + b) / 2.0
        let fm = eval_u(m)
        segment(a, fa, m, fm, depth + 1)
        segment(m, fm, b, fb, depth + 1)
      }
    }
  }

  // Scale initial segment count by damped oscillation cycles so strongly
  // underdamped springs (zeta ~ 0.05..0.15) never alias the 5-point check,
  // while critically/overdamped UI springs stay compact at n = 8.
  let mut n = 8
  let m_eff = if sp.mass > 0.0 { sp.mass } else { 1.0 }
  let disc = 4.0 * sp.stiffness * m_eff - sp.damping * sp.damping
  if disc > 0.0 {
    let omega_d = disc.sqrt() / (2.0 * m_eff)
    let cycles = omega_d * duration / 6.283185307179586
    let osc_n = (4.0 * cycles).ceil().to_int()
    if osc_n > n {
      n = if osc_n > 64 { 64 } else { osc_n }
    }
  }
  let mut a = 0.0
  let mut fa = 0.0
  for k in 1..<=n {
    let b = if k == n { 1.0 } else { k.to_double() / n.to_double() }
    let fb = if k == n { 1.0 } else { eval_u(b) }
    segment(a, fa, b, fb, 0)
    a = b
    fa = fb
  }
  (times, values, timings)
}

///|
fn fit_spring_track(
  channel : @MotionLower.Channel,
  from : @MotionLower.Sample,
  to : @MotionLower.Sample,
  stiffness : Double,
  damping : Double,
  mass : Double,
  duration : Double,
  delay : Double,
) -> @MotionLower.Track {
  let sp = @MotionCore.Spring::new(stiffness~, damping~, mass~)
  let tol = @MotionLower.tolerance(channel)
  let max_delta = spring_sample_max_delta(from, to)
  let (times, values, timings) : (
    Array[Double],
    Array[@MotionLower.Sample],
    Array[@MotionLower.Timing],
  ) = if !(max_delta > 0.0) {
    ([0.0, 1.0], [from, to], [Linear])
  } else if from
    is (Scalar(_)
    | Point(_, _)
    | Rgba(_, _, _, _)
    | Shape(Oval(_, _))
    | Affine(_)) {
    // WAAPI interpolates cubic-bezier segments natively in float/double on the
    // browser compositor without Core Animation's 1e-3 endpoint snap; floor
    // relative progress tolerance at 2e-4 (<0.06px on a 300px slide) so large
    // translations emit ~9-20 smooth Hermite keyframes instead of thousands.
    let raw_tol_p = tol / max_delta
    let tol_p = if raw_tol_p < 2.0e-4 { 2.0e-4 } else { raw_tol_p }
    let (ts, ps, tms) = fit_spring_scalar_unit(sp, duration, tol_p)
    let vs : Array[@MotionLower.Sample] = Array(capacity=ps.length())
    let last_idx = ps.length() - 1
    for i, p in ps {
      if i == 0 {
        vs.push(from)
      } else if i == last_idx {
        vs.push(to)
      } else {
        vs.push(@MotionLower.Sample::lerp(from, to, p))
      }
    }
    (ts, vs, tms)
  } else {
    let c0 = from.components()
    let c1 = to.components()
    let n = c0.length()
    let eval = fn(u : Double) -> Array[Double] {
      let p = if u <= 0.0 {
        0.0
      } else if u >= 1.0 {
        1.0
      } else {
        sp.progress(u * duration)
      }
      Array::makei(n, fn(i) { c0[i] + (c1[i] - c0[i]) * p })
    }
    let (ts, raw_vals, tms) = @MotionLower.fit(eval, 0.0, 1.0, tol)
    let vs = raw_vals.map(fn(cs) { from.with_components(cs) })
    if !vs.is_empty() {
      vs[0] = from
      vs[vs.length() - 1] = to
    }
    (ts, vs, tms)
  }
  // Skip Core Animation's `@MotionLower.subdivide`: WAAPI handles piecewise
  // cubic-bezier segments natively on the GPU compositor without CA's snap bug.
  {
    node: 0,
    channel,
    levels: [Span(delay, duration)],
    discrete: false,
    times,
    values,
    timings,
  }
}

///|
fn plans_from_track(
  track : @MotionLower.Track,
  additive : Bool,
  duration : Double,
  delay : Double,
  hold_forwards : Bool,
) -> Array[WaapiKeyframePlan] {
  if track.values.is_empty() || track.times.is_empty() {
    return []
  }
  let first_pairs = format_channel_value(track.channel, track.values[0])
  if first_pairs.is_empty() {
    return []
  }
  let composite = if additive { "add" } else { "replace" }
  let fill = compute_fill(delay, hold_forwards)
  let duration_ms = duration * 1000.0
  let delay_ms = delay * 1000.0
  let plans : Array[WaapiKeyframePlan] = []
  for prop_idx, pair in first_pairs {
    let (prop_name, _) = pair
    let kfs : Array[WaapiKeyframe] = []
    let count = track.values.length().min(track.times.length())
    for i in 0..<count {
      let pairs = format_channel_value(track.channel, track.values[i])
      if prop_idx < pairs.length() {
        let (_, val_str) = pairs[prop_idx]
        let easing = if i < track.timings.length() {
          Some(format_timing(track.timings[i]))
        } else {
          None
        }
        kfs.push({ offset: track.times[i], value: val_str, easing, })
      }
    }
    if kfs.length() >= 2 {
      plans.push({
        property: prop_name,
        keyframes: kfs,
        duration_ms,
        delay_ms,
        composite,
        fill,
      })
    }
  }
  plans
}

///|
/// Lower a `@MotionUi.Change` into one or more pure `WaapiKeyframePlan`s.
/// Returns an empty array when the change is instant, zero-duration, no-op,
/// or targets a channel without a CSS mapping.
pub fn lower_to_waapi_plans(
  change : @MotionUi.Change,
  hold_forwards~ : Bool = false,
) -> Array[WaapiKeyframePlan] {
  guard @MotionUi.lower_change(change) is Some(lowered) else { return [] }
  match lowered {
    Basic(channel~, additive~, from~, to~, duration~, delay~, timing~) => {
      let from_pairs = format_channel_value(channel, from)
      let to_pairs = format_channel_value(channel, to)
      if from_pairs.is_empty() || from_pairs.length() != to_pairs.length() {
        return []
      }
      let composite = if additive { "add" } else { "replace" }
      let fill = compute_fill(delay, hold_forwards)
      let duration_ms = duration * 1000.0
      let delay_ms = delay * 1000.0
      let ease_str = format_timing(timing)
      let out : Array[WaapiKeyframePlan] = []
      for i in 0..<from_pairs.length() {
        let (prop_name, v0) = from_pairs[i]
        let (_, v1) = to_pairs[i]
        out.push({
          property: prop_name,
          keyframes: [
            { offset: 0.0, value: v0, easing: Some(ease_str), },
            { offset: 1.0, value: v1, easing: None, },
          ],
          duration_ms,
          delay_ms,
          composite,
          fill,
        })
      }
      out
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
      let track = fit_spring_track(
        channel, from, to, stiffness, damping, mass, duration, delay,
      )
      plans_from_track(track, additive, duration, delay, hold_forwards)
    }
    Keyframes(track~, additive~, duration~, delay~) =>
      plans_from_track(track, additive, duration, delay, hold_forwards)
  }
}

///|
fn build_js_keyframes(plan : WaapiKeyframePlan) -> @JsRuntime.Any {
  let arr = @JsRuntime.new_array()
  for i, kf in plan.keyframes {
    let obj = @JsRuntime.new_object()
    obj.set_prop("offset", @JsRuntime.any(kf.offset))
    obj.set_prop(plan.property, @JsRuntime.any(kf.value))
    if kf.easing is Some(e) {
      obj.set_prop("easing", @JsRuntime.any(e))
    }
    arr.set_index(i.to_int(), obj)
  }
  arr
}

///|
fn build_js_options(plan : WaapiKeyframePlan) -> @JsRuntime.Any {
  let opts = @JsRuntime.new_object()
  opts.set_prop("duration", @JsRuntime.any(plan.duration_ms))
  opts.set_prop("delay", @JsRuntime.any(plan.delay_ms))
  opts.set_prop("composite", @JsRuntime.any(plan.composite))
  opts.set_prop("fill", @JsRuntime.any(plan.fill))
  opts
}

///|
priv struct PendingWaapiRetire {
  gen : Int32
  fired : Ref[Bool]
}

///|
/// Web Animations API compositor backend implementing `@MotionUi.Backend`.
pub struct WaapiBackend {
  priv resolve_element : (Int32, @MotionLower.Channel) -> @Dom.Element?
  priv resolve_rect : ((Int32) -> (Double, Double, Double, Double)?)?
  priv active_anims : Map[(Int32, String), Array[@Animation.Animation]]
  priv retires : Map[Int32, PendingWaapiRetire]
  priv serial : Ref[Int32]
  priv mut playback_rate : Double
}

///|
/// Construct a `WaapiBackend` resolving `(node_id, channel)` to a target `@Dom.Element`.
/// Optionally pass `resolve_rect` to override `getBoundingClientRect()` measurements.
pub fn WaapiBackend::new(
  resolve_element : (Int32, @MotionLower.Channel) -> @Dom.Element?,
  resolve_rect? : (Int32) -> (Double, Double, Double, Double)?,
) -> WaapiBackend {
  {
    resolve_element,
    resolve_rect,
    active_anims: Map([]),
    retires: Map([]),
    serial: { val: 1, },
    playback_rate: 1.0,
  }
}

///|
/// Read the current WAAPI playback rate multiplier (default `1.0`).
pub fn WaapiBackend::playback_rate(self : WaapiBackend) -> Double {
  self.playback_rate
}

///|
/// Set the WAAPI playback rate multiplier (e.g. `0.35` for Slow-Mo inspection)
/// for all in-flight and newly launched animations on `self`.
pub fn WaapiBackend::set_playback_rate(
  self : WaapiBackend,
  rate : Double,
) -> Unit {
  let effective = if rate > 0.0 { rate } else { 1.0 }
  self.playback_rate = effective
  for _, list in self.active_anims {
    for anim in list {
      anim.update_playback_rate(effective) catch {
        _ => anim.set_playback_rate(effective)
      }
    }
  }
}

///|
fn WaapiBackend::launch_plan(
  self : WaapiBackend,
  node : Int32,
  el : @Dom.Element,
  plan : WaapiKeyframePlan,
) -> @Animation.Animation? {
  let key = (node, plan.property)
  let existing = self.active_anims.get(key).unwrap_or([])
  if plan.composite == "add" {
    // Cap concurrent additive animations on the same (node, property) at 2
    // to prevent unbounded stacking under rapid interruptions.
    while existing.length() >= 2 {
      let oldest = existing.remove(0)
      oldest.cancel() catch {
        _ => ()
      }
    }
  } else {
    for prev in existing {
      prev.cancel() catch {
        _ => ()
      }
    }
    existing.clear()
  }
  let keyframes = build_js_keyframes(plan)
  let options = build_js_options(plan)
  let anim : @Animation.Animation? = try {
    let effect = @Animation.KeyframeEffect::new(el, keyframes, options~)
    let a = @Animation.Animation::new(effect=effect.as_animation_effect())
    if self.playback_rate != 1.0 {
      a.set_playback_rate(self.playback_rate)
    }
    a.play()
    Some(a)
  } catch {
    _ => None
  }
  match anim {
    Some(a) => {
      existing.push(a)
      self.active_anims[key] = existing
      Some(a)
    }
    None => {
      if existing.is_empty() {
        self.active_anims.remove(key)
      } else {
        self.active_anims[key] = existing
      }
      None
    }
  }
}

///|
/// Apply one or more property transitions onto `node` via Web Animations API.
pub fn WaapiBackend::apply(
  self : WaapiBackend,
  node : Int32,
  changes : ArrayView[@MotionUi.Change],
) -> Unit {
  if changes.is_empty() || !@Animation.is_available() {
    return
  }
  for ch in changes {
    guard (self.resolve_element)(node, ch.channel) is Some(el) else { continue }
    let plans = lower_to_waapi_plans(ch, hold_forwards=false)
    for plan in plans {
      ignore(self.launch_plan(node, el, plan))
    }
  }
}

///|
pub impl @MotionUi.Backend for WaapiBackend with fn apply(self, node, changes) {
  self.apply(node, changes)
}

///|
/// Play `changes` as an exit transition on `node`, invoking `finalize` idempotently
/// when all exit WAAPI animations finish/cancel (or synchronously if WAAPI is
/// unavailable or no exit animation can be started, returning `false`).
pub fn WaapiBackend::retire(
  self : WaapiBackend,
  node : Int32,
  changes : ArrayView[@MotionUi.Change],
  finalize : () -> Unit,
) -> Bool {
  let gen = self.serial.val
  self.serial.val = gen + 1
  let fired : Ref[Bool] = { val: false, }
  let invoke_once = fn() {
    if !fired.val {
      fired.val = true
      match self.retires.get(node) {
        Some(cur) if cur.gen == gen => self.retires.remove(node)
        _ => ()
      }
      finalize()
    }
  }
  if changes.is_empty() || !@Animation.is_available() {
    invoke_once()
    return false
  }
  let launched : Array[@Animation.Animation] = []
  for ch in changes {
    guard (self.resolve_element)(node, ch.channel) is Some(el) else { continue }
    let plans = lower_to_waapi_plans(ch, hold_forwards=true)
    for plan in plans {
      if self.launch_plan(node, el, plan) is Some(anim) {
        launched.push(anim)
      }
    }
  }
  if launched.is_empty() {
    invoke_once()
    return false
  }
  self.retires[node] = { gen, fired, }
  let remaining : Ref[Int32] = { val: launched.length(), }
  let on_one_done = fn(_ev : @JsRuntime.Any) {
    if fired.val {
      return
    }
    remaining.val = remaining.val - 1
    if remaining.val <= 0 {
      match self.retires.get(node) {
        Some(cur) if cur.gen == gen => invoke_once()
        _ => ()
      }
    }
  }
  for anim in launched {
    anim.set_onfinish(fn(ev) { on_one_done(ev.as_any()) })
    anim.set_oncancel(fn(ev) { on_one_done(ev.as_any()) })
  }
  true
}

///|
pub impl @MotionUi.Backend for WaapiBackend with fn retire(
  self,
  node,
  changes,
  finalize,
) {
  self.retire(node, changes, finalize)
}

///|
/// Read `node`'s current bounding rect `(x, y, w, h)` in viewport coordinates.
pub fn WaapiBackend::presentation_rect(
  self : WaapiBackend,
  node : Int32,
) -> (Double, Double, Double, Double)? {
  if self.resolve_rect is Some(f) {
    return f(node)
  }
  guard (self.resolve_element)(node, Position) is Some(el) else { return None }
  try {
    let r = el.get_bounding_client_rect()
    Some((r.x(), r.y(), r.width(), r.height()))
  } catch {
    _ => None
  }
}

///|
pub impl @MotionUi.Backend for WaapiBackend with fn presentation_rect(
  self,
  node,
) {
  self.presentation_rect(node)
}

///|
/// Cancel all active WAAPI animations and invalidate any pending retire for `node`.
pub fn WaapiBackend::cancel(self : WaapiBackend, node : Int32) -> Unit {
  if self.retires.get(node) is Some(entry) {
    entry.fired.val = true
    self.retires.remove(node)
  }
  let keys : Array[(Int32, String)] = []
  for k, _ in self.active_anims {
    if k.0 == node {
      keys.push(k)
    }
  }
  for k in keys {
    if self.active_anims.get(k) is Some(list) {
      for anim in list {
        anim.cancel() catch {
          _ => ()
        }
      }
    }
    self.active_anims.remove(k)
  }
}

///|
pub impl @MotionUi.Backend for WaapiBackend with fn cancel(self, node) {
  self.cancel(node)
}
