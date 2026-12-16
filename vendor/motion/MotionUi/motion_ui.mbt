///|
/// Pure zero-FFI UI host transition lowering (`opraying/motion/MotionUi`).
/// Bridges instant-final-model UI commits onto out-of-process compositor
/// backends (Core Animation on macOS/iOS, Web Animations API on Web) with zero
/// main-thread per-frame stepping.

///|
/// How a UI property animation combines with the layer's instant final model value.
#derive(Eq, Debug)
pub(all) enum Mode {
  /// Absolute replacement animation from `from` (or current presentation value) to `to`.
  FromPresentation
  /// Additive residual animation (`from - to` -> `0`), allowing concurrent layout/FLIP
  /// impulses to sum smoothly on the compositor without cancelling prior impulses.
  Residual
}

///|
/// One UI channel transition emitted after the host has already written the
/// final target value onto the underlying view/layer model.
#derive(Eq, Debug)
pub(all) struct Change {
  channel : @MotionLower.Channel
  mode : Mode
  from : @MotionLower.Sample
  to : @MotionLower.Sample
  curve : @MotionCurve.Curve
}

///|
/// Construct a `Change` descriptor for `channel`.
pub fn Change::new(
  channel : @MotionLower.Channel,
  from~ : @MotionLower.Sample,
  to~ : @MotionLower.Sample,
  curve~ : @MotionCurve.Curve,
  mode~ : Mode = FromPresentation,
) -> Change {
  { channel, mode, from, to, curve, }
}

///|
/// Compositor-ready animation instruction produced by `lower_change`.
#derive(Eq, Debug)
pub(all) enum LoweredAnim {
  /// Two-point `CABasicAnimation` / WAAPI tween with a single timing segment.
  Basic(
    channel~ : @MotionLower.Channel,
    additive~ : Bool,
    from~ : @MotionLower.Sample,
    to~ : @MotionLower.Sample,
    duration~ : Double,
    delay~ : Double,
    timing~ : @MotionLower.Timing,
  )
  /// Native `CASpringAnimation` — strictly emitted ONLY when `zeta <= 1.0`,
  /// `play_in is None`, and `velocity == 0.0` (Spike 1 invariant: Core Animation
  /// clamps `zeta > 1` overdamped springs to critical damping with up to 55% error).
  Spring(
    channel~ : @MotionLower.Channel,
    additive~ : Bool,
    from~ : @MotionLower.Sample,
    to~ : @MotionLower.Sample,
    stiffness~ : Double,
    damping~ : Double,
    mass~ : Double,
    duration~ : Double,
    delay~ : Double,
  )
  /// Adaptive Hermite-fitted & subdivided `CAKeyframeAnimation` (`@MotionLower.Track`)
  /// with normalized `[0.0, 1.0]` key times, used for overdamped springs,
  /// `play_in` time-compressed springs (`soft` / `pop`), initial velocity, and
  /// non-cubic easings.
  Keyframes(
    track~ : @MotionLower.Track,
    additive~ : Bool,
    duration~ : Double,
    delay~ : Double,
  )
}

///|
/// Duration in seconds of the active motion portion of `self`.
pub fn LoweredAnim::duration(self : LoweredAnim) -> Double {
  match self {
    Basic(duration~, ..) | Spring(duration~, ..) | Keyframes(duration~, ..) =>
      duration
  }
}

///|
/// Initial delay in seconds before `self` starts moving.
pub fn LoweredAnim::delay(self : LoweredAnim) -> Double {
  match self {
    Basic(delay~, ..) | Spring(delay~, ..) | Keyframes(delay~, ..) => delay
  }
}

///|
/// Object-safe compositor backend contract for UI node transitions.
pub(open) trait Backend {
  /// Apply one or more property transitions onto `node`.
  fn apply(Self, Int32, ArrayView[Change]) -> Unit
  /// Play `changes` as an exit transition on `node`, invoking `finalize` idempotently
  /// once the compositor finishes (or immediately if `node` cannot be retired).
  /// Returns `true` when the backend took ownership of delayed retirement.
  fn retire(Self, Int32, ArrayView[Change], () -> Unit) -> Bool
  /// Read `node`'s in-flight presentation frame `(x, y, w, h)` in parent coordinates,
  /// if `node` is known to the backend.
  fn presentation_rect(Self, Int32) -> (Double, Double, Double, Double)?
  /// Cancel all active animations and pending retire callbacks for `node`.
  fn cancel(Self, Int32) -> Unit
}

