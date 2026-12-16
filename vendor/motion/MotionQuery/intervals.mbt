///|
/// A span of time `[from, to]`, in seconds.
#derive(Eq, Debug)
pub(all) struct Interval {
  from : Double
  to : Double
}

///|
#inline
pub fn Interval::duration(self : Interval) -> Double {
  self.to - self.from
}

///|
/// Where `pred` holds over `[0, until]`.
///
/// Sampled: the range is cut at a regular grid (`step`, default 1/240 s)
/// and at the trace's changes (events and exit-time passes). When `pred`
/// differs on the two sides of a grid step, the edge is bisected down to
/// `precision` (default 1e-6 s). A stretch where `pred` turns true and false
/// again inside one grid step can be missed, so keep `step` below the
/// shortest feature of interest.

///|
/// Where a frame predicate holds over `[0, until]`.
pub fn intervals(
  trace : Trace,
  until : Double,
  pred : Pred,
  step~ : Double = 1.0 / 240.0,
  precision~ : Double = 1.0e-6,
) -> Array[Interval] {
  intervals_at(trace, until, (tr, t) => pred(tr.frame(t)), step~, precision~)
}

///|
pub fn intervals_at(
  trace : Trace,
  until : Double,
  pred : TimePred,
  step~ : Double = 1.0 / 240.0,
  precision~ : Double = 1.0e-6,
) -> Array[Interval] {
  let cuts = grid(trace, until, step)
  let values = cuts.map(t => pred(trace, t))
  let out : Array[Interval] = []
  let mut open : Double? = if values[0] { Some(cuts[0]) } else { None }
  for k in 1..<cuts.length() {
    let (a, b) = (cuts[k - 1], cuts[k])
    let (va, vb) = (values[k - 1], values[k])
    if va == vb {
      continue
    }
    if !va && vb {
      open = Some(rise(trace, pred, a, b, precision))
    } else {
      // True on the left, false on the right: holds up to just before the
      // edge. At a change, the left value is the limit from before it.
      let edge = fall(trace, pred, a, b, precision)
      if open is Some(from) {
        out.push({ from, to: edge, })
      }
      open = None
    }
  }
  if open is Some(from) {
    out.push({ from, to: cuts[cuts.length() - 1], })
  }
  out
}

///|
/// The sorted cut points: 0, the grid, the changes and `until`.
fn grid(trace : Trace, until : Double, step : Double) -> Array[Double] {
  let step = if step > 0.0 { step } else { 1.0 / 240.0 }
  let cuts = [0.0]
  let mut t = step
  while t < until {
    cuts.push(t)
    t = t + step
  }
  cuts.push(until)
  for c in trace.changes(until) {
    cuts.push(c)
  }
  @MotionCore.stable_sort(cuts, t => t)
  let out = []
  for c in cuts {
    if out.is_empty() || c - out[out.length() - 1] > 1.0e-12 {
      out.push(c)
    }
  }
  out
}

///|
/// `pred` is false at `a` and true at `b`: the first time it holds.
fn rise(
  trace : Trace,
  pred : TimePred,
  a : Double,
  b : Double,
  precision : Double,
) -> Double {
  let mut lo = a
  let mut hi = b
  while hi - lo > precision {
    let mid = (lo + hi) / 2.0
    if pred(trace, mid) {
      hi = mid
    } else {
      lo = mid
    }
  }
  hi
}

///|
/// `pred` is true at `a` and false at `b`: the last time it holds.
fn fall(
  trace : Trace,
  pred : TimePred,
  a : Double,
  b : Double,
  precision : Double,
) -> Double {
  let mut lo = a
  let mut hi = b
  while hi - lo > precision {
    let mid = (lo + hi) / 2.0
    if pred(trace, mid) {
      lo = mid
    } else {
      hi = mid
    }
  }
  lo
}

///|
/// Whether `pred` holds at every moment of `[0, until]` (sampled as
/// `intervals`). On failure the result lists the spans where it does not.

///|
/// Whether a frame predicate holds at every moment of `[0, until]`.
pub fn check(
  trace : Trace,
  until : Double,
  pred : Pred,
  step~ : Double = 1.0 / 240.0,
  precision~ : Double = 1.0e-6,
) -> (Bool, Array[Interval]) {
  check_at(trace, until, (tr, t) => pred(tr.frame(t)), step~, precision~)
}

///|
pub fn check_at(
  trace : Trace,
  until : Double,
  pred : TimePred,
  step~ : Double = 1.0 / 240.0,
  precision~ : Double = 1.0e-6,
) -> (Bool, Array[Interval]) {
  let bad = intervals_at(
    trace,
    until,
    (tr, t) => !pred(tr, t),
    step~,
    precision~,
  )
  (bad.is_empty(), bad)
}

///|
/// Total length of `spans`.
pub fn total(spans : Array[Interval]) -> Double {
  spans.fold(init=0.0, (s, i) => s + i.duration())
}
