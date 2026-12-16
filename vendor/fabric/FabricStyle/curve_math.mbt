///|
/// Closed-form curve math for the non-compositor `TransitionTracker` fallback:
/// damped harmonic springs in all three damping regimes and CSS `cubic-bezier()`
/// timing functions.
///
/// Exact mathematical parity with `@MotionCore.Spring::motion` and
/// `@MotionCore.solve_x` in `opraying/motion` (kept FFI-free in `mbt-fabric`
/// because `mbt-fabric` is strict Ring-0 `native+js`). Bypassed whenever a
/// compositor `HostMotionOps` backend is attached.

///|
/// Normalized progress (`0.0` at rest start, settling at `1.0`, may overshoot)
/// of a damped spring `t_sec` seconds after release, with initial normalized
/// `velocity` (progress units per second). Exact for under-, critically and
/// over-damped springs.
pub fn spring_progress(
  stiffness : Double,
  damping : Double,
  mass : Double,
  t_sec : Double,
  velocity~ : Double = 0.0,
) -> Double {
  if t_sec <= 0.0 {
    return 0.0
  }
  let m = if mass > 0.0 { mass } else { 1.0 }
  let k = if stiffness > 0.0 { stiffness } else { 180.0 }
  let c = if damping > 0.0 { damping } else { 0.0 }
  let w0 = (k / m).sqrt()
  let zeta = c / (2.0 * (k * m).sqrt())
  // y(t): remaining displacement, y(0) = 1, y'(0) = -velocity.
  let y = if zeta < 1.0 - 1.0e-9 {
    let wd = w0 * (1.0 - zeta * zeta).sqrt()
    @math.exp(-zeta * w0 * t_sec) *
    (
      @math.cos(wd * t_sec) +
      (zeta * w0 - velocity) / wd * @math.sin(wd * t_sec)
    )
  } else if zeta <= 1.0 + 1.0e-9 {
    @math.exp(-w0 * t_sec) * (1.0 + (w0 - velocity) * t_sec)
  } else {
    let s = (zeta * zeta - 1.0).sqrt()
    let r1 = -w0 * (zeta - s)
    let r2 = -w0 * (zeta + s)
    let a = (-velocity - r2) / (r1 - r2)
    a * @math.exp(r1 * t_sec) + (1.0 - a) * @math.exp(r2 * t_sec)
  }
  1.0 - y
}

///|
/// Seconds until the spring's envelope decays to `epsilon` of its travel.
pub fn spring_settle_sec(
  stiffness : Double,
  damping : Double,
  mass : Double,
  epsilon~ : Double = 1.0e-3,
) -> Double {
  let m = if mass > 0.0 { mass } else { 1.0 }
  let k = if stiffness > 0.0 { stiffness } else { 180.0 }
  let w0 = (k / m).sqrt()
  let zeta = damping / (2.0 * (k * m).sqrt())
  // Envelope amplitude over decay rate. Near critical damping the envelope
  // is (1 + w0 t) e^(-w0 t), bounded here by an amplitude of 10.
  let (amp, decay) = if zeta <= 0.0 {
    return 4.0
  } else if zeta < 1.0 {
    let a = 1.0 / (1.0 - zeta * zeta).sqrt()
    (if a > 10.0 { 10.0 } else { a }, zeta * w0)
  } else {
    let s = (zeta * zeta - 1.0).sqrt()
    let a = if s < 0.05 { 10.0 } else { (zeta + s) / (2.0 * s) }
    (if a > 10.0 { 10.0 } else { a }, w0 * (zeta - s))
  }
  let t = @math.ln(amp / epsilon) / decay
  if t > 4.0 {
    4.0
  } else if t < 0.05 {
    0.05
  } else {
    t
  }
}

///|
#inline
fn bezier_axis(p1 : Double, p2 : Double, s : Double) -> Double {
  let u = 1.0 - s
  3.0 * u * u * s * p1 + 3.0 * u * s * s * p2 + s * s * s
}

///|
#inline
fn bezier_axis_deriv(p1 : Double, p2 : Double, s : Double) -> Double {
  let u = 1.0 - s
  3.0 * u * u * p1 + 6.0 * u * s * (p2 - p1) + 3.0 * s * s * (1.0 - p2)
}