///|
/// Build a 2D affine matrix pivoting scale `(sx, sy)` and clockwise rotation
/// `rotate_deg` around `(width / 2, height / 2)`, plus translation `(tx, ty)`,
/// without mutating `CALayer.anchorPoint = (0, 0)`.
pub fn centered_affine(
  width : Double,
  height : Double,
  tx~ : Double = 0.0,
  ty~ : Double = 0.0,
  sx~ : Double = 1.0,
  sy~ : Double = 1.0,
  rotate_deg~ : Double = 0.0,
) -> @MotionCore.Matrix {
  let cx = width * 0.5
  let cy = height * 0.5
  let rad = rotate_deg * (@math.PI / 180.0)
  let cos_r = if rotate_deg == 0.0 { 1.0 } else { @math.cos(rad) }
  let sin_r = if rotate_deg == 0.0 { 0.0 } else { @math.sin(rad) }
  let a = sx * cos_r
  let b = sx * sin_r
  let c = -sy * sin_r
  let d = sy * cos_r
  { a, b, c, d, e: cx + tx - cx * a - cy * c, f: cy + ty - cx * b - cy * d, }
}

///|
/// Compute the additive residual `(from - to, zero)` pair for a sample, or
/// `None` if the sample kind does not support additive composition.
pub fn residual_endpoints(
  from : @MotionLower.Sample,
  to : @MotionLower.Sample,
) -> (@MotionLower.Sample, @MotionLower.Sample)? {
  match (from, to) {
    (Scalar(a), Scalar(b)) => Some((Scalar(a - b), Scalar(0.0)))
    (Point(x0, y0), Point(x1, y1)) =>
      Some((Point(x0 - x1, y0 - y1), Point(0.0, 0.0)))
    _ => None
  }
}

///|
/// Return `true` when `spring` is safe to dispatch directly to `CASpringAnimation`:
/// `zeta <= 1.0`, `play_in is None`, and `velocity == 0.0`.
pub fn can_use_native_ca_spring(
  spring : @MotionCore.Spring,
  play_in : Double?,
) -> Bool {
  if play_in is Some(_) {
    return false
  }
  if spring.velocity.abs() > 1.0e-9 {
    return false
  }
  if !(spring.stiffness > 0.0) || !(spring.mass > 0.0) || spring.damping < 0.0 {
    return false
  }
  let zeta = spring.damping / (2.0 * (spring.stiffness * spring.mass).sqrt())
  zeta <= 1.0 + 1.0e-9
}

///|
fn sample_max_delta(a : @MotionLower.Sample, b : @MotionLower.Sample) -> Double {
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
fn fit_scalar_unit(
  progress_at : (Double) -> Double,
  tol_p : Double,
) -> (Array[Double], Array[Double], Array[@MotionLower.Timing]) {
  let times = [0.0]
  let p0 = progress_at(0.0)
  let values = [p0]
  let timings : Array[@MotionLower.Timing] = []
  fn try_fit(
    a : Double,
    fa : Double,
    b : Double,
    fb : Double,
    last : Bool,
  ) -> @MotionLower.Timing? {
    let dt = b - a
    let h = dt * 1.0e-4
    let u_ga = a + h
    let ga = if u_ga <= 0.0 {
      0.0
    } else if u_ga >= 1.0 {
      1.0
    } else {
      progress_at(u_ga)
    }
    let u_gb = b - h
    let gb = if u_gb <= 0.0 {
      0.0
    } else if u_gb >= 1.0 {
      1.0
    } else {
      progress_at(u_gb)
    }
    let w0 = progress_at(a + 0.125 * dt)
    let w1 = progress_at(a + 0.25 * dt)
    let w2 = progress_at(a + 0.5 * dt)
    let w3 = progress_at(a + 0.75 * dt)
    let w4 = progress_at(a + 0.875 * dt)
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
        let fm = progress_at(m)
        segment(a, fa, m, fm, depth + 1)
        segment(m, fm, b, fb, depth + 1)
      }
    }
  }

  let n = 30
  let mut a = 0.0
  let mut fa = p0
  for k in 1..<=n {
    let b = if k == n { 1.0 } else { k.to_double() / n.to_double() }
    let fb = if k == n { 1.0 } else { progress_at(b) }
    segment(a, fa, b, fb, 0)
    a = b
    fa = fb
  }
  (times, values, timings)
}

