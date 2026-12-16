///|
/// How a property gets from the value on screen to its new value. Plain,
/// comparable data: it travels as a prop from application code to whichever
/// backend plays it (Core Animation, a per-frame sampler, Web Animations).
///
/// - `Instant`: no animation. A legal value everywhere a curve is expected,
///   so "this update should not animate" needs no separate flag.
/// - `Timing`: an eased tween of `duration` seconds.
/// - `Spring`: a damped spring. With `play_in = None` it runs at natural
///   speed until it settles; with `Some(d)` the same shape is compressed (or
///   stretched) into `d` seconds — spring for the shape, a pinned duration
///   for the rhythm.
///
/// `delay` (seconds) holds the start value first.
#derive(Eq, Debug)
pub(all) enum Curve {
  Instant
  Timing(duration~ : Double, ease~ : @MotionCore.Ease, delay~ : Double)
  Spring(spring~ : @MotionCore.Spring, play_in~ : Double?, delay~ : Double)
}

///|
pub fn Curve::timing(
  duration : Double,
  ease~ : @MotionCore.Ease = Out,
  delay~ : Double = 0.0,
) -> Curve {
  if duration <= 0.0 && delay <= 0.0 {
    Instant
  } else {
    Timing(duration=duration.max(0.0), ease~, delay=delay.max(0.0))
  }
}

///|
pub fn Curve::spring(
  spring : @MotionCore.Spring,
  play_in? : Double,
  delay~ : Double = 0.0,
) -> Curve {
  Spring(spring~, play_in~, delay=delay.max(0.0))
}

///|
/// SwiftUI-style spring: `response` is the perceptual period in seconds,
/// `bounce` 0 is critically damped, towards 1 is bouncier.
pub fn Curve::bounce(
  response~ : Double = 0.5,
  bounce~ : Double = 0.0,
  play_in? : Double,
  delay~ : Double = 0.0,
) -> Curve {
  Curve::spring(
    @MotionCore.Spring::with_bounce(duration=response.max(0.05), bounce~),
    play_in?,
    delay~,
  )
}

///|
pub fn Curve::is_instant(self : Curve) -> Bool {
  self.total() <= 0.0
}

///|
#inline
pub fn Curve::delay(self : Curve) -> Double {
  match self {
    Instant => 0.0
    Timing(delay~, ..) | Spring(delay~, ..) => delay
  }
}

///|
/// The same curve starting `delay` seconds later.
pub fn Curve::delayed(self : Curve, delay : Double) -> Curve {
  match self {
    Instant => Instant
    Timing(duration~, ease~, ..) =>
      Timing(duration~, ease~, delay=delay.max(0.0))
    Spring(spring~, play_in~, ..) =>
      Spring(spring~, play_in~, delay=delay.max(0.0))
  }
}

///|
/// A spring curve compressed into `seconds`; other curves are unchanged.
pub fn Curve::played_in(self : Curve, seconds : Double) -> Curve {
  match self {
    Spring(spring~, delay~, ..) =>
      Spring(spring~, play_in=Some(seconds.max(0.0)), delay~)
    other => other
  }
}

///|
/// Seconds until a spring released from rest stays within `epsilon` of its
/// target: the amplitude of its decay envelope over its decay rate, clamped
/// to `[0.05, 4]`. Analytic, so cheap enough to call per animation.
pub fn settle(
  spring : @MotionCore.Spring,
  epsilon~ : Double = 1.0e-3,
) -> Double {
  let m = if spring.mass > 0.0 { spring.mass } else { 1.0 }
  let w0 = (spring.stiffness / m).sqrt()
  let zeta = spring.damping / (2.0 * (spring.stiffness * m).sqrt())
  if !(zeta > 0.0) || !(w0 > 0.0) {
    return 4.0
  }
  // Near critical damping the envelope is (1 + w0 t) e^(-w0 t); an
  // amplitude bound of 10 covers it.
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
/// Seconds the curve is in motion, without its delay.
#inline
pub fn Curve::duration(self : Curve) -> Double {
  match self {
    Instant => 0.0
    Timing(duration~, ..) => duration
    Spring(play_in=Some(d), ..) => d
    Spring(spring~, play_in=None, ..) => settle(spring)
  }
}

///|
/// Delay plus duration: when the curve has landed.
#inline
pub fn Curve::total(self : Curve) -> Double {
  self.delay() + self.duration()
}

///|
/// Progress `t` seconds after the change: 0 during the delay, exactly 1 from
/// `total()` on, and in between the eased value (springs may overshoot 1).
pub fn Curve::progress(self : Curve, t : Double) -> Double {
  match self {
    Instant => 1.0
    Timing(duration~, ease~, delay~) => {
      let active = t - delay
      if active <= 0.0 {
        return 0.0
      }
      if active >= duration {
        return 1.0
      }
      ease.at(active / duration, duration~)
    }
    Spring(spring~, play_in~, delay~) => {
      let active = t - delay
      if active <= 0.0 {
        return 0.0
      }
      match play_in {
        Some(d) => {
          if !(d > 0.0) || active >= d {
            return 1.0
          }
          let natural = settle(spring)
          spring.progress(active * (natural / d))
        }
        None => {
          let natural = settle(spring)
          if active >= natural {
            return 1.0
          }
          spring.progress(active)
        }
      }
    }
  }
}

///|
/// Rate of change of `progress` at `t`, per second (central difference).
pub fn Curve::velocity(self : Curve, t : Double) -> Double {
  let h = 1.0e-4
  (self.progress(t + h) - self.progress(t - h)) / (2.0 * h)
}