///|
/// Evaluate CSS `cubic-bezier(x1, y1, x2, y2)` at input progress `x` in `[0, 1]`.
pub fn cubic_bezier_progress(
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  x : Double,
) -> Double {
  if x <= 0.0 {
    return 0.0
  }
  if x >= 1.0 {
    return 1.0
  }
  let mut lo = 0.0
  let mut hi = 1.0
  let mut s = x
  // 6 safeguarded Newton-Raphson iterations before bisection fallback
  for _i in 0..<6 {
    let bx = bezier_axis(x1, x2, s)
    let err = bx - x
    if err.abs() <= 1.0e-12 {
      return bezier_axis(y1, y2, s)
    }
    if err < 0.0 {
      lo = s
    } else {
      hi = s
    }
    let d = bezier_axis_deriv(x1, x2, s)
    if d.abs() < 1.0e-6 {
      s = (lo + hi) * 0.5
    } else {
      let next = s - err / d
      if next > lo && next < hi {
        s = next
      } else {
        s = (lo + hi) * 0.5
      }
    }
  }
  for _i in 0..<34 {
    if hi - lo <= 1.0e-12 {
      break
    }
    let bx = bezier_axis(x1, x2, s)
    let err = bx - x
    if err.abs() <= 1.0e-12 {
      return bezier_axis(y1, y2, s)
    }
    if err < 0.0 {
      lo = s
    } else {
      hi = s
    }
    s = (lo + hi) * 0.5
  }
  bezier_axis(y1, y2, s)
}

///|
/// Parsed CSS transition timing function.
#derive(Eq, @debug.Debug)
pub(all) enum TimingFn {
  /// No `ease-*` utility: the engine default (`1 - (1 - x)^3`).
  Default
  Linear
  Bezier(Double, Double, Double, Double)
}

///|
fn parse_css_number(s : StringView) -> Double? {
  let t = s.trim()
  if t.is_empty() {
    return None
  }
  if t.has_prefix(".") {
    let padded = "0" + t.to_owned()
    return Some(@string.parse_double(padded[:])) catch { _ => None }
  }
  if t.has_prefix("-.") {
    let rest = t[2:]
    let padded = "-0." + rest.to_owned()
    return Some(@string.parse_double(padded[:])) catch { _ => None }
  }
  Some(@string.parse_double(t)) catch {
    _ => None
  }
}

///|
/// Parse a CSS timing-function string as produced by Tailwind `ease-*`
/// (`linear`, `ease`, `ease-in`, `ease-out`, `ease-in-out`,
/// `cubic-bezier(x1, y1, x2, y2)`). Unknown strings (`initial`, `steps()`…)
/// fall back to `Default`.
pub fn TimingFn::parse(raw : String?) -> TimingFn {
  guard raw is Some(s) else { return Default }
  let t = s.trim()
  if sv_eq(t, "linear") || sv_eq(t, "ease-linear") {
    return Linear
  }
  if sv_eq(t, "ease") {
    return Bezier(0.25, 0.1, 0.25, 1.0)
  }
  if sv_eq(t, "ease-in") {
    return Bezier(0.42, 0.0, 1.0, 1.0)
  }
  if sv_eq(t, "ease-out") {
    return Bezier(0.0, 0.0, 0.58, 1.0)
  }
  if sv_eq(t, "ease-in-out") {
    return Bezier(0.42, 0.0, 0.58, 1.0)
  }
  match t.strip_prefix("cubic-bezier(") {
    Some(after_l) =>
      match after_l.strip_suffix(")") {
        Some(inner) => {
          let mut count = 0
          let mut n0 = 0.0
          let mut n1 = 0.0
          let mut n2 = 0.0
          let mut n3 = 0.0
          for part in inner.split(",") {
            match parse_css_number(part) {
              Some(v) => {
                match count {
                  0 => n0 = v
                  1 => n1 = v
                  2 => n2 = v
                  3 => n3 = v
                  _ => return Default
                }
                count += 1
              }
              None => return Default
            }
          }
          if count == 4 {
            let x1 = if n0 < 0.0 { 0.0 } else if n0 > 1.0 { 1.0 } else { n0 }
            let x2 = if n2 < 0.0 { 0.0 } else if n2 > 1.0 { 1.0 } else { n2 }
            return Bezier(x1, n1, x2, n3)
          }
        }
        None => ()
      }
    None => ()
  }
  Default
}

///|
/// Evaluate the timing function at linear progress `x` in `[0, 1]`.
pub fn TimingFn::eval(self : TimingFn, x : Double) -> Double {
  match self {
    Default => {
      let inv = 1.0 - x
      1.0 - inv * inv * inv
    }
    Linear => x
    Bezier(x1, y1, x2, y2) => cubic_bezier_progress(x1, y1, x2, y2, x)
  }
}
