///|
/// A damped harmonic oscillator: a unit mass on a spring of `stiffness`
/// with viscous `damping`. `velocity` is the initial velocity in units
/// of the whole change per second (used by spring tweens).
#derive(Eq, Debug)
pub(all) struct Spring {
  stiffness : Double
  damping : Double
  mass : Double
  velocity : Double
}

///|
pub fn Spring::new(
  stiffness~ : Double = 300.0,
  damping~ : Double = 24.0,
  mass~ : Double = 1.0,
  velocity~ : Double = 0.0,
) -> Spring {
  { stiffness, damping, mass, velocity, }
}

///|
/// SwiftUI's parameters: `duration` is the perceptual period, `bounce`
/// 0 is critically damped, up to 1 is bouncier, below 0 is overdamped.
pub fn Spring::with_bounce(
  duration~ : Double = 0.5,
  bounce~ : Double = 0.0,
  velocity~ : Double = 0.0,
) -> Spring {
  let tau = 2.0 * @math.PI
  let stiffness = tau / duration * (tau / duration)
  let damping = if bounce >= 0.0 {
    (1.0 - bounce) * 4.0 * @math.PI / duration
  } else {
    4.0 * @math.PI / (duration * (1.0 + bounce))
  }
  { stiffness, damping, mass: 1.0, velocity, }
}

