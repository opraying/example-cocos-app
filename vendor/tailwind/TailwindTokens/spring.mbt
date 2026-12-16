/// - **Overlay**: builder-values — Closed-form spring physics for `DesignTokens.springs` (`(stiffness, damping, mass)`): step response, settle time, and CSS `linear()` easing.

///|
/// Damping ratio `ζ = damping / (2 · sqrt(stiffness · mass))` of a spring
/// (`< 1` overshoots, `1` is critically damped, `> 1` is overdamped).
/// Degenerate springs (non-positive stiffness or mass) report `1`.
pub fn spring_damping_ratio(
  stiffness : Double,
  damping : Double,
  mass : Double,
) -> Double {
  if stiffness <= 0.0 || mass <= 0.0 {
    return 1.0
  }
  damping.max(0.0) / (2.0 * (stiffness * mass).sqrt())
}

///|
/// Position of a unit-step spring (from `0` toward `1`, zero initial
/// velocity) `t_seconds` after release. Degenerate springs jump straight to `1`.
pub fn spring_position(
  stiffness : Double,
  damping : Double,
  mass : Double,
  t_seconds : Double,
) -> Double {
  if stiffness <= 0.0 || mass <= 0.0 {
    return 1.0
  }
  let t = t_seconds.max(0.0)
  let w0 = (stiffness / mass).sqrt()
  let zeta = spring_damping_ratio(stiffness, damping, mass)
  if zeta < 0.9999 {
    let wd = w0 * (1.0 - zeta * zeta).sqrt()
    let decay = @math.exp(-zeta * w0 * t)
    1.0 - decay * (@math.cos(wd * t) + zeta * w0 / wd * @math.sin(wd * t))
  } else if zeta <= 1.0001 {
    1.0 - @math.exp(-w0 * t) * (1.0 + w0 * t)
  } else {
    let s = (zeta * zeta - 1.0).sqrt()
    let r1 = -w0 * (zeta - s)
    let r2 = -w0 * (zeta + s)
    1.0 - (r2 * @math.exp(r1 * t) - r1 * @math.exp(r2 * t)) / (r2 - r1)
  }
}

///|
/// Milliseconds until the spring's decay envelope falls below `epsilon` of the
/// travel distance (clamped to `50..10000` ms). An undamped spring never
/// settles and reports the upper clamp.
pub fn spring_settle_ms(
  stiffness : Double,
  damping : Double,
  mass : Double,
  epsilon~ : Double = 0.001,
) -> Double {
  if stiffness <= 0.0 || mass <= 0.0 {
    return 50.0
  }
  let w0 = (stiffness / mass).sqrt()
  let zeta = spring_damping_ratio(stiffness, damping, mass)
  // Slowest decay rate: the envelope for under/critical damping, the slow
  // real root for overdamping.
  let rate = if zeta <= 1.0 {
    zeta * w0
  } else {
    w0 * (zeta - (zeta * zeta - 1.0).sqrt())
  }
  if rate <= 0.0 {
    return 10000.0
  }
  let eps = epsilon.max(1.0e-6).min(0.5)
  // Critically damped motion carries a `(1 + w0 t)` factor on top of the
  // envelope, so it needs a little longer than the bare exponential.
  let slack = if zeta > 0.9 && zeta < 1.1 { 1.35 } else { 1.0 }
  (-@math.ln(eps) / rate * slack * 1000.0).max(50.0).min(10000.0)
}

///|
fn fmt_easing_stop(x : Double) -> String {
  let r = (x * 10000.0).round() / 10000.0
  let r = if r == 0.0 { 0.0 } else { r }
  r.to_string()
}

///|
/// Sample the spring's step response into a CSS `linear(...)` easing function
/// spanning `spring_settle_ms`. Pair it with that duration:
/// `transition: transform <settle>ms linear(...)`. `samples` is clamped to
/// `8..120`; the default scales with how many oscillations the spring makes.
pub fn spring_linear_easing_css(
  stiffness : Double,
  damping : Double,
  mass : Double,
  samples? : Int32,
) -> String {
  let total = spring_settle_ms(stiffness, damping, mass) / 1000.0
  let zeta = spring_damping_ratio(stiffness, damping, mass)
  let n = match samples {
    Some(s) => s
    None => if zeta < 0.5 { 64 } else if zeta < 0.95 { 40 } else { 24 }
  }
  let n = if n < 8 { 8 } else if n > 120 { 120 } else { n }
  let out = StringBuilder(capacity=n * 8)
  out.write_string("linear(0")
  for i in 1..<n {
    let t = total * i.to_double() / n.to_double()
    out.write_string(", ")
    out.write_string(
      fmt_easing_stop(spring_position(stiffness, damping, mass, t)),
    )
  }
  out.write_string(", 1)")
  out.to_string()
}