///|
fn fit_curve_keyframes(
  channel : @MotionLower.Channel,
  start_sample : @MotionLower.Sample,
  end_sample : @MotionLower.Sample,
  duration : Double,
  delay : Double,
  progress_at : (Double) -> Double,
) -> @MotionLower.Track {
  let tol = @MotionLower.tolerance(channel)
  let max_delta = sample_max_delta(start_sample, end_sample)
  let (times, values, timings) : (
    Array[Double],
    Array[@MotionLower.Sample],
    Array[@MotionLower.Timing],
  ) = if !(max_delta > 0.0) {
    ([0.0, 1.0], [start_sample, end_sample], [Linear])
  } else if start_sample
    is (Scalar(_)
    | Point(_, _)
    | Rgba(_, _, _, _)
    | Shape(Oval(_, _))
    | Affine(_)) {
    let tol_p = tol / max_delta
    let (ts, ps, tms) = fit_scalar_unit(progress_at, tol_p)
    let vs : Array[@MotionLower.Sample] = Array(capacity=ps.length())
    let last_idx = ps.length() - 1
    for i, p in ps {
      if i == 0 {
        vs.push(start_sample)
      } else if i == last_idx {
        vs.push(end_sample)
      } else {
        vs.push(@MotionLower.Sample::lerp(start_sample, end_sample, p))
      }
    }
    (ts, vs, tms)
  } else {
    let c0 = start_sample.components()
    let c1 = end_sample.components()
    let n = c0.length()
    let eval = fn(u : Double) -> Array[Double] {
      let p = if u <= 0.0 {
        0.0
      } else if u >= 1.0 {
        1.0
      } else {
        progress_at(u)
      }
      Array::makei(n, fn(i) { c0[i] + (c1[i] - c0[i]) * p })
    }
    let (ts, raw_vals, tms) = @MotionLower.fit(eval, 0.0, 1.0, tol)
    let vs = raw_vals.map(fn(cs) { start_sample.with_components(cs) })
    if !vs.is_empty() {
      vs[0] = start_sample
      vs[vs.length() - 1] = end_sample
    }
    (ts, vs, tms)
  }
  let raw_track : @MotionLower.Track = {
    node: 0,
    channel,
    levels: [Span(delay, duration)],
    discrete: false,
    times,
    values,
    timings,
  }
  @MotionLower.subdivide(raw_track)
}

///|
/// Lower a `Change` into a compositor `LoweredAnim`, or `None` when the curve
/// is `Instant`, zero-duration, or `from == to`.
pub fn lower_change(change : Change) -> LoweredAnim? {
  if change.from == change.to || change.curve.is_instant() {
    return None
  }
  let duration = change.curve.duration()
  let delay = change.curve.delay()
  if !(duration > 0.0) {
    return None
  }
  let (additive, start_sample, end_sample) = match change.mode {
    Residual =>
      match residual_endpoints(change.from, change.to) {
        Some((res_from, res_to)) => (true, res_from, res_to)
        None => (false, change.from, change.to)
      }
    FromPresentation => (false, change.from, change.to)
  }
  if start_sample == end_sample {
    return None
  }
  match change.curve {
    Instant => None
    Timing(ease~, ..) =>
      match ease {
        Hold => None
        Linear =>
          Some(
            Basic(
              channel=change.channel,
              additive~,
              from=start_sample,
              to=end_sample,
              duration~,
              delay~,
              timing=Linear,
            ),
          )
        Spring(sp) => {
          let natural = sp.settling()
          let track = fit_curve_keyframes(
            change.channel,
            start_sample,
            end_sample,
            duration,
            delay,
            fn(u) { sp.progress(u * natural) },
          )
          Some(Keyframes(track~, additive~, duration~, delay~))
        }
        other =>
          match other.bezier() {
            Some((x1, y1, x2, y2)) =>
              Some(
                Basic(
                  channel=change.channel,
                  additive~,
                  from=start_sample,
                  to=end_sample,
                  duration~,
                  delay~,
                  timing=Cubic(x1, y1, x2, y2),
                ),
              )
            None => {
              let track = fit_curve_keyframes(
                change.channel,
                start_sample,
                end_sample,
                duration,
                delay,
                fn(u) { other.at(u, duration~) },
              )
              Some(Keyframes(track~, additive~, duration~, delay~))
            }
          }
      }
    Spring(spring~, play_in~, ..) =>
      if can_use_native_ca_spring(spring, play_in) {
        let m = if spring.mass > 0.0 { spring.mass } else { 1.0 }
        let settle_dur = @MotionCurve.settle(spring)
        Some(
          Spring(
            channel=change.channel,
            additive~,
            from=start_sample,
            to=end_sample,
            stiffness=spring.stiffness,
            damping=spring.damping,
            mass=m,
            duration=settle_dur,
            delay~,
          ),
        )
      } else {
        let natural = if spring.velocity.abs() > 1.0e-9 {
          spring.settling()
        } else {
          @MotionCurve.settle(spring)
        }
        let eff_dur = match play_in {
          Some(d) => d
          None => natural
        }
        if !(eff_dur > 0.0) {
          return None
        }
        let scale = if play_in is Some(_) { natural } else { eff_dur }
        let track = fit_curve_keyframes(
          change.channel,
          start_sample,
          end_sample,
          eff_dur,
          delay,
          fn(u) { spring.progress(u * scale) },
        )
        Some(Keyframes(track~, additive~, duration=eff_dur, delay~))
      }
  }
}
