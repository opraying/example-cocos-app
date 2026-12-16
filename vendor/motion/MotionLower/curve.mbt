///|
/// One timing level, as a Core Animation group: a span plays once from
/// `begin` for `duration` and holds its ends; a repeat is
/// `@MotionCore.Repeat` (begin, period, count, autoreverse); `From(begin)`
/// switches its content on at `begin` and never off (a track taking over
/// from an earlier one; nothing before `begin`).
#derive(Eq, Debug)
pub(all) enum Level {
  Span(Double, Double)
  Repeat(Double, Double, Double, Bool)
  From(Double)
}

///|
pub fn Level::duration(self : Level) -> Double {
  match self {
    Span(_, duration) => duration
    Repeat(_, period, _, _) => period
    From(_) => 1.0 / 0.0
  }
}

///|
/// Reading of the level for parent time `x`.
pub fn Level::read(self : Level, x : Double) -> Double {
  match self {
    Span(begin, duration) => @MotionCore.clamp(x - begin, 0.0, duration)
    Repeat(begin, period, count, reverse) =>
      @MotionCore.Repeat::{ begin, period, count, reverse, }.read(x)
    From(begin) => x - begin
  }
}

///|
/// Timing of one keyframe segment, in Core Animation's terms.
#derive(Eq, Debug)
pub(all) enum Timing {
  Linear
  Cubic(Double, Double, Double, Double)
}

///|
/// A key list rewritten as Core Animation keyframes over the innermost
/// clock's domain. `levels` is outermost first; the last level is the clock
/// the keys read. Continuous curves hold one timing per segment; a jump is
/// two keyframes at the same time. Discrete curves have one more time than
/// values (Core Animation's discrete calculation mode).
#derive(Eq, Debug)
pub(all) struct Curve {
  levels : Array[Level]
  discrete : Bool
  times : Array[Double]
  values : Array[@MotionCore.Value]
  timings : Array[Timing]
}

///|
fn sub_bezier(
  c0 : Double,
  c1 : Double,
  c2 : Double,
  c3 : Double,
  s0 : Double,
  s1 : Double,
) -> (Double, Double, Double, Double) {
  // Restrict the 1D cubic with control values c0..c3 to [s0, s1].
  let lerp = (a : Double, b : Double, t : Double) => a + (b - a) * t
  // Left part [0, s1].
  let a1 = lerp(c0, c1, s1)
  let b1 = lerp(c1, c2, s1)
  let c1_ = lerp(c2, c3, s1)
  let a2 = lerp(a1, b1, s1)
  let b2 = lerp(b1, c1_, s1)
  let end = lerp(a2, b2, s1)
  let (l0, l1, l2, l3) = (c0, a1, a2, end)
  // Right part of the left piece, from s0 / s1.
  let r = if s1 > 0.0 { s0 / s1 } else { 0.0 }
  let m1 = lerp(l0, l1, r)
  let m2 = lerp(l1, l2, r)
  let m3 = lerp(l2, l3, r)
  let n1 = lerp(m1, m2, r)
  let n2 = lerp(m2, m3, r)
  let start = lerp(n1, n2, r)
  (start, n2, m3, l3)
}

///|
/// The part of cubic ease `(x1, y1, x2, y2)` between progress `p0` and `p1`,
/// renormalised to a timing function. `None` when the eased value does not
/// move across the part, which a timing function cannot express.
pub fn sub_ease(
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  p0 : Double,
  p1 : Double,
) -> Timing? {
  if p0 <= 0.0 && p1 >= 1.0 {
    return Some(Cubic(x1, y1, x2, y2))
  }
  sub_curve(
    x1,
    y1,
    x2,
    y2,
    @MotionCore.solve_x(x1, x2, p0),
    @MotionCore.solve_x(x1, x2, p1),
  )
}

///|
/// The cubic timing curve between curve parameters `s0` and `s1`,
/// renormalised so both axes run from 0 to 1.
pub fn sub_curve(
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  s0 : Double,
  s1 : Double,
) -> Timing? {
  let (qx0, qx1, qx2, qx3) = sub_bezier(0.0, x1, x2, 1.0, s0, s1)
  let (qy0, qy1, qy2, qy3) = sub_bezier(0.0, y1, y2, 1.0, s0, s1)
  let dx = qx3 - qx0
  let dy = qy3 - qy0
  if dx.abs() < 1.0e-12 || dy.abs() < 1.0e-12 {
    return None
  }
  Some(
    Cubic(
      (qx1 - qx0) / dx,
      (qy1 - qy0) / dy,
      (qx2 - qx0) / dx,
      (qy2 - qy0) / dy,
    ),
  )
}

///|
priv struct Piece {
  u0 : Double
  u1 : Double
  first : @MotionCore.Value
  last : @MotionCore.Value
  timing : Timing
}