///|
/// Displacement and velocity at time `t` of an oscillator released at
/// displacement `x0` with velocity `v0`, resting at 0. Closed form.
pub fn Spring::motion(
  self : Spring,
  x0 : Double,
  v0 : Double,
  t : Double,
) -> (Double, Double) {
  let w0 = (self.stiffness / self.mass).sqrt()
  let zeta = self.damping / (2.0 * (self.stiffness * self.mass).sqrt())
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
fn Spring::displacement(
  self : Spring,
  x0 : Double,
  v0 : Double,
  t : Double,
) -> Double {
  let w0 = (self.stiffness / self.mass).sqrt()
  let zeta = self.damping / (2.0 * (self.stiffness * self.mass).sqrt())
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
/// Progress from 0 towards 1 after `t` seconds.
#inline
pub fn Spring::progress(self : Spring, t : Double) -> Double {
  1.0 + self.displacement(-1.0, self.velocity, t)
}

///|
/// Seconds until a unit move stays within `epsilon` of rest.
pub fn Spring::settling(self : Spring, epsilon~ : Double = 1.0e-3) -> Double {
  let step = 1.0 / 120.0
  let v_eps = epsilon * 10.0
  let x0 = -1.0
  let v0 = self.velocity
  let w0 = (self.stiffness / self.mass).sqrt()
  let zeta = self.damping / (2.0 * (self.stiffness * self.mass).sqrt())
  if !(w0 > 0.0) || !(zeta > 0.0) || !(epsilon > 0.0) {
    let mut k = 60 * 120 - 1
    while k >= 0 {
      let t = k.to_double() * step
      let (x, v) = self.motion(x0, v0, t)
      if x.abs() >= epsilon || v.abs() >= v_eps {
        return t + step
      }
      k -= 1
    }
    return step
  }
  if (zeta - 1.0).abs() < 1.0e-9 {
    let b = v0 + w0 * x0
    let decay = 0.5 * w0
    let ax = x0.abs() + b.abs() / decay
    let av = (b - w0 * x0).abs() + 2.0 * b.abs()
    let r_x = ax / epsilon
    let r_v = av / v_eps
    let ratio = if r_x > r_v { r_x } else { r_v }
    let t_max = (if ratio > 1.0 { @math.ln(ratio) / decay } else { 0.0 }) +
      2.0 * step
    let raw_k = (t_max / step).ceil().to_int()
    let mut k = if raw_k > 60 * 120 - 1 {
      60 * 120 - 1
    } else if raw_k < 0 {
      0
    } else {
      raw_k
    }
    while k >= 0 {
      let t = k.to_double() * step
      let e = @math.exp(-w0 * t)
      let x = (x0 + b * t) * e
      let v = (b - w0 * (x0 + b * t)) * e
      if x.abs() >= epsilon || v.abs() >= v_eps {
        return t + step
      }
      k -= 1
    }
    step
  } else if zeta < 1.0 {
    let wd = w0 * (1.0 - zeta * zeta).sqrt()
    let zw0 = zeta * w0
    let b = (v0 + zw0 * x0) / wd
    let ax = (x0 * x0 + b * b).sqrt()
    let av = w0 * ax
    let r_x = ax / epsilon
    let r_v = av / v_eps
    let ratio = if r_x > r_v { r_x } else { r_v }
    let t_max = (if ratio > 1.0 && zw0 > 0.0 {
        @math.ln(ratio) / zw0
      } else {
        0.0
      }) +
      2.0 * step
    let raw_k = (t_max / step).ceil().to_int()
    let mut k = if raw_k > 60 * 120 - 1 {
      60 * 120 - 1
    } else if raw_k < 0 {
      0
    } else {
      raw_k
    }
    while k >= 0 {
      let t = k.to_double() * step
      let e = @math.exp(-zw0 * t)
      let c = @math.cos(wd * t)
      let s = @math.sin(wd * t)
      let x = e * (x0 * c + b * s)
      let v = -zw0 * x + e * (-x0 * wd * s + b * wd * c)
      if x.abs() >= epsilon || v.abs() >= v_eps {
        return t + step
      }
      k -= 1
    }
    step
  } else {
    let root = w0 * (zeta * zeta - 1.0).sqrt()
    let r1 = -zeta * w0 + root
    let r2 = -zeta * w0 - root
    let c2 = (v0 - r1 * x0) / (r2 - r1)
    let c1 = x0 - c2
    let decay = -r1
    let ax = c1.abs() + c2.abs()
    let av = (r1 * c1).abs() + (r2 * c2).abs()
    let r_x = ax / epsilon
    let r_v = av / v_eps
    let ratio = if r_x > r_v { r_x } else { r_v }
    let t_max = (if ratio > 1.0 && decay > 0.0 {
        @math.ln(ratio) / decay
      } else {
        60.0
      }) +
      2.0 * step
    let raw_k = (t_max / step).ceil().to_int()
    let mut k = if raw_k > 60 * 120 - 1 {
      60 * 120 - 1
    } else if raw_k < 0 {
      0
    } else {
      raw_k
    }
    while k >= 0 {
      let t = k.to_double() * step
      let e1 = @math.exp(r1 * t)
      let e2 = @math.exp(r2 * t)
      let x = c1 * e1 + c2 * e2
      let v = r1 * c1 * e1 + r2 * c2 * e2
      if x.abs() >= epsilon || v.abs() >= v_eps {
        return t + step
      }
      k -= 1
    }
    step
  }
}

///|
#derive(Eq, Debug)
pub(all) enum Ease {
  Linear
  Hold
  In
  Out
  InOut
  InSine
  OutSine
  InOutSine
  InQuad
  OutQuad
  InOutQuad
  InCubic
  OutCubic
  InOutCubic
  InQuart
  OutQuart
  InOutQuart
  InExpo
  OutExpo
  InOutExpo
  InBack
  OutBack
  InOutBack
  Bezier(Double, Double, Double, Double)
  Spring(Spring)
}

///|
/// Control points of a cubic ease, `None` for linear, hold and springs.
pub fn Ease::bezier(self : Ease) -> (Double, Double, Double, Double)? {
  let c = match self {
    Linear | Hold | Spring(_) => return None
    In => (0.42, 0.0, 1.0, 1.0)
    Out => (0.0, 0.0, 0.58, 1.0)
    InOut => (0.42, 0.0, 0.58, 1.0)
    InSine => (0.12, 0.0, 0.39, 0.0)
    OutSine => (0.61, 1.0, 0.88, 1.0)
    InOutSine => (0.37, 0.0, 0.63, 1.0)
    InQuad => (0.11, 0.0, 0.5, 0.0)
    OutQuad => (0.5, 1.0, 0.89, 1.0)
    InOutQuad => (0.45, 0.0, 0.55, 1.0)
    InCubic => (0.32, 0.0, 0.67, 0.0)
    OutCubic => (0.33, 1.0, 0.68, 1.0)
    InOutCubic => (0.65, 0.0, 0.35, 1.0)
    InQuart => (0.5, 0.0, 0.75, 0.0)
    OutQuart => (0.25, 1.0, 0.5, 1.0)
    InOutQuart => (0.76, 0.0, 0.24, 1.0)
    InExpo => (0.7, 0.0, 0.84, 0.0)
    OutExpo => (0.16, 1.0, 0.3, 1.0)
    InOutExpo => (0.87, 0.0, 0.13, 1.0)
    InBack => (0.36, 0.0, 0.66, -0.56)
    OutBack => (0.34, 1.56, 0.64, 1.0)
    InOutBack => (0.68, -0.6, 0.32, 1.6)
    Bezier(a, b, c, d) => (a, b, c, d)
  }
  Some(c)
}

///|
/// One coordinate of the cubic Bezier through (0,0), (a,·), (b,·), (1,1).
#inline
pub fn bezier(a : Double, b : Double, t : Double) -> Double {
  let s = 1.0 - t
  3.0 * a * s * s * t + 3.0 * b * s * t * t + t * t * t
}

///|
#inline
fn bezier_deriv(a : Double, b : Double, t : Double) -> Double {
  let s = 1.0 - t
  3.0 * a * s * s + 6.0 * (b - a) * s * t + 3.0 * (1.0 - b) * t * t
}

///|
/// Curve parameter where the x coordinate reaches `p` (Newton-Raphson + bisection fallback).
pub fn solve_x(x1 : Double, x2 : Double, p : Double) -> Double {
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
    let x = bezier(x1, x2, t)
    let err = x - p
    if err.abs() <= 1.0e-12 {
      return t
    }
    if err < 0.0 {
      low = t
    } else {
      high = t
    }
    let d = bezier_deriv(x1, x2, t)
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
    let x = bezier(x1, x2, t)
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
fn eval_cubic(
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
    bezier(y1, y2, solve_x(x1, x2, p))
  }
}

///|
/// Eased progress at linear progress `p` of a segment lasting `duration`
/// seconds (springs run on seconds and land on 1 at `p = 1`).
pub fn Ease::at(self : Ease, p : Double, duration~ : Double = 1.0) -> Double {
  match self {
    Linear => p
    Hold => if p >= 1.0 { 1.0 } else { 0.0 }
    Spring(s) =>
      if p >= 1.0 {
        1.0
      } else if p <= 0.0 {
        0.0
      } else {
        s.progress(p * duration)
      }
    In => eval_cubic(0.42, 0.0, 1.0, 1.0, p)
    Out => eval_cubic(0.0, 0.0, 0.58, 1.0, p)
    InOut => eval_cubic(0.42, 0.0, 0.58, 1.0, p)
    InSine => eval_cubic(0.12, 0.0, 0.39, 0.0, p)
    OutSine => eval_cubic(0.61, 1.0, 0.88, 1.0, p)
    InOutSine => eval_cubic(0.37, 0.0, 0.63, 1.0, p)
    InQuad => eval_cubic(0.11, 0.0, 0.5, 0.0, p)
    OutQuad => eval_cubic(0.5, 1.0, 0.89, 1.0, p)
    InOutQuad => eval_cubic(0.45, 0.0, 0.55, 1.0, p)
    InCubic => eval_cubic(0.32, 0.0, 0.67, 0.0, p)
    OutCubic => eval_cubic(0.33, 1.0, 0.68, 1.0, p)
    InOutCubic => eval_cubic(0.65, 0.0, 0.35, 1.0, p)
    InQuart => eval_cubic(0.5, 0.0, 0.75, 0.0, p)
    OutQuart => eval_cubic(0.25, 1.0, 0.5, 1.0, p)
    InOutQuart => eval_cubic(0.76, 0.0, 0.24, 1.0, p)
    InExpo => eval_cubic(0.7, 0.0, 0.84, 0.0, p)
    OutExpo => eval_cubic(0.16, 1.0, 0.3, 1.0, p)
    InOutExpo => eval_cubic(0.87, 0.0, 0.13, 1.0, p)
    InBack => eval_cubic(0.36, 0.0, 0.66, -0.56, p)
    OutBack => eval_cubic(0.34, 1.56, 0.64, 1.0, p)
    InOutBack => eval_cubic(0.68, -0.6, 0.32, 1.6, p)
    Bezier(a, b, c, d) => eval_cubic(a, b, c, d, p)
  }
}