///|
/// Nudge, as a fraction of the clock's domain, for discrete values that hold
/// only at the instant of a key (motionir switches just after the key).
pub let instant : Double = 1.0e-6

///|
/// Rewrites `keys` over the domain `[0, span]` of the innermost level.
/// Spring segments become fitted pieces of their closed form. `None` when
/// a segment cannot be expressed (flat clipped cubics).
pub fn keyframes(
  property : @MotionCore.Prop,
  keys : Array[@MotionCore.Key],
  start : @MotionCore.Value,
  levels : Array[Level],
) -> Curve? {
  let span = levels[levels.length() - 1].duration()
  let bounds = [0.0]
  for key in keys {
    if key.at > 0.0 && key.at < span && key.at > bounds[bounds.length() - 1] {
      bounds.push(key.at)
    }
  }
  bounds.push(span)
  let at = (u : Double) => @MotionCore.sample_keys(property, keys, u, start)
  let value = (k : @MotionCore.Key) => {
    match k.value {
      Start => start
      Set(v) => v
    }
  }
  let discrete = property.is_discrete()
  let pieces : Array[Piece] = []
  for i in 0..<(bounds.length() - 1) {
    let u0 = bounds[i]
    let u1 = bounds[i + 1]
    let middle = (u0 + u1) / 2.0
    let mut lo = 0
    let mut hi = keys.length()
    while lo < hi {
      let mid = lo + ((hi - lo) >> 1)
      if keys[mid].at <= middle {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    let segment = lo - 1
    let hold = (v : @MotionCore.Value) => {
      u0,
      u1,
      first: v,
      last: v,
      timing: Linear,
    }
    let piece = if segment < 0 {
      hold(value(keys[0]))
    } else if segment >= keys.length() - 1 {
      hold(value(keys[keys.length() - 1]))
    } else {
      let a = keys[segment]
      let b = keys[segment + 1]
      let progress = (u : Double) => (u - a.at) / (b.at - a.at)
      match (a.ease, a.ease.bezier()) {
        (Hold, _) => hold(value(a))
        _ if discrete => hold(value(b))
        (Spring(spring), _) => {
          // Fitted pieces of the closed form, up to the left limit at the
          // segment end (a spring tween lands on its target with a jump).
          let (va, vb) = (value(a), value(b))
          let (ts, gs, timings) = fit_scalar(
            u => spring.progress(u - a.at),
            u0,
            u1,
            1.0e-6,
          )
          for k, timing in timings {
            pieces.push({
              u0: ts[k],
              u1: ts[k + 1],
              first: @MotionCore.mix(va, vb, gs[k]),
              last: @MotionCore.mix(va, vb, gs[k + 1]),
              timing,
            })
          }
          continue
        }
        (Linear, _) => { u0, u1, first: at(u0), last: at(u1), timing: Linear, }
        (_, Some((x1, y1, x2, y2))) =>
          match sub_ease(x1, y1, x2, y2, progress(u0), progress(u1)) {
            Some(timing) => {
              let eased = (u : Double) => {
                @MotionCore.mix(value(a), value(b), a.ease.at(progress(u)))
              }
              { u0, u1, first: eased(u0), last: eased(u1), timing, }
            }
            None => return None
          }
        _ => return None
      }
    }
    pieces.push(piece)
  }
  let times = []
  let values = []
  let timings = []
  if discrete {
    for piece in pieces {
      let start = at(piece.u0)
      if start != piece.first && piece.u1 - piece.u0 > 2.0 * instant * span {
        times.push(piece.u0 / span)
        values.push(start)
        times.push(piece.u0 / span + instant)
      } else {
        times.push(piece.u0 / span)
      }
      values.push(piece.first)
    }
    let end = at(span)
    if end != values[values.length() - 1] {
      times.push(1.0 - instant)
      values.push(end)
    }
    // Merge runs of equal values.
    let merged_times = [times[0]]
    let merged_values = [values[0]]
    for i in 1..<values.length() {
      if values[i] != merged_values[merged_values.length() - 1] {
        merged_times.push(times[i])
        merged_values.push(values[i])
      }
    }
    merged_times.push(1.0)
    return Some({
      levels,
      discrete,
      times: merged_times,
      values: merged_values,
      timings: [],
    })
  }
  times.push(0.0)
  values.push(pieces[0].first)
  for i, piece in pieces {
    if i > 0 && piece.first != values[values.length() - 1] {
      times.push(piece.u0 / span)
      values.push(piece.first)
      timings.push(Timing::Linear)
    }
    times.push(piece.u1 / span)
    values.push(piece.last)
    timings.push(piece.timing)
  }
  let end = at(span)
  if end != values[values.length() - 1] {
    times.push(1.0)
    values.push(end)
    timings.push(Linear)
  }
  Some({ levels, discrete, times, values, timings, })
}
